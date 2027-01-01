import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/app/app.dart';
import 'package:fundflow_mob/features/auth/application/auth_controller.dart';
import 'package:fundflow_mob/features/auth/domain/auth_gateway.dart';
import 'package:fundflow_mob/features/auth/domain/auth_user.dart';
import 'package:fundflow_mob/features/custody/data/custody_repository.dart';
import 'package:fundflow_mob/features/custody/domain/custody_models.dart';
import 'package:fundflow_mob/features/workspace/application/workspace_controller.dart';
import 'package:fundflow_mob/features/workspace/domain/workspace_context.dart';
import 'package:fundflow_mob/core/navigation/app_page_route.dart';
import 'package:fundflow_mob/core/widgets/app_dialogs.dart';
import 'package:fundflow_mob/core/widgets/app_screen.dart';
import 'package:fundflow_mob/core/format/app_value.dart';
import 'package:fundflow_mob/core/currency/currency_repository.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/core/widgets/app_select.dart';
import 'package:fundflow_mob/core/widgets/app_text_field.dart';
import 'package:fundflow_mob/features/extracts/data/extract_repository.dart';
import 'package:fundflow_mob/features/extracts/domain/extract_models.dart';
import 'package:fundflow_mob/features/scm/data/scm_repository.dart';
import 'package:fundflow_mob/features/scm/domain/scm_models.dart';
import 'package:fundflow_mob/features/scm/presentation/scm_screens.dart';
import 'package:fundflow_mob/features/scm/presentation/scm_materials_screen.dart';
import 'package:fundflow_mob/features/workflow/data/workflow_repository.dart';
import 'package:fundflow_mob/features/workflow/domain/workflow_models.dart';
import 'package:fundflow_mob/features/workflow/presentation/approvals_screen.dart';
import 'package:fundflow_mob/features/workflow/presentation/workflow_panel.dart';

import 'support/currency_fixtures.dart';

