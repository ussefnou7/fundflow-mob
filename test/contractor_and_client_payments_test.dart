import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/network/api_page.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/features/custody/domain/custody_models.dart';
import 'package:fundflow_mob/features/extracts/data/extract_repository.dart';
import 'package:fundflow_mob/features/extracts/domain/client_payment_models.dart';
import 'package:fundflow_mob/features/extracts/domain/extract_models.dart';
import 'package:fundflow_mob/features/extracts/presentation/client_payments_tab.dart';
import 'package:fundflow_mob/features/settings/domain/settings_models.dart';
import 'package:fundflow_mob/features/treasury/data/treasury_repository.dart';
import 'package:fundflow_mob/features/treasury/domain/treasury_models.dart';
import 'package:fundflow_mob/features/treasury/presentation/contractor_payments_screen.dart';
import 'package:fundflow_mob/features/workflow/data/workflow_repository.dart';
import 'package:fundflow_mob/features/workflow/domain/workflow_models.dart';

import 'support/currency_fixtures.dart';

Future<void> _loadFonts() async {
  final cairo = FontLoader('Cairo')
    ..addFont(rootBundle.load('assets/fonts/Cairo.ttf'));
  final lucide = FontLoader('packages/lucide_icons_flutter/Lucide')
    ..addFont(
      rootBundle.load('packages/lucide_icons_flutter/assets/lucide.ttf'),
    );
  await Future.wait([cairo.load(), lucide.load()]);
}

ApiClient _client() => ApiClient(dio: Dio(), cookieJar: CookieJar());

Widget _app(Widget child) => MaterialApp(
  theme: AppTheme.light(),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: child),
  ),
);

