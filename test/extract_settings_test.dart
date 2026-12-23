import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/features/extracts/data/extract_repository.dart';
import 'package:fundflow_mob/features/extracts/domain/extract_models.dart';
import 'package:fundflow_mob/features/extracts/presentation/extract_settings_screen.dart';

void main() {
  // The switches go out under the same names the web and the server use, with
  // the version that was read.
  test('saving the switches sends the shared names and the version', () async {
    final sent = <RequestOptions>[];
    final repository = ExtractRepository(_server(sent));

    await repository.saveOperationSettings(
      const ExtractOperationSettings(twoPricesEnabled: false, version: 3),
    );

    expect(sent.single.method, 'PUT');
    expect(sent.single.uri.path, '/api/settings/extracts/operations');
    expect(sent.single.data, {
      'settlementEnabled': true,
      'twoPricesEnabled': false,
      'marginCollectedEnabled': true,
      'version': 3,
    });
  });

  // An edit names the type in the path and carries its version; the behaviour
  // is never sent because it never changes.
  test('editing a type sends its version and no behaviour', () async {
    final sent = <RequestOptions>[];
    final repository = ExtractRepository(_server(sent));
    const penalty = ExtractLineType(
      id: 'type-3',
      code: 'PENALTY',
      name: 'غرامة',
      behaviour: 'DEDUCTION',
      version: 2,
    );

    await repository.updateLineType(
      current: penalty,
      code: ' PENALTY ',
      name: 'غرامة تأخير',
      billsClient: false,
      active: true,
    );

    expect(sent.single.uri.path, '/api/settings/extracts/line-types/type-3');
    expect(sent.single.data, {
      'code': 'PENALTY',
      'name': 'غرامة تأخير',
      'billsClient': false,
      'active': true,
      'version': 2,
    });
  });

  // The screen lists the company's types, shows the client side only on a
  // deduction, and saves a flipped switch at once.
  testWidgets('the screen lists the types and saves a flipped switch', (
    tester,
  ) async {
    final sent = <RequestOptions>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: ExtractSettingsScreen(
              repository: ExtractRepository(_server(sent)),
              canManage: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('غرامة داخلية'), findsOneWidget);
    expect(find.text('لا'), findsOneWidget);
    expect(find.text('—'), findsNWidgets(2));
    expect(find.text('ثابت'), findsOneWidget);

    await tester.tap(find.text('سعر عميل غير سعر المقاول'));
    await tester.pumpAndSettle();

    final save = sent.lastWhere((request) => request.method == 'PUT');
    expect(save.data, containsPair('twoPricesEnabled', false));
    expect(save.data, containsPair('version', -1));
  });
}

/// Answers the settings calls as the server would, and records what was sent.
ApiClient _server(List<RequestOptions> sent) {
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        if (!options.path.endsWith('/auth/csrf')) sent.add(options);
        handler.resolve(
          Response<dynamic>(
            requestOptions: options,
            statusCode: 200,
            data: _answer(options),
          ),
        );
      },
    ),
  );
  return ApiClient(dio: dio, cookieJar: CookieJar());
}

// The body for each settings call; a save echoes what was sent one version on.
Object _answer(RequestOptions options) {
  final path = options.uri.path;
  if (path.endsWith('/auth/csrf')) {
    return {'headerName': 'X-XSRF-TOKEN', 'token': 't'};
  }
  if (path.endsWith('/operations')) {
    if (options.method == 'PUT') {
      final body = Map<String, dynamic>.from(options.data as Map);
      return {...body, 'version': (body['version'] as int) + 1};
    }
    return {
      'settlementEnabled': true,
      'twoPricesEnabled': true,
      'marginCollectedEnabled': true,
      'version': -1,
    };
  }
  if (path.endsWith('/line-types') && options.method == 'GET') {
    return [
      _type('t-1', 'WORK', 'أعمال', 'WORK', true),
      _type('t-2', 'INTERNAL', 'غرامة داخلية', 'DEDUCTION', false),
      _type(
        't-3',
        'SETTLEMENT',
        'تسوية على المدفوع',
        'SETTLEMENT',
        false,
        locked: true,
      ),
    ];
  }
  final body = Map<String, dynamic>.from(options.data as Map);
  return _type(
    'type-3',
    body['code'] as String,
    body['name'] as String,
    'DEDUCTION',
    body['billsClient'] as bool,
  );
}

// One line type as the settings list serializes it.
Map<String, dynamic> _type(
  String id,
  String code,
  String name,
  String behaviour,
  bool billsClient, {
  bool locked = false,
}) => {
  'id': id,
  'code': code,
  'name': name,
  'behaviour': behaviour,
  'billsClient': billsClient,
  'systemKey': null,
  'locked': locked,
  'active': true,
  'version': 0,
};
