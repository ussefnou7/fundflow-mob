import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'request_keys.dart';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:path_provider/path_provider.dart';

import '../config/app_config.dart';

class ApiClient {
  ApiClient({required this.dio, required this.cookieJar, this.requestKeys}) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          options.extra['sessionGeneration'] = _generation;
          handler.next(options);
        },
        onResponse: (response, handler) {
          if (response.requestOptions.extra['sessionGeneration'] !=
              _generation) {
            handler.reject(
              DioException(
                requestOptions: response.requestOptions,
                type: DioExceptionType.cancel,
              ),
            );
          } else {
            handler.next(response);
          }
        },
      ),
    );
    dio.interceptors.add(CookieManager(cookieJar));
  }

  final Dio dio;
  final CookieJar cookieJar;
  final RequestKeys? requestKeys;
  String? operationScope;
  String? _companyId;
  int _companyGeneration = 0;

  /// Called after the server refuses the workspace company with one of
  /// [companyAccessMessages]; the client has already dropped the company.
  void Function(String code)? onCompanyAccessLost;

  /// The company selected in this workspace's memory, sent as `X-Company-Id`.
  String? get companyId => _companyId;

  /// Selects another company and makes pending company responses stale.
  set companyId(String? value) {
    if (value == _companyId) return;
    _companyId = value;
    _companyGeneration++;
  }

  bool _financialCreation(String path) =>
      path == '/custody/expenses' ||
      path == '/custody/transfers' ||
      path == '/custody/requests' ||
      path == '/contractor-extracts' ||
      path == '/scm/purchase-requests' ||
      path == '/scm/purchase-orders' ||
      path == '/scm/cash-purchases' ||
      RegExp(
        r'^/treasuries/[^/]+/(movements|direct-expenses|returns)$',
      ).hasMatch(path);

  // Keep receipt keys and uploaded files bound to the company that initiated the write.
  Future<Response<dynamic>> _write(
    String path,
    Object payload,
    Map<String, String> headers,
    Future<Response<dynamic>> Function(Map<String, String>) send, {
    List<String> files = const [],
  }) async {
    if (headers['X-Company-Id'] != _expectedCompany(path)) {
      throw const ApiConnectionException(
        'تغيرت الشركة النشطة. أعد فتح النموذج.',
      );
    }
    final keys = requestKeys;
    if (!_financialCreation(path) || keys == null) return send(const {});
    final scope = operationScope;
    final company = companyId;
    if (scope == null || company == null) {
      throw const ApiConnectionException(
        'أعد تحميل بيانات الشركة قبل تسجيل العملية.',
      );
    }
    final hashes = files.isEmpty ? const <String>[] : await _hashOffMain(files);
    final identity = keys.identity(
      '${dio.options.baseUrl}:$scope:$company',
      path,
      [payload, hashes],
    );
    final key = await keys.acquire(identity);
    if (operationScope != scope || companyId != company) {
      throw const ApiConnectionException(
        'تغير الحساب أو الشركة؛ أعد فتح النموذج.',
      );
    }
    try {
      final response = await send({'Idempotency-Key': key});
      final status = response.statusCode ?? 0;
      if (status >= 200 && status < 300) {
        await keys.complete(identity);
      }
      return response;
    } on CompanyAccessException {
      rethrow;
    } on ApiConnectionException {
      throw const ApiConnectionException(
        'لم يتأكد وصول العملية. أعد المحاولة بنفس البيانات للتحقق دون تكرارها، أو راجع السجل قبل إنشاء عملية بديلة.',
      );
    }
  }

  Map<String, dynamic>? _csrf;
  void Function()? onSessionExpired;
  int _generation = 0;

  static Future<ApiClient> create() async {
    final support = await getApplicationSupportDirectory();
    final legacy = Directory('${support.path}/fundflow-cookies');
    if (await legacy.exists()) await legacy.delete(recursive: true);
    final cookieJar = CookieJar();
    AppConfig.validate();
    final baseUrl = AppConfig.apiBaseUrl.replaceFirst(RegExp(r'/+$'), '');
    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 20),
        sendTimeout: const Duration(seconds: 20),
        validateStatus: (_) => true,
        headers: const {'Accept': 'application/json'},
      ),
    );
    return ApiClient(
      dio: dio,
      cookieJar: cookieJar,
      requestKeys: RequestKeys(await SharedPreferences.getInstance()),
    );
  }

  // Session, platform and company discovery requests work before a company is chosen.
  static bool _isCompanyRoute(String path) {
    final route = path.split('?').first;
    return !(route.startsWith('/auth/') ||
        route.startsWith('/platform/') ||
        route == '/organization/context' ||
        route == '/organization/context/company');
  }

  // The company a route must carry, or null for routes outside any company.
  String? _expectedCompany(String path) =>
      _isCompanyRoute(path) ? companyId : null;

  // Bind the request to the current workspace before any asynchronous preparation.
  Map<String, String> _companyHeaders(String path) {
    final expected = _expectedCompany(path);
    return {'X-Company-Id': ?expected};
  }

  // Reject a change of account or company while retrieving the CSRF token.
  Future<Map<String, String>> _writeHeaders(String path) async {
    final generation = _generation;
    final headers = _companyHeaders(path);
    final csrf = await _csrfToken();
    if (generation != _generation ||
        headers['X-Company-Id'] != _expectedCompany(path)) {
      throw const ApiConnectionException(
        'تغير الحساب أو الشركة. أعد فتح النموذج.',
      );
    }
    return {...headers, csrf.headerName: csrf.token};
  }

  /// Read data for the company shown in this workspace. [explicitCompanyId]
  /// asks a discovery route to validate that company instead of omitting it.
  Future<Response<dynamic>> get(String path, {String? explicitCompanyId}) =>
      _networkRequest(
        () => dio.get<dynamic>(
          '/api$path',
          options: Options(
            headers: explicitCompanyId == null
                ? _companyHeaders(path)
                : {'X-Company-Id': explicitCompanyId},
          ),
        ),
      );

  /// Keep downloaded documents in the requesting company's context.
  Future<Response<List<int>>> getBytes(String path) => _networkRequest(
    () => dio.get<List<int>>(
      '/api$path',
      options: Options(
        responseType: ResponseType.bytes,
        headers: _companyHeaders(path),
      ),
    ),
  );

  /// Submit form data using the workspace that initiated the request.
  Future<Response<dynamic>> postForm(
    String path,
    Map<String, String> values,
  ) async {
    final headers = await _writeHeaders(path);
    return _networkRequest(
      () => dio.post<dynamic>(
        '/api$path',
        data: values,
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          headers: headers,
        ),
      ),
    );
  }

  /// Post JSON with company validation and a receipt key for financial creations.
  Future<Response<dynamic>> postJson(
    String path,
    Map<String, dynamic> values,
  ) async {
    final headers = await _writeHeaders(path);
    return _write(
      path,
      values,
      headers,
      (receiptHeaders) => _networkRequest(
        () => dio.post<dynamic>(
          '/api$path',
          data: values,
          options: Options(
            contentType: Headers.jsonContentType,
            headers: {...headers, ...receiptHeaders},
          ),
        ),
      ),
    );
  }

  /// Replace the selected record in the original company.
  Future<Response<dynamic>> putJson(
    String path,
    Map<String, dynamic> values,
  ) async {
    final headers = await _writeHeaders(path);
    return _networkRequest(
      () => dio.put<dynamic>(
        '/api$path',
        data: values,
        options: Options(
          contentType: Headers.jsonContentType,
          headers: headers,
        ),
      ),
    );
  }

  /// Update selected fields within the active company.
  Future<Response<dynamic>> patchJson(
    String path,
    Map<String, dynamic> values,
  ) async {
    final headers = await _writeHeaders(path);
    return _networkRequest(
      () => dio.patch<dynamic>(
        '/api$path',
        data: values,
        options: Options(
          contentType: Headers.jsonContentType,
          headers: headers,
        ),
      ),
    );
  }

  /// Delete the selected record only in the expected company.
  Future<Response<dynamic>> delete(String path) async {
    final headers = await _writeHeaders(path);
    return _networkRequest(
      () =>
          dio.delete<dynamic>('/api$path', options: Options(headers: headers)),
    );
  }

  /// Keep the attached file with the company that started the submission.
  Future<Response<dynamic>> postMultipart(
    String path, {
    required String jsonPartName,
    required Map<String, dynamic> json,
    required String filePartName,
    required String filePath,
  }) async {
    final headers = await _writeHeaders(path);
    final form = FormData.fromMap({
      jsonPartName: MultipartFile.fromString(
        jsonEncode(json),
        contentType: DioMediaType.parse(Headers.jsonContentType),
      ),
      filePartName: await MultipartFile.fromFile(filePath),
    });
    return _write(
      path,
      json,
      headers,
      (receiptHeaders) => _networkRequest(
        () => dio.post<dynamic>(
          '/api$path',
          data: form,
          options: Options(
            sendTimeout: const Duration(minutes: 5),
            headers: {...headers, ...receiptHeaders},
          ),
        ),
      ),
      files: [filePath],
    );
  }

  /// A JSON part beside one file per named part.
  Future<Response<dynamic>> postMultipartParts(
    String path, {
    required String jsonPartName,
    required Map<String, dynamic> json,
    required Map<String, String> files,
  }) async {
    final headers = await _writeHeaders(path);
    final form = FormData.fromMap({
      jsonPartName: MultipartFile.fromString(
        jsonEncode(json),
        contentType: DioMediaType.parse(Headers.jsonContentType),
      ),
      for (final file in files.entries)
        file.key: await MultipartFile.fromFile(file.value),
    });
    return _write(
      path,
      json,
      headers,
      (receiptHeaders) => _networkRequest(
        () => dio.post<dynamic>(
          '/api$path',
          data: form,
          options: Options(
            sendTimeout: const Duration(minutes: 5),
            headers: {...headers, ...receiptHeaders},
          ),
        ),
      ),
      files: files.values.toList(),
    );
  }

  /// Send the document and its files under the original company.
  Future<Response<dynamic>> postMultipartFiles(
    String path, {
    required String jsonPartName,
    required Map<String, dynamic> json,
    required String filePartName,
    required List<String> filePaths,
  }) async {
    final headers = await _writeHeaders(path);
    final files = <MultipartFile>[];
    for (final path in filePaths) {
      files.add(await MultipartFile.fromFile(path));
    }
    final form = FormData.fromMap({
      jsonPartName: MultipartFile.fromString(
        jsonEncode(json),
        contentType: DioMediaType.parse(Headers.jsonContentType),
      ),
      if (files.isNotEmpty) filePartName: files,
    });
    return _write(
      path,
      json,
      headers,
      (receiptHeaders) => _networkRequest(
        () => dio.post<dynamic>(
          '/api$path',
          data: form,
          options: Options(
            sendTimeout: const Duration(minutes: 5),
            headers: {...headers, ...receiptHeaders},
          ),
        ),
      ),
      files: filePaths,
    );
  }

  /// Plain form fields beside the files, for endpoints that read
  /// request parameters rather than a JSON part.
  Future<Response<dynamic>> postFieldsAndFiles(
    String path, {
    required Map<String, String> fields,
    required String filePartName,
    required List<String> filePaths,
  }) async {
    final headers = await _writeHeaders(path);
    final files = <MultipartFile>[];
    for (final path in filePaths) {
      files.add(await MultipartFile.fromFile(path));
    }
    final form = FormData.fromMap({...fields, filePartName: files});
    return _networkRequest(
      () => dio.post<dynamic>(
        '/api$path',
        data: form,
        options: Options(
          sendTimeout: const Duration(minutes: 5),
          headers: headers,
        ),
      ),
    );
  }

  Future<void> clearSession() async {
    _generation++;
    operationScope = null;
    companyId = null;
    _csrf = null;
    await cookieJar.deleteAll();
  }

  void clearCsrf() => _csrf = null;

  Future<_CsrfToken> _csrfToken() async {
    final cached = _csrf;
    if (cached != null) return _CsrfToken.fromJson(cached);
    final response = await _networkRequest(
      () => dio.get<dynamic>('/api/auth/csrf'),
    );
    if (response.statusCode != 200 || response.data is! Map) {
      throw const ApiConnectionException('تعذر الاتصال بالخادم');
    }
    _csrf = Map<String, dynamic>.from(response.data as Map);
    return _CsrfToken.fromJson(_csrf!);
  }

  /// Drops replies from an older session or company and handles session
  /// expiry and company refusals for every request in one place.
  Future<T> _networkRequest<T>(Future<T> Function() request) async {
    final generation = _generation;
    final companyGeneration = _companyGeneration;
    try {
      final result = await request();
      if (generation != _generation) {
        throw const ApiConnectionException(
          'تم تغيير جلسة الدخول. أعد فتح الشاشة.',
        );
      }
      if (result is Response &&
          result.statusCode == 401 &&
          !result.requestOptions.path.startsWith('/api/auth/')) {
        await clearSession();
        onSessionExpired?.call();
      }
      if (result is Response && _isCompanyResponse(result)) {
        _rejectCompanyResponse(result, companyGeneration);
      }
      return result;
    } on DioException catch (error) {
      throw ApiConnectionException.fromDio(error);
    }
  }

  // Company data replies, including explicit context checks, belong to one workspace company.
  bool _isCompanyResponse(Response<dynamic> response) {
    final options = response.requestOptions;
    final path = options.path.replaceFirst('/api', '');
    return options.headers.containsKey('X-Company-Id') ||
        path == '/organization/context/company' ||
        _isCompanyRoute(path);
  }

  // Discards a reply that outlived its company and blocks the workspace when
  // the server refuses the company; the write is never sent again.
  void _rejectCompanyResponse(Response<dynamic> response, int sentGeneration) {
    if (sentGeneration != _companyGeneration) {
      throw const ApiConnectionException(
        'تغيرت الشركة النشطة. أعد فتح الشاشة.',
      );
    }
    final code = companyRefusalCode(response);
    if (code == null) return;
    companyId = null;
    onCompanyAccessLost?.call(code);
    throw CompanyAccessException(code);
  }
}

