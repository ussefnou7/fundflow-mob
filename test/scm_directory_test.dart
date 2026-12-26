import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/features/scm/data/scm_repository.dart';
import 'package:fundflow_mob/features/scm/domain/scm_models.dart';
import 'package:fundflow_mob/features/scm/presentation/scm_screens.dart';

// Covers adding suppliers and warehouses from the phone.
void main() {
  // Shows one directory over a fake server.
  Future<void> pump(
    WidgetTester tester,
    _Server server,
    ScmDirectoryKind kind, {
    bool canAdd = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1200);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (_, page) =>
            Directionality(textDirection: TextDirection.rtl, child: page!),
        home: Scaffold(
          body: ScmDirectoryScreen(
            repository: server.repository,
            kind: kind,
            canAdd: canAdd,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // Without the permission the list is for reading only.
  testWidgets('the add button needs the permission', (tester) async {
    await pump(tester, _Server(), ScmDirectoryKind.suppliers, canAdd: false);
    expect(find.text('مورد جديد'), findsNothing);
  });

  // The server's refusal stays on the form; the retry sends the same values.
  testWidgets('adds a supplier and keeps the form on a refusal', (
    tester,
  ) async {
    final server = _Server()..refusal = 'كود المورد مستخدم';
    await pump(tester, server, ScmDirectoryKind.suppliers);
    await tester.tap(find.text('مورد جديد'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('إضافة المورد'));
    await tester.pumpAndSettle();
    expect(server.sent, isEmpty);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), ' SUP-9 ');
    await tester.enterText(fields.at(1), 'شركة الدلتا');
    await tester.tap(find.text('إضافة المورد'));
    await tester.pumpAndSettle();
    expect(find.text('كود المورد مستخدم'), findsOneWidget);

    server.refusal = null;
    await tester.tap(find.text('إضافة المورد'));
    await tester.pumpAndSettle();
    expect(find.text('إضافة المورد'), findsNothing);
    final (path, body) = server.sent.last;
    expect(path, '/api/scm/suppliers');
    expect(body['code'], 'SUP-9');
    expect(body['name'], 'شركة الدلتا');
    expect(body['phone'], isNull);
    await tester.pump(const Duration(seconds: 5));
  });

  // A centre has one warehouse at most, so a served one is not offered.
  testWidgets('adds a warehouse for a centre that has none', (tester) async {
    final server = _Server();
    await pump(tester, server, ScmDirectoryKind.warehouses);
    await tester.tap(find.text('مخزن جديد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مركز التكلفة *'));
    await tester.pumpAndSettle();
    expect(find.text('مشروع له مخزن'), findsNothing);
    await tester.tap(find.text('مشروع جديد').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('إضافة المخزن'));
    await tester.pumpAndSettle();

    expect(server.sent.single.$1, '/api/scm/warehouses');
    expect(server.sent.single.$2, {
      'costCenterId': 'center-2',
      'code': null,
      'name': null,
      'keeperId': null,
    });
    await tester.pump(const Duration(seconds: 5));
  });
}

/// Answers the directory's calls and keeps what was sent to be saved.
class _Server {
  String? refusal;
  final sent = <(String, Map<String, dynamic>)>[];

  late final repository = ScmRepository(
    ApiClient(
      dio: Dio(BaseOptions(baseUrl: 'http://localhost'))
        ..interceptors.add(InterceptorsWrapper(onRequest: _answer)),
      cookieJar: CookieJar(),
    ),
  );

  /// Serves one served centre and one free one.
  void _answer(RequestOptions options, RequestInterceptorHandler handler) {
    final path = options.uri.path;
    final saving = options.method == 'POST' && path.startsWith('/api/scm/');
    if (saving) {
      sent.add((path, Map<String, dynamic>.from(options.data as Map)));
    }
    final refused = saving && refusal != null;
    final Object data = switch (path) {
      _ when refused => {'message': refusal},
      _ when saving => {'id': 'new'},
      '/api/auth/csrf' => {'headerName': 'X-CSRF', 'token': 't'},
      '/api/settings/cost-centers' => {
        'items': [
          {'id': 'center-1', 'code': 'P1', 'name': 'مشروع له مخزن'},
          {'id': 'center-2', 'code': 'P2', 'name': 'مشروع جديد'},
        ],
        'total': 2,
      },
      '/api/scm/warehouses' => [
        {
          'id': 'w1',
          'code': 'P1',
          'name': 'مخزن أول',
          'costCenter': {'id': 'center-1', 'code': 'P1', 'name': 'مشروع'},
        },
      ],
      '/api/scm/suppliers' => const <Object>[],
      _ => const <String, Object>{},
    };
    handler.resolve(
      Response<dynamic>(
        requestOptions: options,
        statusCode: refused ? 409 : 200,
        data: data,
      ),
    );
  }
}
