import 'dart:convert';
import 'dart:typed_data';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/network/api_error.dart';
import 'package:fundflow_mob/core/network/app_error_text.dart';
import 'package:fundflow_mob/features/hr/data/hr_repository.dart';

/// The consent endpoints as the server answers them (FundFlow hr/complete,
/// docs/api-errors.md «البصمة وبصمة الوش»).
void main() {
  late List<RequestOptions> sent;

  HrRepository repository(
    (int, Map<String, dynamic>) Function(RequestOptions) answer,
  ) {
    sent = [];
    final dio = Dio(
      BaseOptions(
        baseUrl: 'https://api.example.test',
        validateStatus: (_) => true,
      ),
    );
    dio.httpClientAdapter = _Adapter((options) async {
      final (status, body) = options.path.endsWith('/csrf')
          ? (200, {'headerName': 'X-CSRF', 'token': 'csrf'})
          : answer(options);
      if (!options.path.endsWith('/csrf')) sent.add(options);
      return ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          'content-type': ['application/json'],
        },
      );
    });
    return HrRepository(ApiClient(dio: dio, cookieJar: CookieJar()));
  }

  const consent = {
    'version': '2026-12-v1',
    'text': 'الموافقة على استخدام بصمة الوجه',
    'consented': true,
    'consentedAt': '2026-12-11T10:15:00+02:00',
    'withdrawnAt': null,
  };

  test('reads and gives the consent with the version and the phone', () async {
    final hr = repository((_) => (201, consent));
    final given = await hr.giveFaceConsent(
      version: '2026-12-v1',
      installationId: 'install-1',
    );
    expect(given.consented, isTrue);
    expect([given.consentedAt!.day, given.consentedAt!.hour], [11, 10]);
    expect(sent.single.method, 'POST');
    expect(sent.single.path, '/api/hr/face/consent');
    expect(sent.single.data, {
      'version': '2026-12-v1',
      'installationId': 'install-1',
    });
  });

  test('a changed text is FACE_CONSENT_STALE with the server\'s word', () async {
    final hr = repository(
      (_) => (
        409,
        {
          'code': 'FACE_CONSENT_STALE',
          'message':
              'تغيّر نص الموافقة على بصمة الوجه؛ اقرأ النص الجديد ثم وافق عليه',
        },
      ),
    );
    await expectLater(
      hr.giveFaceConsent(version: 'old'),
      throwsA(
        isA<HrApiError>()
            .having((e) => e.code, 'code', 'FACE_CONSENT_STALE')
            .having((e) => e.message, 'message', contains('اقرأ النص الجديد')),
      ),
    );
    // No installation sent when the phone has none.
    expect(sent.single.data, {'version': 'old'});
  });

  test('without a message the code still reads in Arabic', () async {
    final hr = repository((_) => (409, {'code': 'FACE_CONSENT_NONE'}));
    try {
      await hr.withdrawFaceConsent();
      fail('expected a refusal');
    } on HrApiError catch (error) {
      expect(sent.single.method, 'DELETE');
      expect(error.code, 'FACE_CONSENT_NONE');
      expect(appErrorText(error), hrErrorMessages['FACE_CONSENT_NONE']);
    }
  });

  test('enrolment without consent is FACE_CONSENT_REQUIRED', () async {
    final hr = repository((_) => (422, {'code': 'FACE_CONSENT_REQUIRED'}));
    await expectLater(
      hr.enrolFace(photoPaths: const [], installationId: 'i', livenessOk: true),
      throwsA(
        isA<HrApiError>().having(
          (e) => e.code,
          'code',
          'FACE_CONSENT_REQUIRED',
        ),
      ),
    );
  });

  test('other refusals stay plain API errors', () async {
    final hr = repository(
      (_) => (409, {'code': 'SOMETHING_ELSE', 'message': 'رسالة الخادم'}),
    );
    await expectLater(
      hr.withdrawFaceConsent(),
      throwsA(
        isA<ApiError>()
            .having((e) => e is HrApiError, 'coded', isFalse)
            .having((e) => e.message, 'message', 'رسالة الخادم'),
      ),
    );
  });
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);
  final Future<ResponseBody> Function(RequestOptions) respond;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => respond(options);
  @override
  void close({bool force = false}) {}
}