/// The Arabic shown when the server refuses the workspace company.
const companyAccessMessages = {
  'COMPANY_REQUIRED': 'لم تُحدَّد الشركة لهذا الطلب. اختر الشركة للمتابعة.',
  'COMPANY_ACCESS_REVOKED':
      'لم تعد لديك صلاحية الوصول إلى هذه الشركة. اختر شركة متاحة للمتابعة.',
  'COMPANY_INACTIVE': 'هذه الشركة غير نشطة حاليًا. اختر شركة متاحة للمتابعة.',
};

/// The company refusal code in [response], or null for any other answer.
/// PERMISSION_DENIED is not one: it blocks only the refused action.
String? companyRefusalCode(Response<dynamic> response) {
  if (response.statusCode != 400 && response.statusCode != 403) return null;
  Object? data = response.data;
  // Downloads receive the same JSON refusal as bytes instead of a parsed map.
  if (data is List<int>) {
    try {
      data = jsonDecode(utf8.decode(data));
    } on FormatException {
      return null;
    }
  }
  final code = data is Map ? data['code']?.toString() : null;
  return switch ((response.statusCode, code)) {
    (400, 'COMPANY_REQUIRED') ||
    (403, 'COMPANY_ACCESS_REVOKED') ||
    (403, 'COMPANY_INACTIVE') => code,
    _ => null,
  };
}

