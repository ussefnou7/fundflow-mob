import 'dart:async';
import 'dart:convert';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/app/app.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/network/request_keys.dart';
import 'package:fundflow_mob/features/auth/application/auth_controller.dart';
import 'package:fundflow_mob/features/auth/domain/auth_gateway.dart';
import 'package:fundflow_mob/features/auth/domain/auth_user.dart';
import 'package:fundflow_mob/features/custody/data/custody_repository.dart';
import 'package:fundflow_mob/features/workspace/application/workspace_controller.dart';
import 'package:fundflow_mob/features/workspace/data/workspace_repository.dart';
import 'package:fundflow_mob/features/workspace/domain/workspace_context.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Covers the in-memory company choice and the central company refusals.
void main() {
  group('API client company refusals', () {
    late ApiClient client;
    late List<RequestOptions> sent;
    late Response<dynamic> Function(RequestOptions) reply;
    late List<String> lostCodes;
    Future<void>? hold;

    setUp(() {
      hold = null;
      sent = [];
      lostCodes = [];
      reply = (options) => _json(options, 200, const {});
      final dio = Dio(
        BaseOptions(
          baseUrl: 'https://example.test',
          validateStatus: (_) => true,
        ),
      );
      client = ApiClient(dio: dio, cookieJar: CookieJar())
        ..companyId = 'first'
        ..onCompanyAccessLost = lostCodes.add;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            if (options.path.endsWith('/csrf')) {
              return handler.resolve(
                _json(options, 200, {'headerName': 'X-CSRF', 'token': 't'}),
              );
            }
            sent.add(options);
            await hold;
            handler.resolve(reply(options));
          },
        ),
      );
    });

    // Revocation during automatic selection must refresh the choices without retrying.
    test(
      'losing the sole membership during selection reloads discovery',
      () async {
        client.companyId = null;
        final workspace = _workspace(WorkspaceRepository(client));
        client.onCompanyAccessLost = workspace.blockCompany;
        reply = (options) {
          if (options.method == 'POST') {
            return _json(options, 403, {'code': 'COMPANY_ACCESS_REVOKED'});
          }
          return _json(options, 200, {
            'memberships': [
              {
                'companyId': 'first',
                'companyName': 'شركة',
                'permissionCodes': [],
              },
            ],
          });
        };
        await workspace.initialize();
        await pumpEventQueue();
        expect(sent.map((request) => request.method), ['GET', 'POST', 'GET']);
        expect(workspace.context?.needsCompanyChoice, isTrue);
        expect(
          workspace.companyBlockedMessage,
          companyAccessMessages['COMPANY_ACCESS_REVOKED'],
        );
      },
    );

    // A revoked company between opening a form and saving blocks once and is not resent.
    test('a revoked company refuses the save without a retry', () async {
      reply = (options) =>
          _json(options, 403, {'code': 'COMPANY_ACCESS_REVOKED'});
      await expectLater(
        client.putJson('/settings/units/1', {'name': 'متر'}),
        throwsA(
          isA<CompanyAccessException>().having(
            (error) => error.code,
            'code',
            'COMPANY_ACCESS_REVOKED',
          ),
        ),
      );
      expect(sent, hasLength(1));
      expect(sent.single.headers['X-Company-Id'], 'first');
      expect(client.companyId, isNull);
      expect(lostCodes, ['COMPANY_ACCESS_REVOKED']);
    });

    // File downloads deliver JSON error bodies as bytes and must block the same workspace.
    test('a download can revoke company access', () async {
      reply = (options) => Response<List<int>>(
        requestOptions: options,
        statusCode: 403,
        data: utf8.encode('{"code":"COMPANY_ACCESS_REVOKED"}'),
      );
      await expectLater(
        client.getBytes('/custody/invoices/1'),
        throwsA(isA<CompanyAccessException>()),
      );
      expect(lostCodes, ['COMPANY_ACCESS_REVOKED']);
      expect(client.companyId, isNull);
    });

    // Missing and inactive companies are workspace refusals as well.
    test('COMPANY_REQUIRED and COMPANY_INACTIVE block the workspace', () async {
      reply = (options) => _json(options, 400, {'code': 'COMPANY_REQUIRED'});
      await expectLater(
        client.get('/treasuries'),
        throwsA(isA<CompanyAccessException>()),
      );
      client.companyId = 'second';
      reply = (options) => _json(options, 403, {'code': 'COMPANY_INACTIVE'});
      await expectLater(
        client.get('/treasuries'),
        throwsA(isA<CompanyAccessException>()),
      );
      expect(lostCodes, ['COMPANY_REQUIRED', 'COMPANY_INACTIVE']);
    });

    // A missing permission stays with the refused action and keeps the company.
    test('PERMISSION_DENIED leaves the workspace open', () async {
      reply = (options) => _json(options, 403, {
        'code': 'PERMISSION_DENIED',
        'message': 'ليس لديك صلاحية',
      });
      final response = await client.delete('/settings/units/1');
      expect(response.statusCode, 403);
      expect(client.companyId, 'first');
      expect(lostCodes, isEmpty);
    });

    // A reply that arrives after a local switch belongs to the previous company.
    test('a pending read is discarded after switching company', () async {
      final release = Completer<void>();
      hold = release.future;
      final pending = client.get('/treasuries');
      client.companyId = 'second';
      release.complete();
      await expectLater(pending, throwsA(isA<ApiConnectionException>()));
      expect(sent.single.headers['X-Company-Id'], 'first');
      expect(lostCodes, isEmpty);
    });

    // Discovery omits the company unless the workspace asks to validate one.
    test('context loads send only an explicitly requested company', () async {
      await client.get('/organization/context');
      await client.get('/organization/context', explicitCompanyId: 'first');
      expect(sent[0].headers.containsKey('X-Company-Id'), isFalse);
      expect(sent[1].headers['X-Company-Id'], 'first');
    });

    // A refused financial creation is reported as refused, not as an unconfirmed retry.
    test('a refused financial write keeps the company explanation', () async {
      SharedPreferences.setMockInitialValues({});
      final dio = Dio(
        BaseOptions(
          baseUrl: 'https://example.test',
          validateStatus: (_) => true,
        ),
      );
      final financial =
          ApiClient(
              dio: dio,
              cookieJar: CookieJar(),
              requestKeys: RequestKeys(await SharedPreferences.getInstance()),
            )
            ..operationScope = 'user'
            ..companyId = 'first';
      var posts = 0;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.path.endsWith('/csrf')) {
              return handler.resolve(
                _json(options, 200, {'headerName': 'X-CSRF', 'token': 't'}),
              );
            }
            posts++;
            handler.resolve(
              _json(options, 403, {'code': 'COMPANY_ACCESS_REVOKED'}),
            );
          },
        ),
      );
      await expectLater(
        financial.postJson('/custody/expenses', {'amount': '12.50'}),
        throwsA(
          isA<CompanyAccessException>().having(
            (error) => error.message,
            'message',
            companyAccessMessages['COMPANY_ACCESS_REVOKED'],
          ),
        ),
      );
      expect(posts, 1);
    });
  });

  group('workspace company choice', () {
    // One membership opens directly after login.
    test('a sole membership is selected on the client', () async {
      final repository = _Memberships(['company-1']);
      final workspace = _workspace(repository);
      await workspace.initialize();
      expect(repository.selected, ['company-1']);
      expect(workspace.context?.activeCompanyId, 'company-1');
      expect(workspace.context?.needsCompanyChoice, isFalse);
    });

    // Several memberships wait for the user instead of using the first.
    test('several memberships ask the user to choose', () async {
      final repository = _Memberships(['company-1', 'company-2']);
      final workspace = _workspace(repository);
      await workspace.initialize();
      expect(repository.selected, isEmpty);
      expect(workspace.context?.activeCompanyId, isNull);
      expect(workspace.context?.activeMembership, isNull);
      expect(workspace.context?.needsCompanyChoice, isTrue);
      expect(await workspace.selectCompany('company-2'), isTrue);
      expect(workspace.context?.activeCompanyId, 'company-2');
    });

    // No memberships means no access, except for platform admins.
    test('zero memberships show no access unless platform admin', () async {
      final member = _workspace(_Memberships([]));
      await member.initialize();
      expect(member.context?.needsCompanyChoice, isTrue);
      final admin = _workspace(_Memberships([], platformAdmin: true));
      await admin.initialize();
      expect(admin.context?.needsCompanyChoice, isFalse);
    });

    // Reloading keeps the explicit company this workspace already chose.
    test('reloading the context validates the current company', () async {
      final repository = _Memberships(['company-1', 'company-2']);
      final workspace = _workspace(repository);
      await workspace.initialize();
      await workspace.selectCompany('company-2');
      await workspace.reloadContext();
      expect(repository.loadedCompanies.last, 'company-2');
      expect(workspace.context?.activeCompanyId, 'company-2');
    });

    // Two tabs of one account choose companies independently in memory.
    test('two workspaces keep separate companies', () async {
      final first = _workspace(_Memberships(['company-1', 'company-2']));
      final second = _workspace(_Memberships(['company-1', 'company-2']));
      await first.initialize();
      await second.initialize();
      await first.selectCompany('company-1');
      await second.selectCompany('company-2');
      expect(first.context?.activeCompanyId, 'company-1');
      expect(second.context?.activeCompanyId, 'company-2');
    });

    // A refusal hides the company at once and asks again even with one left.
    test('a refusal requires an explicit choice', () async {
      final repository = _Memberships(['company-1']);
      final workspace = _workspace(repository);
      await workspace.initialize();
      workspace.blockCompany('COMPANY_ACCESS_REVOKED');
      expect(workspace.context, isNull);
      expect(
        workspace.companyBlockedMessage,
        companyAccessMessages['COMPANY_ACCESS_REVOKED'],
      );
      await pumpEventQueue();
      expect(repository.selected, ['company-1']);
      expect(workspace.context?.needsCompanyChoice, isTrue);
      await workspace.selectCompany('company-1');
      expect(workspace.companyBlockedMessage, isNull);
      expect(workspace.context?.activeCompanyId, 'company-1');
    });
  });

  // The refusal closes open forms, explains itself in Arabic and keeps logout.
  testWidgets('a refused company closes its forms and offers a new choice', (
    tester,
  ) async {
    final repository = _Memberships(['company-1']);
    final workspace = _workspace(repository);
    final auth = AuthController(_Gateway())
      ..user = _Gateway.account
      ..status = AuthStatus.authenticated;
    await workspace.initialize();
    await tester.pumpWidget(
      FundFlowApp(authController: auth, workspaceController: workspace),
    );
    await tester.pumpAndSettle();
    showDialog<void>(
      context: tester.element(find.byType(Scaffold).first),
      builder: (_) => const AlertDialog(content: Text('نموذج مفتوح')),
    );
    await tester.pumpAndSettle();
    expect(find.text('نموذج مفتوح'), findsOneWidget);

    workspace.blockCompany('COMPANY_ACCESS_REVOKED');
    await tester.pumpAndSettle();

    expect(find.text('نموذج مفتوح'), findsNothing);
    expect(
      find.text(companyAccessMessages['COMPANY_ACCESS_REVOKED']!),
      findsOneWidget,
    );
    expect(find.text('شركة company-1'), findsOneWidget);
    expect(find.text('تسجيل الخروج'), findsOneWidget);
    expect(repository.selected, ['company-1']);

    await tester.tap(find.text('شركة company-1'));
    await tester.pumpAndSettle();
    expect(repository.selected, ['company-1', 'company-1']);
    expect(workspace.companyBlockedMessage, isNull);
    expect(find.text('اختيار الشركة'), findsNothing);
  });

  // An account without memberships sees no access and can still sign out.
  testWidgets('no memberships show no access with logout', (tester) async {
    final workspace = _workspace(_Memberships([]));
    final auth = AuthController(_Gateway())
      ..user = _Gateway.account
      ..status = AuthStatus.authenticated;
    await workspace.initialize();
    await tester.pumpWidget(
      FundFlowApp(authController: auth, workspaceController: workspace),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('لا توجد شركة متاحة لحسابك. تواصل مع مسؤول النظام.'),
      findsOneWidget,
    );
    await tester.tap(find.text('تسجيل الخروج'));
    await tester.pumpAndSettle();
    expect(auth.status, AuthStatus.unauthenticated);
  });
}