// Covers SCM document forms, their validation and workflow actions.
void main() {
  // Reject even an extra zero while preserving valid four-place inputs.
  test('cash purchase identifies the first price beyond four places', () {
    expect(cashPurchasePriceError(['0', '1.2345']), isNull);
    for (final price in ['1.23456', '1.23450']) {
      expect(
        cashPurchasePriceError(['100', price]),
        'سعر الوحدة في البند رقم 2 يقبل 4 منازل عشرية بحد أقصى',
      );
    }
  });

  test('units for the material sheets are read from every page', () async {
    final requested = <Uri>[];
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requested.add(options.uri);
          final page = int.parse(options.uri.queryParameters['page']!);
          // The server answers in pages, never a bare list: 100 + 1 units.
          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'items': [
                  for (var i = 0; i < (page == 0 ? 100 : 1); i++)
                    {'id': 'unit-$page-$i', 'code': 'U$i', 'name': 'وحدة $i'},
                ],
                'total': 101,
                'page': page,
                'size': 100,
              },
            ),
          );
        },
      ),
    );
    final units = await ScmRepository(
      ApiClient(dio: dio, cookieJar: CookieJar()),
    ).units();

    expect(units, hasLength(101));
    expect(requested.map((uri) => uri.path).toSet(), {'/api/settings/units'});
    expect(requested.first.queryParameters['active'], 'true');
    expect(requested.map((uri) => uri.queryParameters['page']), ['0', '1']);
  });

  setUpAll(_loadFonts);

  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      withCompanyCurrency(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          // Around the navigator, so pushed pages read right to left as in the app.
          builder: (context, page) =>
              Directionality(textDirection: TextDirection.rtl, child: page!),
          home: Scaffold(body: SafeArea(child: child)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // Pins the inbox clock two days after the fixture row started waiting.
  DateTime twoDaysLater() => DateTime.utc(2026, 11, 23, 12);

  // Reading needs its permission: an approver without it gets no document and
  // no way to decide blindly.
  testWidgets('approver without the view permission cannot open or decide', (
    tester,
  ) async {
    final repository = _FakeWorkflowRepository();
    await pump(
      tester,
      ApprovalsScreen(
        repository: repository,
        permissions: const {'WORKFLOW_VIEW_ALL'},
        scm: _FakeScmRepository(),
        clock: twoDaysLater,
      ),
    );

    expect(find.text('طلبات الموافقة'), findsOneWidget);
    expect(find.text('طلب شراء'), findsOneWidget);
    expect(find.text('منذ يومين'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/approvals_390x844.png'),
    );

    await tester.tap(find.text('طلب شراء'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('لا تملك صلاحية عرض'), findsOneWidget);
    expect(find.text('موافقة'), findsNothing);
    expect(find.text('أسمنت بورتلاندي'), findsNothing);
    expect(repository.actionCount, 0);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  // The whole path: inbox, full document, confirmation, back to the inbox.
  testWidgets('approver reads the document then approves it from its page', (
    tester,
  ) async {
    final repository = _FakeWorkflowRepository();
    await pump(
      tester,
      ApprovalsScreen(
        repository: repository,
        permissions: const {'SCM_REQUESTS_VIEW'},
        scm: _FakeScmRepository(),
        clock: twoDaysLater,
      ),
    );
    final loadsBefore = repository.inboxLoads;
    await tester.tap(find.text('طلب شراء'));
    await tester.pumpAndSettle();
    expect(find.text('أسمنت بورتلاندي'), findsOneWidget);
    expect(find.text('10 طن × 500.00'), findsOneWidget);
    expect(find.text('5,000.00'), findsOneWidget);
    expect(find.text('100.00'), findsOneWidget);
    expect(find.text('5,100.00'), findsNWidgets(2));
    expect(find.text('بانتظار قرارك'), findsOneWidget);
    expect(find.text('الخطوة 1 من 2: مراجعة مدير المشروع'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/scm_document_workflow_390x844.png'),
    );

    await tester.tap(find.text('موافقة'));
    await tester.pumpAndSettle();
    expect(find.text('طلب شراء PR-104 بقيمة 5,100.00 ج.م'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/approval_sheet_390x844.png'),
    );
    await tester.tap(find.text('تأكيد موافقة'));
    await tester.pumpAndSettle();
    expect(repository.actions, ['APPROVE']);
    expect(find.text('طلبات الموافقة'), findsOneWidget);
    expect(repository.inboxLoads, loadsBefore + 1);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  // A rejection without its required reason must never reach the server.
  testWidgets('rejecting asks for a reason first', (tester) async {
    final repository = _FakeWorkflowRepository();
    await pump(
      tester,
      ApprovalsScreen(
        repository: repository,
        permissions: const {'SCM_REQUESTS_VIEW'},
        scm: _FakeScmRepository(),
      ),
    );
    await tester.tap(find.text('طلب شراء'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('رفض'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد رفض'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.actions, isEmpty);
    await tester.enterText(find.byType(TextFormField), 'السعر مرتفع');
    await tester.tap(find.text('تأكيد رفض'));
    await tester.pumpAndSettle();
    expect(repository.actions, ['REJECT']);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  // A refused decision keeps the document open so the approver can retry.
  testWidgets('a refused decision stays on the document', (tester) async {
    final repository = _FakeWorkflowRepository(refuse: true);
    await pump(
      tester,
      ApprovalsScreen(
        repository: repository,
        permissions: const {'SCM_REQUESTS_VIEW'},
        scm: _FakeScmRepository(),
      ),
    );
    await tester.tap(find.text('طلب شراء'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('موافقة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد موافقة'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('أسمنت بورتلاندي'), findsOneWidget);
    expect(find.text('تمت الموافقة'), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  // A receipt shows what arrived against what was ordered, and hides prices.
  testWidgets('receipt lines read as received out of ordered', (tester) async {
    await pump(
      tester,
      ScmDocumentsScreen(
        repository: _FakeScmRepository(receipt: true),
        kind: ScmDocumentKind.receipts,
        permissions: const {'SCM_RECEIPTS_VIEW'},
      ),
    );
    await tester.tap(find.textContaining('PR-104'));
    await tester.pumpAndSettle();
    expect(find.text('75'), findsOneWidget);
    expect(find.text('من 120 طن'), findsOneWidget);
    expect(find.text('الإجمالي'), findsNothing);
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, 0.625);
  });

  // Quantities and prices lose storage zeros only, never a digit that counts.
  test('quantities and unit prices keep every meaningful digit', () {
    expect(formatQuantity('2500.0000'), '2,500');
    expect(formatQuantity('2.5000'), '2.5');
    expect(formatQuantity('0'), '0');
    expect(formatUnitPrice('3.2000'), '3.20');
    expect(formatUnitPrice('1.2345'), '1.2345');
    expect(formatUnitPrice('-1000'), '-1,000.00');
  });

  // Arabic counts days differently for one, two, few and many.
  test('waiting time reads correctly in Arabic', () {
    expect([0, 1, 2, 5, 12].map(approvalWaitingLabel), [
      'اليوم',
      'منذ يوم',
      'منذ يومين',
      'منذ 5 أيام',
      'منذ 12 يومًا',
    ]);
  });

  // The filter is applied by the server, from the first page.
  testWidgets('document list filters by status on the server', (tester) async {
    final repository = _FakeScmRepository();
    await pump(
      tester,
      ScmDocumentsScreen(
        repository: repository,
        kind: ScmDocumentKind.orders,
        permissions: const {'SCM_ORDERS_VIEW'},
      ),
    );
    await tester.tap(find.text('الفلاتر'));
    await tester.pumpAndSettle();
    final status = tester.widget<AppSelect<String?>>(
      find.byWidgetPredicate(
        (widget) => widget is AppSelect<String?> && widget.label == 'الحالة',
      ),
    );
    status.onChanged('SUBMITTED');
    await tester.pumpAndSettle();
    await tester.tap(find.text('عرض النتائج'));
    await tester.pumpAndSettle();
    expect(repository.requestedStatuses, [null, 'SUBMITTED']);
    await tester.tap(find.text('مسح'));
    await tester.pumpAndSettle();
    expect(repository.requestedStatuses.last, isNull);
  });

  // Types without a page of their own keep the summary sheet.
  testWidgets('other document types open their workspace page', (tester) async {
    String? opened;
    await pump(
      tester,
      ApprovalsScreen(
        repository: _FakeWorkflowRepository(docType: 'CUSTODY_REQUEST'),
        permissions: const {'WORKFLOW_VIEW_ALL'},
        onOpenPage: (label) {
          opened = label;
          return true;
        },
      ),
    );
    await tester.tap(find.textContaining('PR-104').first);
    await tester.pumpAndSettle();
    expect(find.text('مسار الموافقة'), findsOneWidget);
    await tester.tap(find.text('فتح المستند'));
    await tester.pumpAndSettle();
    expect(opened, 'طلبات العهدة');
  });

  // An extract is read in full, then approved from its own page.
  testWidgets('an extract opens its page and is approved there', (
    tester,
  ) async {
    final repository = _FakeWorkflowRepository(docType: 'CONTRACTOR_EXTRACT');
    await pump(
      tester,
      ApprovalsScreen(
        repository: repository,
        permissions: const {
          'CONTRACTOR_EXTRACT_VIEW',
          'CONTRACTOR_EXTRACT_APPROVE',
        },
        extracts: _FakeExtractRepository(status: 'PENDING'),
      ),
    );
    await tester.tap(find.textContaining('PR-104').first);
    await tester.pumpAndSettle();
    expect(find.text('محارة داخلية'), findsOneWidget);
    expect(find.text('بانتظار قرارك'), findsOneWidget);
    await tester.tap(find.text('موافقة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد موافقة'));
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(repository.actions, ['APPROVE']);
    expect(repository.inboxLoads, 2);
    expect(find.text('طلبات الموافقة'), findsOneWidget);
  });

  // A notification names only the batch; its extract comes from the inbox.
  testWidgets('a measurement opens its review on the extract', (tester) async {
    final repository = _FakeWorkflowRepository(
      docType: 'MEASUREMENT_BATCH',
      parentDocId: 'extract-1',
    );
    final extracts = _FakeExtractRepository(batchId: 'request-1');
    await pump(
      tester,
      ApprovalsScreen(
        repository: repository,
        permissions: const {
          'CONTRACTOR_EXTRACT_VIEW',
          'CONTRACTOR_EXTRACT_APPROVE',
        },
        extracts: extracts,
      ),
    );
    openApproval('MEASUREMENT_BATCH', 'request-1');
    await tester.pumpAndSettle();
    expect(extracts.requestedId, 'extract-1');
    expect(find.text('مراجعة الحصر'), findsOneWidget);
    expect(find.text('المستحق بعد الاعتماد'), findsOneWidget);
    await tester.tap(find.text('موافقة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد موافقة'));
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(repository.actions, ['APPROVE']);
    expect(find.text('طلبات الموافقة'), findsOneWidget);
  });

  // The same rule as purchasing: no reading permission, no decision.
  testWidgets('an extract needs its view permission to open', (tester) async {
    final repository = _FakeWorkflowRepository(docType: 'CONTRACTOR_EXTRACT');
    await pump(
      tester,
      ApprovalsScreen(
        repository: repository,
        permissions: const {'WORKFLOW_VIEW_ALL'},
        extracts: _FakeExtractRepository(status: 'PENDING'),
      ),
    );
    await tester.tap(find.textContaining('PR-104').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('لا تملك صلاحية عرض'), findsOneWidget);
    expect(find.text('محارة داخلية'), findsNothing);
    expect(repository.actionCount, 0);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  testWidgets('a notification opens its document straight away', (
    tester,
  ) async {
    await pump(
      tester,
      ApprovalsScreen(
        repository: _FakeWorkflowRepository(),
        permissions: const {'SCM_REQUESTS_VIEW'},
        scm: _FakeScmRepository(),
      ),
    );
    openApproval('PURCHASE_REQUEST', 'request-1', title: 'طلب شراء جديد');
    await tester.pumpAndSettle();
    expect(find.text('أسمنت بورتلاندي'), findsOneWidget);
    expect(find.text('بانتظار قرارك'), findsOneWidget);
  });

  testWidgets('workflow panel can be attached to any document screen', (
    tester,
  ) async {
    final repository = _FakeWorkflowRepository();
    var changed = false;
    await pump(
      tester,
      ListView(
        padding: const EdgeInsets.all(16),
        children: [
          WorkflowPanel(
            repository: repository,
            docType: 'PURCHASE_ORDER',
            docId: 'order-1',
            onChanged: () => changed = true,
          ),
        ],
      ),
    );

    expect(find.text('مسار الموافقة'), findsOneWidget);
    expect(find.text('مراجعة مدير المشروع'), findsWidgets);
    expect(find.text('بانتظار: المدير الحالي'), findsOneWidget);
    await tester.tap(find.text('موافقة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد موافقة'));
    await tester.pumpAndSettle();
    expect(repository.actionCount, 1);
    expect(changed, isTrue);
  });

  testWidgets('site engineer can open purchase request creation', (
    tester,
  ) async {
    await pump(
      tester,
      ScmDocumentsScreen(
        repository: _FakeScmRepository(),
        kind: ScmDocumentKind.requests,
        permissions: const {'SCM_REQUESTS_CREATE'},
      ),
    );

    expect(find.text('طلبات الشراء'), findsOneWidget);
    expect(find.text('طلب جديد'), findsOneWidget);
    expect(find.textContaining('PR-104'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/scm_requests_390x844.png'),
    );

    await tester.tap(find.text('طلب جديد'));
    await tester.pumpAndSettle();
    expect(find.text('طلب شراء جديد'), findsOneWidget);
    expect(find.text('بيانات الطلب'), findsOneWidget);
    expect(find.text('إضافة بند'), findsOneWidget);
    await tester.ensureVisible(find.text('إضافة بند'));
    await tester.tap(find.text('إضافة بند'));
    await tester.pumpAndSettle();
    expect(find.text('النموذج'), findsOneWidget);
    expect(find.text('الكمية *'), findsOneWidget);
    expect(find.text('حفظ الطلب'), findsOneWidget);
  });

  testWidgets('draft SCM request opens a populated edit form', (tester) async {
    await pump(
      tester,
      ScmDocumentsScreen(
        repository: _FakeScmRepository(draft: true),
        kind: ScmDocumentKind.requests,
        permissions: const {'SCM_REQUESTS_CREATE'},
      ),
    );

    await tester.tap(find.textContaining('PR-104'));
    await tester.pumpAndSettle();
    expect(find.text('تعديل'), findsOneWidget);
    await tester.tap(find.text('تعديل'));
    await tester.pumpAndSettle();
    expect(find.text('تعديل طلب الشراء'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'ملاحظات'), findsOneWidget);
    expect(find.text('أسمنت بورتلاندي'), findsWidgets);
  });

  testWidgets('stock balances are readable on mobile cards', (tester) async {
    await pump(tester, ScmStockScreen(repository: _FakeScmRepository()));

    expect(find.text('أرصدة المخازن'), findsOneWidget);
    expect(find.text('أسمنت بورتلاندي'), findsOneWidget);
    expect(find.text('1250 طن'), findsOneWidget);
  });

  testWidgets('purchasing manager can open a complete purchase order form', (
    tester,
  ) async {
    await pump(
      tester,
      ScmDocumentsScreen(
        repository: _FakeScmRepository(),
        kind: ScmDocumentKind.orders,
        permissions: const {'SCM_ORDERS_MANAGE'},
      ),
    );

    expect(find.text('أمر جديد'), findsOneWidget);
    await tester.tap(find.text('أمر جديد'));
    await tester.pumpAndSettle();
    expect(find.text('أمر شراء جديد'), findsOneWidget);
    expect(find.text('بيانات أمر الشراء'), findsOneWidget);
    expect(find.text('المورد'), findsOneWidget);
    expect(find.text('المستلم'), findsOneWidget);
    expect(find.text('مصاريف النقل'), findsOneWidget);
    await tester.ensureVisible(find.text('إضافة بند'));
    await tester.tap(find.text('إضافة بند'));
    await tester.pumpAndSettle();
    expect(find.text('سعر الوحدة *'), findsOneWidget);
    expect(find.text('حفظ الأمر'), findsOneWidget);
  });

  // The cash invoice must flag the offending line before it tries to upload.
  testWidgets('cash buyer sees the price refusal on the invoice form', (
    tester,
  ) async {
    await pump(
      tester,
      ScmDocumentsScreen(
        repository: _FakeScmRepository(),
        kind: ScmDocumentKind.cashPurchases,
        permissions: const {
          'SCM_CASH_PURCHASES_CREATE',
          'CUSTODY_EXPENSE_CREATE',
        },
      ),
    );

    expect(find.text('فاتورة جديدة'), findsOneWidget);
    await tester.tap(find.text('فاتورة جديدة'));
    await tester.pumpAndSettle();
    expect(find.text('فاتورة شراء نقدي جديدة'), findsOneWidget);
    expect(find.text('بند الصرف *'), findsOneWidget);
    expect(find.text('رقم الفاتورة'), findsOneWidget);
    expect(find.text('مصاريف النقل'), findsOneWidget);
    expect(find.text('إرفاق صور الفاتورة'), findsOneWidget);
    expect(find.text('حفظ الفاتورة'), findsOneWidget);

    // Use the first available fixture option for the requested field.
    Future<void> chooseFirst(String label) async {
      final select = tester.widget<AppSelect<String>>(
        find.byWidgetPredicate(
          (widget) => widget is AppSelect<String> && widget.label == label,
        ),
      );
      select.onChanged(select.options.first.value);
      await tester.pumpAndSettle();
    }

    // Enter the unrounded text in the line editor.
    Future<void> enterNumber(String label, String value) async {
      final field = find.byWidgetPredicate(
        (widget) => widget is AppTextField && widget.label == label,
      );
      await tester.ensureVisible(field);
      await tester.enterText(field, value);
      await tester.pumpAndSettle();
    }

    // Reads the options a select offers now.
    List<String> offered(String label) => tester
        .widget<AppSelect<String>>(
          find.byWidgetPredicate(
            (widget) => widget is AppSelect<String> && widget.label == label,
          ),
        )
        .options
        .map((option) => option.label)
        .toList();

    // Only the centre's warehouse is offered, and it decides the categories.
    expect(find.text('اختر المخزن أولًا'), findsOneWidget);
    expect(offered('المخزن *'), hasLength(1));
    await chooseFirst('المخزن *');
    expect(offered('بند الصرف *'), ['محارة', 'محارة / خامات']);
    await chooseFirst('بند الصرف *');
    await tester.ensureVisible(find.text('إضافة بند'));
    await tester.tap(find.text('إضافة بند'));
    await tester.pumpAndSettle();
    await chooseFirst('الخامة *');
    await enterNumber('الكمية *', '1000');
    await enterNumber('سعر الوحدة *', '1.23456');
    await tester.ensureVisible(find.text('حفظ البند'));
    await tester.tap(find.text('حفظ البند'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ الفاتورة'));
    await tester.pumpAndSettle();
    expect(
      find.text('سعر الوحدة في البند رقم 1 يقبل 4 منازل عشرية بحد أقصى'),
      findsOneWidget,
    );
  });

  group('under the company bar', () {
    // Signs in and opens the purchase requests inside the real shell.
    Future<void> pumpShell(WidgetTester tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final auth = AuthController(_SignedInGateway());
      await auth.initialize();
      await tester.pumpWidget(
        FundFlowApp(
          authController: auth,
          workspaceController: WorkspaceController.seeded(
            custody: CustodyRepository(_client()),
            scm: _FakeScmRepository(),
            context: const WorkspaceContext(
              theme: FundFlowBrand.evergreen,
              companyName: 'شركة العاصمة',
              activeCompanyId: 'company-1',
              permissions: {'SCM_REQUESTS_VIEW', 'SCM_STOCK_VIEW'},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _openFromMenu(tester, 'طلبات الشراء');
    }

    // The bar is in reach on a detail page, and sits above it.
    void expectBarOver(WidgetTester tester, Finder page) {
      final menu = find.byTooltip('فتح القائمة').hitTestable();
      expect(menu, findsOneWidget);
      expect(find.byTooltip('الإشعارات').hitTestable(), findsOneWidget);
      expect(
        tester.getBottomLeft(menu).dy,
        lessThanOrEqualTo(tester.getTopLeft(page).dy),
      );
    }

    testWidgets(
      'a document opens under the bar and back returns',
      (tester) async {
        await pumpShell(tester);
        final document = find.byType(AppDetailScaffold);
        for (final leave in [
          () => tester.binding.handlePopRoute(),
          () => tester.timedDragFrom(
            const Offset(385, 400),
            const Offset(-300, 0),
            const Duration(milliseconds: 300),
          ),
        ]) {
          await tester.tap(find.textContaining('PR-104').first);
          await tester.pumpAndSettle();
          expect(document, findsOneWidget);
          expectBarOver(tester, document);
          await leave();
          await tester.pumpAndSettle();
          expect(document, findsNothing);
          expect(find.byType(ScmDocumentsScreen), findsOneWidget);
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets('the menu closes an open document', (tester) async {
      await pumpShell(tester);
      await tester.tap(find.textContaining('PR-104').first);
      await tester.pumpAndSettle();
      await _openFromMenu(tester, 'أرصدة المخازن');
      expect(find.byType(AppDetailScaffold), findsNothing);
      expect(find.byType(ScmStockScreen), findsOneWidget);
    });

    testWidgets('the menu never drops unsaved entries silently', (
      tester,
    ) async {
      await pumpShell(tester);
      Navigator.of(tester.element(find.byType(ScmDocumentsScreen))).push(
        AppPageRoute<void>(
          builder: (_) => const AppUnsavedGuard(
            changed: true,
            child: AppDetailScaffold(title: 'نموذج', body: SizedBox.expand()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _openFromMenu(tester, 'أرصدة المخازن');
      expect(find.text('الخروج دون حفظ'), findsOneWidget);
      expect(find.byType(ScmStockScreen), findsNothing);
      await tester.tap(find.text('متابعة الإدخال'));
      await tester.pumpAndSettle();
      expect(find.text('نموذج'), findsOneWidget);
    });
  });

  testWidgets('materials screen opens complete add material form', (
    tester,
  ) async {
    await pump(
      tester,
      ScmMaterialsScreen(
        repository: _FakeScmRepository(),
        canManage: true,
        catalogAccess: true,
      ),
    );

    expect(find.text('الخامات'), findsOneWidget);
    expect(find.text('أسمنت بورتلاندي'), findsOneWidget);
    expect(find.text('خامة جديدة'), findsOneWidget);
    await tester.tap(find.text('خامة جديدة'));
    await tester.pumpAndSettle();
    expect(find.text('إضافة خامة'), findsOneWidget);
    expect(find.text('كود الخامة *'), findsOneWidget);
    expect(find.text('اسم الخامة *'), findsOneWidget);
    expect(find.text('الوحدة الأساسية *'), findsOneWidget);
    expect(find.text('الخامة نشطة'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/scm_add_material_390x844.png'),
    );
  });
}

// Opens a purchasing page from the side menu.
Future<void> _openFromMenu(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip('فتح القائمة'));
  await tester.pumpAndSettle();
  final entry = find.descendant(
    of: find.byType(Drawer),
    matching: find.text(label),
  );
  if (entry.evaluate().isEmpty) {
    await tester.tap(find.text('المشتريات والمخازن'));
    await tester.pumpAndSettle();
  }
  await tester.tap(entry);
  await tester.pumpAndSettle();
}

class _SignedInGateway implements AuthGateway {
  @override
  String get savedTenant => 'SHG';

  // One ordinary user, signed in already.
  @override
  Future<AuthUser?> currentUser() async => const AuthUser(
    id: 'user-1',
    name: 'أحمد محمد',
    username: 'ahmed',
    platformAdmin: false,
  );

  // Never reached: the user is signed in.
  @override
  Future<AuthUser> login({
    required String tenant,
    required String username,
    required String password,
    String? code,
  }) async => (await currentUser())!;

  // Nothing to end on a fake server.
  @override
  Future<void> logout() async {}
}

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

class _FakeWorkflowRepository extends WorkflowRepository {
  _FakeWorkflowRepository({
    this.docType = 'PURCHASE_REQUEST',
    this.parentDocId,
    this.refuse = false,
  }) : super(_client());

  final String docType;

  /// The extract of a measurement row.
  final String? parentDocId;

  /// Makes every decision fail, as when someone else decided first.
  final bool refuse;
  final List<String> actions = [];
  int inboxLoads = 0;

  int get actionCount => actions.length;

  WorkflowInboxRow get row => WorkflowInboxRow(
    docType: docType,
    docTypeName: 'طلب شراء',
    docId: 'request-1',
    parentDocId: parentDocId,
    number: 'PR-104',
    title: 'خامات مشروع العاصمة',
    amount: '125000',
    step: 'مراجعة مدير المشروع',
    submittedBy: WorkflowPerson(id: 'user-1', name: 'م. أحمد حسن'),
    submittedAt: '2026-11-21T09:00:00Z',
    waitingSince: '2026-11-21T09:00:00Z',
  );

  @override
  Future<WorkflowInbox> inbox({
    String stage = 'APPROVAL',
    bool all = false,
    int page = 0,
    int size = 20,
  }) async {
    inboxLoads++;
    return WorkflowInbox(
      items: stage == 'APPROVAL' ? [row] : const [],
      total: stage == 'APPROVAL' ? 1 : 0,
      page: page,
      size: size,
    );
  }

  @override
  Future<WorkflowInboxCount> count() async =>
      const WorkflowInboxCount(count: 1, awaitingCompletion: 2);

  @override
  Future<WorkflowState> state(
    String docType,
    String docId,
  ) async => const WorkflowState(
    status: 'PENDING',
    currentStep: 'مراجعة مدير المشروع',
    actions: [
      WorkflowAction(code: 'APPROVE', label: 'موافقة', commentRequired: false),
      WorkflowAction(code: 'REJECT', label: 'رفض', commentRequired: true),
      WorkflowAction(
        code: 'WITHDRAW',
        label: 'سحب الطلب',
        commentRequired: false,
      ),
    ],
    steps: [
      WorkflowStep(
        name: 'مراجعة مدير المشروع',
        status: 'CURRENT',
        approvers: ['دور: مدير المشروع'],
        waitingFor: [WorkflowPerson(id: 'manager-1', name: 'المدير الحالي')],
      ),
      WorkflowStep(
        name: 'اعتماد المشتريات',
        status: 'WAITING',
        approvers: ['دور: مدير المشتريات'],
        waitingFor: [],
      ),
    ],
    history: [],
  );

  @override
  Future<WorkflowState> act({
    required String docType,
    required String docId,
    required String action,
    String? comment,
  }) async {
    if (refuse) throw Exception('refused');
    actions.add(action);
    return state(docType, docId);
  }
}

class _FakeScmRepository extends ScmRepository {
  _FakeScmRepository({this.draft = false, this.receipt = false})
    : super(_client());

  final bool draft;

  /// Answers with a partly received receipt, which carries no prices.
  final bool receipt;

  // The purchase order form's currencies, without a network.
  @override
  CurrencyRepository get currencies => FakeCurrencyRepository();

  /// The status sent with each list request, in order.
  final List<String?> requestedStatuses = [];

  static const warehouse = ScmWarehouseOption(
    costCenterId: 'center-1',
    id: 'warehouse-1',
    code: 'WH-01',
    name: 'مخزن مشروع العاصمة',
  );

  @override
  Future<ScmPage<ScmDocumentSummary>> documents(
    ScmDocumentKind kind, {
    int page = 0,
    int size = 20,
    String? status,
    String? warehouseId,
  }) async {
    requestedStatuses.add(status);
    return ScmPage(
      items: [
        ScmDocumentSummary(
          id: 'request-1',
          documentNo: 'PR-104',
          date: '2026-11-21',
          status: draft ? 'DRAFT' : 'SUBMITTED',
          warehouse: warehouse,
          party: 'م. أحمد حسن',
          lineCount: 3,
        ),
      ],
      total: 1,
      page: page,
      size: size,
    );
  }

  @override
  Future<ScmDocumentDetail> document(ScmDocumentKind kind, String id) async {
    if (receipt) return _partReceipt(id);
    return ScmDocumentDetail(
      id: id,
      documentNo: 'PR-104',
      date: '2026-11-21',
      status: draft ? 'DRAFT' : 'SUBMITTED',
      warehouse: warehouse,
      party: 'م. أحمد حسن',
      notes: 'توريد عاجل',
      total: '5100.00',
      transportCost: '100.00',
      currencyId: egpId,
      currency: 'EGP',
      pricesVisible: true,
      needDate: '2026-11-28',
      lines: const [
        ScmDocumentLine(
          id: 'line-1',
          material: ScmRef(
            id: 'material-1',
            code: 'MAT-01',
            name: 'أسمنت بورتلاندي',
          ),
          unitRef: ScmRef(id: 'unit-1', code: 'TON', name: 'طن'),
          description: 'أسمنت بورتلاندي',
          unit: 'طن',
          quantity: '10',
          unitPrice: '500.00',
          total: '5000.00',
        ),
      ],
      version: 2,
    );
  }

  /// 75 of 120 arrived, in the server's own response shape.
  ScmDocumentDetail _partReceipt(String id) => ScmDocumentDetail.fromJson({
    'id': id,
    'documentNo': 'GR-26/0001',
    'dateTrx': '2026-11-21',
    'status': 'CONFIRMED',
    'orderNo': 'PO-26/0046',
    'warehouse': {'id': 'warehouse-1', 'name': 'مخزن مشروع العاصمة'},
    'lines': [
      {
        'id': 'line-1',
        'material': {'id': 'material-1', 'name': 'أسمنت بورتلاندي'},
        'unit': {'id': 'unit-1', 'name': 'طن'},
        'receivedQuantity': '75.0000',
        'orderedQuantity': '120.0000',
      },
    ],
    'version': 1,
  });

  // One main category with its child, as the warehouse's centre offers them.
  @override
  Future<List<ExpenseReference>> cashPurchaseCategories(String centerId) async {
    expect(centerId, 'center-1');
    return offeredCategories([
      {'id': 'plaster', 'name': 'محارة', 'code': '1', 'parentId': null},
      {'id': 'sand', 'name': 'خامات', 'code': '2', 'parentId': 'plaster'},
    ]);
  }

  @override
  Future<ScmOptions> options() async => const ScmOptions(
    warehouses: [
      warehouse,
      ScmWarehouseOption(id: 'main', name: 'المخزن الرئيسي'),
    ],
    members: [ScmRef(id: 'member-1', name: 'م. أحمد حسن')],
    suppliers: [ScmRef(id: 'supplier-1', name: 'شركة النيل للتوريدات')],
    materials: [
      ScmMaterial(
        id: 'material-1',
        code: 'MAT-01',
        name: 'أسمنت بورتلاندي',
        units: [ScmMaterialUnit(id: 'unit-1', code: 'TON', name: 'طن')],
      ),
    ],
  );

  @override
  Future<List<ScmStockBalance>> stock() async => const [
    ScmStockBalance(
      warehouse: warehouse,
      material: ScmRef(id: 'material-1', name: 'أسمنت بورتلاندي'),
      unit: ScmRef(id: 'unit-1', name: 'طن'),
      quantity: '1250',
    ),
  ];

  @override
  Future<List<ScmCatalogMaterial>> materials({
    required bool catalogAccess,
  }) async => const [
    ScmCatalogMaterial(
      id: 'material-1',
      code: 'CEM-001',
      name: 'أسمنت بورتلاندي',
      baseUnit: ScmRef(id: 'unit-1', code: 'KG', name: 'كيلوجرام'),
      description: 'أسمنت للاستخدامات الخرسانية وأعمال المباني',
      active: true,
      conversions: [
        ScmMaterialConversion(
          id: 'conversion-1',
          unit: ScmRef(id: 'unit-1', code: 'KG', name: 'كيلوجرام'),
          conversionToBase: '1',
          version: 1,
        ),
        ScmMaterialConversion(
          id: 'conversion-2',
          unit: ScmRef(id: 'unit-2', code: 'BAG', name: 'شيكارة'),
          conversionToBase: '50',
          purchaseIncrement: '1',
          version: 1,
        ),
      ],
      version: 2,
    ),
  ];

  @override
  Future<List<ScmRef>> units() async => const [
    ScmRef(id: 'unit-1', code: 'KG', name: 'كيلوجرام'),
    ScmRef(id: 'unit-2', code: 'BAG', name: 'شيكارة'),
    ScmRef(id: 'unit-3', code: 'TON', name: 'طن'),
  ];
}

/// Serves one extract, with a measurement waiting on it when [batchId] is set.
class _FakeExtractRepository extends ExtractRepository {
  _FakeExtractRepository({this.status = 'APPROVED', this.batchId})
    : super(_client());

  final String status;
  final String? batchId;
  String? requestedId;

  // Remembers which extract was asked for.
  @override
  Future<ContractorExtract> get(String id) async {
    requestedId = id;
    return ContractorExtract(
      id: 'extract-1',
      contractorId: 'contractor-1',
      contractorName: 'مقاول المحارة',
      centerId: 'center-1',
      centerName: 'مشروع العاصمة',
      extractNo: 7,
      extractDate: '2026-12-22',
      status: status,
      version: 0,
      financialsVisible: true,
      net: '600',
      settled: '0',
      outstanding: '600',
      valueAtCompletion: '1000',
      pendingMeasurements: [
        if (batchId != null)
          PendingMeasurement(
            batchId: batchId,
            lineCount: 1,
            change: '200',
            netAfter: '800',
          ),
      ],
      items: [
        ExtractItem(
          id: 'item-1',
          lineTypeId: 'work',
          lineTypeName: 'أعمال',
          behaviour: 'WORK',
          lineNo: 1,
          description: 'محارة داخلية',
          unitId: 'metre',
          unitName: 'م²',
          quantity: '100',
          rate: '10',
          percentage: '0.6',
          amount: '600',
          pendingPercentage: batchId == null ? null : '0.8',
          pendingChange: batchId == null ? null : '200',
          pendingMeasurementId: batchId == null ? null : 'measurement-1',
          pendingBatchId: batchId,
        ),
      ],
    );
  }
}