class _CsrfToken {
  const _CsrfToken({required this.headerName, required this.token});

  factory _CsrfToken.fromJson(Map<String, dynamic> json) {
    final headerName = json['headerName'];
    final token = json['token'];
    if (headerName is! String || token is! String) {
      throw const ApiConnectionException('استجابة الخادم غير صالحة');
    }
    return _CsrfToken(headerName: headerName, token: token);
  }

  final String headerName;
  final String token;
}

class ApiConnectionException implements Exception {
  const ApiConnectionException(this.message);

  factory ApiConnectionException.fromDio(DioException error) {
    final status = error.response?.statusCode;
    final message = switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.transformTimeout =>
        'انتهت مهلة الاتصال. تأكد أن السيرفر يعمل ثم حاول مرة أخرى.',
      DioExceptionType.badCertificate =>
        'تعذر إنشاء اتصال آمن بالسيرفر. تحقق من إعدادات الاتصال.',
      DioExceptionType.cancel => 'تم إلغاء الطلب.',
      DioExceptionType.badResponse when status != null && status >= 500 =>
        'السيرفر غير متاح حاليًا. حاول مرة أخرى بعد قليل.',
      DioExceptionType.badResponse => 'تعذر إتمام الطلب. حاول مرة أخرى.',
      DioExceptionType.connectionError || DioExceptionType.unknown =>
        'السيرفر غير متاح حاليًا. تأكد أن السيرفر يعمل وأن الهاتف متصل بنفس الشبكة، ثم حاول مرة أخرى.',
    };
    return ApiConnectionException(message);
  }

  final String message;

  @override
  String toString() => message;
}

/// The server refused the workspace company, so the request did not run.
class CompanyAccessException extends ApiConnectionException {
  /// Keeps the refusal [code] and shows its Arabic explanation.
  CompanyAccessException(this.code) : super(companyAccessMessages[code]!);

  final String code;
}

/// The closure sees only [files] (no client state), so it can be sent.
Future<List<String>> _hashOffMain(List<String> files) =>
    Isolate.run(() => _fileHashes(files));

/// «name:sha256» of each attached file, part of a financial write's
/// idempotency identity. Runs off the UI isolate: photos are megabytes.
Future<List<String>> _fileHashes(List<String> files) async => [
  for (final path in files)
    '${path.split(Platform.pathSeparator).last}:${await sha256.bind(File(path).openRead()).first}',
];