// Builds a JSON reply for the fake transport.
Response<dynamic> _json(RequestOptions options, int status, Object data) =>
    Response<dynamic>(requestOptions: options, statusCode: status, data: data);

// Builds a workspace over the fake memberships with no feature repositories.
WorkspaceController _workspace(WorkspaceRepository repository) =>
    WorkspaceController(
      repository: repository,
      custody: CustodyRepository(ApiClient(dio: Dio(), cookieJar: CookieJar())),
    );

/// Answers like the server: no active company unless one is requested.
class _Memberships extends WorkspaceRepository {
  _Memberships(this.companyIds, {this.platformAdmin = false})
    : super(ApiClient(dio: Dio(), cookieJar: CookieJar()));

  final List<String> companyIds;
  final bool platformAdmin;
  final selected = <String>[];
  final loadedCompanies = <String?>[];

  // Returns the memberships with the requested company validated as active.
  @override
  Future<WorkspaceContext> load({String? companyId}) async {
    loadedCompanies.add(companyId);
    return WorkspaceContext.fromJson({
      'activeCompanyId': companyId,
      'platformAdmin': platformAdmin,
      'memberships': [
        for (final id in companyIds)
          {'companyId': id, 'companyName': 'شركة $id', 'permissionCodes': []},
      ],
    });
  }

  // Records the explicit choice and loads that company's context.
  @override
  Future<WorkspaceContext> selectCompany(String companyId) async {
    selected.add(companyId);
    return load(companyId: companyId);
  }
}

/// A signed-in account whose logout succeeds offline.
class _Gateway implements AuthGateway {
  static const account = AuthUser(
    id: 'u',
    name: 'User',
    username: 'user',
    platformAdmin: false,
  );

  // The saved tenant shown on the login screen.
  @override
  String get savedTenant => 'T';

  // The session belongs to the test account.
  @override
  Future<AuthUser?> currentUser() async => account;

  // Logout needs no server in these tests.
  @override
  Future<void> logout() async {}

  // Login is not exercised here.
  @override
  Future<AuthUser> login({
    required String tenant,
    required String username,
    required String password,
    String? code,
  }) async => account;
}