void main() {
  setUpAll(_loadFonts);

  testWidgets('contractor payments list, add button and generic approval', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final treasury = _FakeTreasury();
    final workflow = _FakeWorkflow();

    await tester.pumpWidget(
      _app(
        ContractorPaymentsScreen(
          repository: treasury,
          workflow: workflow,
          permissions: const {'TREASURY_VIEW', 'TREASURY_OPERATE'},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(treasury.askedContractorPayments, isTrue);
    expect(find.text('دفعات المقاولين'), findsOneWidget);
    expect(find.text('المقاول أحمد'), findsOneWidget);
    expect(find.text('دفعة جديدة'), findsOneWidget);

    await tester.tap(find.text('دفعة جديدة'));
    await tester.pumpAndSettle();
    expect(find.text('دفعة مقاول جديدة'), findsOneWidget);
    // Fixed to a direct expense with a contractor: no type grid, no evidence choice.
    expect(find.text('نوع الحركة'), findsNothing);
    expect(find.text('نوع المستند'), findsNothing);
    expect(find.text('المقاول'), findsWidgets);
    expect(find.text('الخزنة'), findsWidgets);
    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('المقاول أحمد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('موافقة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد موافقة'));
    await tester.pumpAndSettle();
    expect(workflow.actions, [('CONTRACTOR_PAYMENT', 'payment-1', 'APPROVE')]);
  });

  testWidgets('without TREASURY_OPERATE there is no add button', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        ContractorPaymentsScreen(
          repository: _FakeTreasury(),
          permissions: const {'TREASURY_VIEW'},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('دفعة جديدة'), findsNothing);
  });

  testWidgets('client payments tab lists, adds and approves generically', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final extracts = _FakeExtracts();
    final workflow = _FakeWorkflow();

    await tester.pumpWidget(
      _app(
        SingleChildScrollView(
          child: ClientPaymentsTab(
            repository: extracts,
            workflow: workflow,
            centerId: 'center-1',
            canCreate: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(extracts.askedCenter, 'center-1');
    expect(find.text('المقاول أحمد'), findsOneWidget);
    expect(find.text('بانتظار الموافقة'), findsOneWidget);

    await tester.tap(find.text('دفعة عميل جديدة'));
    await tester.pumpAndSettle();
    expect(find.text('إرسال للموافقة'), findsOneWidget);
    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('المقاول أحمد'));
    await tester.pumpAndSettle();
    expect(find.text('دفعة من العميل للمقاول'), findsOneWidget);
    await tester.tap(find.text('موافقة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد موافقة'));
    await tester.pumpAndSettle();
    expect(workflow.actions, [
      ('CONTRACTOR_CLIENT_PAYMENT', 'client-payment-1', 'APPROVE'),
    ]);
  });
}

class _FakeWorkflow extends WorkflowRepository {
  _FakeWorkflow() : super(_client());

  final actions = <(String, String, String)>[];

  @override
  Future<WorkflowState> state(String docType, String docId) async =>
      const WorkflowState(
        status: 'PENDING',
        currentStep: 'المالية',
        actions: [
          WorkflowAction(
            code: 'APPROVE',
            label: 'موافقة',
            commentRequired: false,
          ),
          WorkflowAction(code: 'REJECT', label: 'رفض', commentRequired: true),
        ],
        steps: [],
        history: [],
      );

  @override
  Future<WorkflowState> act({
    required String docType,
    required String docId,
    required String action,
    String? comment,
  }) async {
    actions.add((docType, docId, action));
    return const WorkflowState(
      status: 'COMPLETED',
      actions: [],
      steps: [],
      history: [],
    );
  }
}

const _contractor = ReferenceRecord(
  id: 'contractor-1',
  code: 'CON-001',
  name: 'المقاول أحمد',
  active: true,
  version: 1,
  createdAt: '',
  updatedAt: '',
);

class _FakeTreasury extends TreasuryRepository {
  _FakeTreasury() : super(_client());

  bool askedContractorPayments = false;

  @override
  Future<TreasuryMovementPage> contractorPayments({
    String status = '',
    int page = 0,
    int size = 20,
  }) async {
    askedContractorPayments = true;
    return const TreasuryMovementPage(
      items: [
        TreasuryMovement(
          id: 'payment-1',
          treasuryId: 'treasury-1',
          treasuryName: 'الخزنة الرئيسية',
          type: 'DIRECT_EXPENSE',
          status: 'PENDING',
          amount: '12000.00',
          entryDate: '2026-12-08',
          version: 0,
          contractorName: 'المقاول أحمد',
          centerName: 'مشروع العاصمة',
          description: 'دفعة على المستخلص 3',
          docType: 'CONTRACTOR_PAYMENT',
        ),
      ],
      total: 1,
      page: 0,
      size: 20,
    );
  }

  @override
  Future<List<TreasuryAccount>> list() async => const [
    TreasuryAccount(
      id: 'treasury-1',
      code: 'TR-001',
      name: 'الخزنة الرئيسية',
      currencyId: egpId,
      currencyCode: 'EGP',
      defaultTreasury: true,
      active: true,
      balance: '50000.00',
      version: 1,
    ),
  ];

  @override
  Future<DirectExpenseOptions> expenseOptions() async =>
      const DirectExpenseOptions(
        centers: [],
        categories: [],
        contractors: [
          ExpenseReference(
            id: 'contractor-1',
            name: 'المقاول أحمد',
            code: 'CON-001',
          ),
        ],
        today: '2026-12-09',
      );
}

class _FakeExtracts extends ExtractRepository {
  _FakeExtracts() : super(_client());

  String? askedCenter;

  // Answers the first page with one pending payment, recording the centre.
  @override
  Future<ApiPage<ClientPayment>> clientPayments({
    required String centerId,
    int page = 0,
    int size = 20,
  }) async {
    askedCenter = centerId;
    return const ApiPage(
      total: 1,
      page: 0,
      size: 20,
      items: [
        ClientPayment(
          id: 'client-payment-1',
          contractorId: 'contractor-1',
          contractorName: 'المقاول أحمد',
          centerId: 'center-1',
          paymentDate: '2026-12-07',
          amount: '8000.00',
          note: 'دفعة من المالك مباشرة',
          status: 'PENDING',
          version: 0,
          createdBy: 'Nou7',
        ),
      ],
    );
  }

  @override
  Future<ExtractOptions> options() async =>
      const ExtractOptions(contractors: [_contractor], centers: [], units: []);
}
