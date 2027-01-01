import 'dart:async';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/core/widgets/app_select.dart';
import 'package:fundflow_mob/core/widgets/app_sheet.dart';
import 'package:fundflow_mob/core/widgets/app_text_field.dart';
import 'package:fundflow_mob/features/custody/data/custody_repository.dart';
import 'package:fundflow_mob/features/custody/domain/custody_models.dart';
import 'package:fundflow_mob/features/treasury/data/treasury_repository.dart';
import 'package:fundflow_mob/features/treasury/domain/treasury_models.dart';
import 'package:fundflow_mob/features/treasury/presentation/treasury_screen.dart';
import 'package:fundflow_mob/features/workflow/data/workflow_repository.dart';
import 'package:fundflow_mob/features/workflow/domain/workflow_models.dart';

import 'support/currency_fixtures.dart';

void main() {
  setUpAll(_loadFonts);

  testWidgets('treasury movement type changes its conditional fields', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: TreasuryScreen(
              repository: _FakeTreasuryRepository(),
              custody: _FakeCustodyRepository(),
              workflow: _FakeWorkflowRepository(),
              permissions: const {
                'TREASURY_VIEW',
                'TREASURY_OPERATE',
                'TREASURY_APPROVE',
                'INTERCOMPANY_VIEW',
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Without company custody access, only the treasury's own balance.
    expect(find.text('رصيد الخزنة'), findsOneWidget);
    expect(find.text('الرصيد الكلي'), findsNothing);
    expect(find.text('EGP'), findsOneWidget);
    expect(find.text('حركات الخزنة'), findsOneWidget);
    expect(find.text('كشف الحساب'), findsOneWidget);
    expect(find.text('سلف'), findsOneWidget);
    expect(find.text('مساهمات'), findsOneWidget);
    expect(tester.getTopLeft(find.text('مساهمات')).dx, greaterThanOrEqualTo(0));
    expect(tester.getTopRight(find.text('مساهمات')).dx, lessThanOrEqualTo(390));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/treasury_390x844.png'),
    );

    await tester.tap(find.text('كشف الحساب'));
    await tester.pumpAndSettle();
    expect(find.text('الرصيد الافتتاحي'), findsOneWidget);
    expect(find.text('الوارد'), findsOneWidget);
    expect(find.text('الرصيد الختامي'), findsOneWidget);
    // Each summary card shows the exact amount with the currency beside it.
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics && widget.properties.label == '50,000.00 EGP',
      ),
      findsWidgets,
    );
    final reverseButtons = find.widgetWithText(OutlinedButton, 'عكس');
    expect(reverseButtons, findsWidgets);
    expect(
      tester.getSize(reverseButtons.first).width,
      greaterThanOrEqualTo(88),
    );
    expect(
      tester.getSize(reverseButtons.first).height,
      greaterThanOrEqualTo(44),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/treasury_ledger_390x844.png'),
    );

    await tester.tap(find.text('حركات الخزنة'));
    await tester.pumpAndSettle();

    // Movements open in a sheet whose decision is the generic approval panel.
    await tester.tap(find.text('إيداع بالخزنة').last);
    await tester.pumpAndSettle();
    expect(find.text('تفاصيل حركة الخزنة'), findsOneWidget);
    expect(find.text('بانتظار قرارك'), findsOneWidget);
    expect(find.text('موافقة'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/treasury_detail_390x844.png'),
    );
    await tester.tap(find.text('رفض'));
    await tester.pumpAndSettle();
    expect(find.textContaining('سبب القرار'), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('حركة جديدة'));
    await tester.pumpAndSettle();
    expect(find.text('مركز التكلفة (اختياري)'), findsOneWidget);
    expect(find.text('نوع الإيداع (اختياري)'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/treasury_movement_390x844.png'),
    );

    await tester.tap(find.text('صرف مباشر').last);
    await tester.pumpAndSettle();
    // The invoice choices require a selected centre.
    expect(find.text('بند الصرف'), findsNothing);
    expect(find.text('نوع المستند'), findsOneWidget);

    await tester.tap(find.text('تحويل بين الخزن'));
    await tester.pumpAndSettle();
    expect(find.text('الخزنة المستقبلة'), findsOneWidget);
    expect(find.text('بند الصرف'), findsNothing);

    await tester.tap(find.text('تحويل إلى عهدة').last);
    await tester.pumpAndSettle();
    expect(find.text('صاحب العهدة'), findsOneWidget);

    await tester.tap(find.text('رد إلى الخزنة').last);
    await tester.pumpAndSettle();
    expect(find.text('طريقة الاستلام'), findsOneWidget);

    await tester.tap(find.text('تصحيح رصيد').last);
    await tester.pumpAndSettle();
    expect(find.text('طريقة الدفع'), findsNothing);
    expect(find.text('طريقة الاستلام'), findsNothing);
  });

  testWidgets('quick actions and intercompany content use mobile cards', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: TreasuryScreen(
              repository: _FakeTreasuryRepository(),
              custody: _FakeCustodyRepository(),
              permissions: const {
                'TREASURY_VIEW',
                'TREASURY_OPERATE',
                'TREASURY_APPROVE',
                'INTERCOMPANY_VIEW',
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('إجراءات سريعة'));
    await tester.pumpAndSettle();
    expect(find.text('إضافة صرف مباشر'), findsOneWidget);
    expect(find.text('رد إلى الخزنة'), findsOneWidget);
    expect(find.text('تحويل إلى عهدة'), findsOneWidget);
    expect(find.text('إيداع بالخزنة'), findsWidgets);
    expect(find.text('تصحيح رصيد'), findsOneWidget);
    final quickActionTitle = tester.widget<Text>(find.text('إضافة صرف مباشر'));
    expect(quickActionTitle.style?.fontSize, 12.5);
    final quickActionButton = find.ancestor(
      of: find.text('إضافة صرف مباشر'),
      matching: find.byType(InkWell),
    );
    expect(tester.getSize(quickActionButton).height, greaterThanOrEqualTo(80));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/treasury_quick_actions_390x844.png'),
    );
    await tester.tap(find.text('إخفاء الإجراءات'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('سلف'));
    await tester.pumpAndSettle();
    expect(find.text('سلفة جديدة'), findsOneWidget);
    expect(find.text('الإدارة المالية'), findsOneWidget);
    expect(find.text('من سكاي هاوس'), findsOneWidget);
    expect(find.text('تسجيل دفعة'), findsOneWidget);
    expect(find.text('المتبقي'), findsOneWidget);

    await tester.tap(find.text('مساهمات'));
    await tester.pumpAndSettle();
    expect(find.text('مساهمة جديدة'), findsOneWidget);
    expect(find.text('مساهمة'), findsOneWidget);
    expect(find.textContaining('مستحقات الإدارة المالية'), findsOneWidget);
    expect(find.text('عكس الحركة'), findsOneWidget);

    await tester.ensureVisible(find.text('عكس الحركة'));
    await tester.tap(find.text('عكس الحركة'));
    await tester.pumpAndSettle();
    expect(find.text('عكس التحويل'), findsOneWidget);
    expect(find.text('التاريخ *'), findsOneWidget);
    expect(find.text('السبب *'), findsOneWidget);
    expect(find.text('تأكيد العكس'), findsOneWidget);
  });

  testWidgets(
    'approving a movement acts on its own workflow type and reloads',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final repository = _DelayedReviewTreasuryRepository();
      final workflow = _FakeWorkflowRepository();

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: TreasuryScreen(
                repository: repository,
                custody: _FakeCustodyRepository(),
                workflow: workflow,
                permissions: const {'TREASURY_VIEW', 'TREASURY_APPROVE'},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('إيداع بالخزنة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('موافقة'));
      await tester.pumpAndSettle();
      // The server now reports the movement executed.
      repository.completeReview();
      await tester.tap(find.text('تأكيد موافقة'));
      await tester.pumpAndSettle();

      expect(workflow.actions, [('TREASURY_OPERATION', 'APPROVE')]);
      expect(repository.reviewStarted, isFalse);
      expect(find.text('معتمدة'), findsOneWidget);
      // The decision reloads the list and the tab, not the form options.
      expect(repository.listLoads, 2);
      expect(repository.optionLoads, 1);
    },
  );

  testWidgets('a movement notification opens its sheet, ready to review', (
    tester,
  ) async {
    final repository = _FakeTreasuryRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: TreasuryScreen(
              repository: repository,
              custody: _FakeCustodyRepository(),
              workflow: _FakeWorkflowRepository(),
              permissions: const {'TREASURY_VIEW', 'TREASURY_APPROVE'},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    focusMovement('movement-9');
    await tester.pumpAndSettle();
    expect(repository.askedMovements, ['movement-9']);
    expect(find.text('تفاصيل حركة الخزنة'), findsOneWidget);
    expect(find.text('بانتظار قرارك'), findsOneWidget);
    expect(find.text('إيداع من الإشعار'), findsOneWidget);
  });

  // A supplier payment is reviewed and reversed from its own document, never from the treasury.
  testWidgets(
    'a movement posted by a document offers no decision or reversal',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: TreasuryScreen(
                repository: _LinkedMovementRepository(),
                custody: _FakeCustodyRepository(),
                workflow: _FakeWorkflowRepository(),
                permissions: const {'TREASURY_VIEW', 'TREASURY_APPROVE'},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      focusMovement('movement-9');
      await tester.pumpAndSettle();
      expect(find.text('سداد فاتورة مورد'), findsOneWidget);
      expect(find.textContaining('من المستند نفسه'), findsOneWidget);
      expect(find.text('بانتظار قرارك'), findsNothing);

      Navigator.of(tester.element(find.text('تفاصيل حركة الخزنة'))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('كشف الحساب'));
      await tester.pumpAndSettle();
      expect(find.text('TRX-002'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'عكس'), findsNothing);
    },
  );

  // A treasury statement is saved on its category without any image.
  testWidgets('a direct expense statement is saved without images', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1600);
    addTearDown(tester.view.reset);
    final repository = _StatementTreasuryRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: TreasuryScreen(
              repository: repository,
              custody: _FakeCustodyRepository(),
              workflow: _FakeWorkflowRepository(),
              permissions: const {'TREASURY_VIEW', 'TREASURY_OPERATE'},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('حركة جديدة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('صرف مباشر').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('بيان'));
    await tester.pumpAndSettle();
    expect(find.text('صور البيان (اختياري)'), findsOneWidget);
    expect(find.text('المقاول'), findsNothing);

    // Opens a dropdown by its label and picks an option.
    Future<void> choose(String label, String option) async {
      final select = find.byWidgetPredicate(
        (widget) => widget is AppSelect<String> && widget.label == label,
      );
      await tester.ensureVisible(select);
      await tester.pumpAndSettle();
      await tester.tap(select);
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    await choose('مركز التكلفة', 'مشروع العاصمة');
    await choose('بند الصرف', 'نقل');
    await tester.enterText(
      find.descendant(
        of: find.byType(AppAmountField),
        matching: find.byType(EditableText),
      ),
      '25.10',
    );
    await tester.enterText(
      find.descendant(
        of: find.byWidgetPredicate(
          (widget) => widget is AppTextField && widget.label == 'البيان',
        ),
        matching: find.byType(EditableText),
      ),
      'نقل معدات',
    );
    await tester.ensureVisible(find.textContaining('إرسال').last);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('إرسال').last);
    await tester.pumpAndSettle(const Duration(seconds: 1));

    expect(repository.saved, ('STATEMENT', 'category-1', '25.10', 0));
  });

  testWidgets('movements show before the form options, which a sheet awaits', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final repository = _SlowOptionsTreasuryRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: TreasuryScreen(
              repository: repository,
              custody: _FakeCustodyRepository(),
              permissions: const {'TREASURY_VIEW', 'TREASURY_OPERATE'},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('إيداع نقدي بالخزنة'), findsOneWidget);
    expect(repository.optionLoads, 1);

    // Two taps while the options are on the way open one sheet, once
    // they arrive, from the same request.
    await tester.tap(find.text('حركة جديدة'));
    await tester.pump();
    await tester.tap(find.text('حركة جديدة'));
    await tester.pumpAndSettle();
    expect(find.text('نوع الإيداع (اختياري)'), findsNothing);

    repository.releaseOptions();
    await tester.pumpAndSettle();
    expect(find.text('نوع الإيداع (اختياري)'), findsOneWidget);
    expect(repository.optionLoads, 1);
  });

  testWidgets('company custody viewers see the balance split as on the web', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: TreasuryScreen(
              repository: _FakeTreasuryRepository(),
              custody: _FakeCustodyRepository(),
              permissions: const {'TREASURY_VIEW', 'CUSTODY_COMPANY_VIEW'},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('الرصيد الكلي'), findsOneWidget);
    expect(find.text('رصيد الخزنة'), findsOneWidget);
    expect(find.text('رصيد العهد الحالي'), findsOneWidget);
  });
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

/// A treasury whose only movement and ledger entry were posted by a supplier payment.
class _LinkedMovementRepository extends _FakeTreasuryRepository {
  // Reads the movement the way the server sends a linked one.
  @override
  Future<TreasuryMovement> movement(String id) async =>
      TreasuryMovement.fromJson({
        'id': id,
        'treasuryId': 'treasury-1',
        'type': 'DIRECT_EXPENSE',
        'status': 'PENDING',
        'amount': '900.00',
        'entryDate': '2026-10-27',
        'version': 1,
        'docType': 'SUPPLIER_INVOICE_PAYMENT',
        'sourceType': 'SUPPLIER_INVOICE_PAYMENT',
        'sourceId': 'payment-1',
      });

  // Reads one executed expense that carries its source document.
  @override
  Future<TreasuryLedgerPage> ledger({
    required String treasuryId,
    String direction = '',
    int page = 0,
    int size = 20,
  }) async => TreasuryLedgerPage.fromJson({
    'items': [
      {
        'operationId': 'operation-2',
        'referenceNo': 'TRX-002',
        'type': 'DIRECT_EXPENSE',
        'status': 'EXECUTED',
        'direction': 'OUT',
        'amount': '900.00',
        'balanceAfter': '49100.00',
        'entryDate': '2026-10-27',
        'sourceType': 'SUPPLIER_INVOICE_PAYMENT',
      },
    ],
    'total': 1,
  });
}

/// Offers one category and records the direct expense it is asked to save.
class _StatementTreasuryRepository extends _FakeTreasuryRepository {
  (String, String?, String, int)? saved;

  // One category is offered on any centre.
  @override
  Future<List<ExpenseReference>> invoiceCategories(String centerId) async =>
      const [ExpenseReference(id: 'category-1', name: 'نقل', code: 'EXP-1')];

  // No cost directions are set up.
  @override
  Future<DirectionOptions> directionOptions() async =>
      DirectionOptions.fromJson(const {});

  // Keeps what the form submitted.
  @override
  Future<void> createDirectExpense({
    required String treasuryId,
    required String amount,
    required String entryDate,
    required String description,
    required String method,
    required String centerId,
    String? categoryId,
    String? costDirectionId,
    required String evidenceType,
    String? contractorId,
    List<String> invoicePaths = const [],
  }) async {
    saved = (evidenceType, categoryId, amount, invoicePaths.length);
  }
}

class _FakeTreasuryRepository extends TreasuryRepository {
  _FakeTreasuryRepository()
    : super(ApiClient(dio: Dio(), cookieJar: CookieJar()));

  @override
  Future<TreasuryBalances> balances(String treasuryId) async =>
      const TreasuryBalances(
        treasuryBalance: '50000.00',
        companyCustodyBalance: '12500.00',
        totalBalance: '62500.00',
      );

  int listLoads = 0;
  int optionLoads = 0;

  @override
  Future<List<TreasuryAccount>> list() async {
    listLoads++;
    return _treasuries;
  }

  static const _treasuries = [
    TreasuryAccount(
      id: 'treasury-1',
      code: 'TR-001',
      name: 'سكاى هاوس',
      currencyId: egpId,
      currencyCode: 'EGP',
      defaultTreasury: true,
      active: true,
      balance: '50000.00',
      version: 1,
    ),
    TreasuryAccount(
      id: 'treasury-2',
      code: 'TR-002',
      name: 'خزنة الموقع',
      currencyId: egpId,
      currencyCode: 'EGP',
      defaultTreasury: false,
      active: true,
      balance: '10000.00',
      version: 1,
    ),
  ];

  @override
  Future<TreasuryMovementPage> movements({
    required String treasuryId,
    String status = '',
    int page = 0,
    int size = 20,
  }) async => TreasuryMovementPage(
    items: const [
      TreasuryMovement(
        id: 'movement-1',
        treasuryId: 'treasury-1',
        treasuryName: 'سكاى هاوس',
        type: 'DEPOSIT',
        status: 'PENDING',
        method: 'CASH',
        amount: '5000.00',
        entryDate: '2026-10-26',
        description: 'إيداع نقدي بالخزنة',
        recipientName: 'أحمد محمد',
        creatorName: 'Nou7',
        version: 1,
      ),
    ],
    total: 1,
    page: page,
    size: size,
  );

  final askedMovements = <String>[];

  @override
  Future<TreasuryMovement> movement(String id) async {
    askedMovements.add(id);
    return const TreasuryMovement(
      id: 'movement-9',
      treasuryId: 'treasury-1',
      treasuryName: 'سكاى هاوس',
      type: 'DEPOSIT',
      status: 'PENDING',
      method: 'CASH',
      amount: '7500.00',
      entryDate: '2026-10-27',
      description: 'إيداع من الإشعار',
      creatorName: 'Nou7',
      version: 1,
    );
  }

  @override
  Future<DirectExpenseOptions> expenseOptions() async {
    optionLoads++;
    return _expenseOptions;
  }

  static const _expenseOptions = DirectExpenseOptions(
    centers: [
      ExpenseReference(id: 'center-1', name: 'مشروع العاصمة', code: 'CC-1'),
    ],
    categories: [
      ExpenseReference(id: 'category-1', name: 'توريدات كهرباء', code: 'EXP-1'),
    ],
    contractors: [
      ExpenseReference(id: 'contractor-1', name: 'بيومي', code: 'CON-1'),
    ],
    today: '2026-10-26',
  );

  @override
  Future<TreasuryLedgerPage> ledger({
    required String treasuryId,
    String direction = '',
    int page = 0,
    int size = 20,
  }) async => TreasuryLedgerPage(
    items: const [
      TreasuryLedgerEntry(
        operationId: 'operation-1',
        referenceNo: 'TRX-001',
        type: 'DEPOSIT',
        status: 'EXECUTED',
        direction: 'IN',
        amount: '5000.00',
        currencyCode: 'EGP',
        balanceAfter: '50000.00',
        entryDate: '2026-10-26',
        description: 'إيداع نقدي',
      ),
    ],
    total: 1,
    page: page,
    size: size,
  );

  @override
  Future<TreasuryLedgerSummary> ledgerSummary({
    required String treasuryId,
  }) async => const TreasuryLedgerSummary(
    currencyCode: 'EGP',
    openingBalance: '45000.00',
    inflows: '5000.00',
    outflows: '0',
    closingBalance: '50000.00',
  );

  @override
  Future<IntercompanyOptions> intercompanyOptions() async =>
      const IntercompanyOptions(
        activeCompanyId: 'company-1',
        today: '2026-10-31',
        companies: [
          IntercompanyCompanyOption(
            id: 'company-1',
            code: 'SKY',
            name: 'سكاي هاوس',
            canApprove: true,
            canRequest: true,
            treasuries: [
              IntercompanyTreasuryOption(
                id: 'treasury-1',
                code: 'TR-001',
                name: 'الخزنة الرئيسية',
                currencyId: egpId,
                currencyCode: 'EGP',
              ),
            ],
          ),
          IntercompanyCompanyOption(
            id: 'company-2',
            code: 'FIN',
            name: 'الإدارة المالية',
            canApprove: true,
            canRequest: true,
            treasuries: [
              IntercompanyTreasuryOption(
                id: 'treasury-3',
                code: 'TR-003',
                name: 'خزنة المالية',
                currencyId: egpId,
                currencyCode: 'EGP',
              ),
            ],
          ),
        ],
      );

  @override
  Future<IntercompanyLoanPage> loans({int page = 0, int size = 20}) async =>
      IntercompanyLoanPage(
        items: const [
          IntercompanyLoan(
            id: 'loan-1',
            lenderCompanyId: 'company-1',
            lenderCompanyName: 'سكاي هاوس',
            borrowerCompanyId: 'company-2',
            borrowerCompanyName: 'الإدارة المالية',
            currencyId: egpId,
            currencyCode: 'EGP',
            principalAmount: '71024.00',
            principalOutstanding: '51024.00',
            status: 'PARTIALLY_REPAID',
            purpose: 'تمويل تشغيل',
            disbursedOn: '2026-09-13',
          ),
        ],
        total: 1,
        page: page,
        size: size,
      );

  @override
  Future<IntercompanyTransferPage> contributions({
    int page = 0,
    int size = 20,
  }) async => IntercompanyTransferPage(
    items: const [
      IntercompanyTransfer(
        id: 'transfer-1',
        from: IntercompanySide(
          companyId: 'company-1',
          companyName: 'سكاي هاوس',
          treasuryId: 'treasury-1',
          treasuryName: 'الخزنة الرئيسية',
          amount: '3000.00',
          currencyCode: 'EGP',
        ),
        to: IntercompanySide(
          companyId: 'company-2',
          companyName: 'الإدارة المالية',
          treasuryId: 'treasury-3',
          treasuryName: 'خزنة المالية',
          amount: '3000.00',
          currencyCode: 'EGP',
        ),
        purpose: 'CONTRIBUTION',
        status: 'EXECUTED',
        entryDate: '2026-10-16',
        description: 'مستحقات الإدارة المالية',
      ),
    ],
    total: 1,
    page: page,
    size: size,
  );
}

/// Every movement waits on the user's step; approving records the call.
class _FakeWorkflowRepository extends WorkflowRepository {
  _FakeWorkflowRepository()
    : super(ApiClient(dio: Dio(), cookieJar: CookieJar()));

  final actions = <(String, String)>[];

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
    actions.add((docType, action));
    return const WorkflowState(
      status: 'COMPLETED',
      actions: [],
      steps: [],
      history: [],
    );
  }
}

class _DelayedReviewTreasuryRepository extends _FakeTreasuryRepository {
  final _review = Completer<void>();
  bool reviewStarted = false;
  bool reviewed = false;

  @override
  Future<void> review(
    TreasuryMovement movement,
    String decision, {
    String? reason,
  }) {
    reviewStarted = true;
    return _review.future;
  }

  void completeReview() {
    reviewed = true;
    _review.complete();
  }

  @override
  Future<TreasuryMovementPage> movements({
    required String treasuryId,
    String status = '',
    int page = 0,
    int size = 20,
  }) async {
    final pageData = await super.movements(
      treasuryId: treasuryId,
      status: status,
      page: page,
      size: size,
    );
    if (!reviewed) return pageData;
    return TreasuryMovementPage(
      items: [
        for (final item in pageData.items) item.copyWith(status: 'EXECUTED'),
      ],
      total: pageData.total,
      page: pageData.page,
      size: pageData.size,
    );
  }
}

class _SlowOptionsTreasuryRepository extends _FakeTreasuryRepository {
  final _options = Completer<void>();

  void releaseOptions() => _options.complete();

  @override
  Future<DirectExpenseOptions> expenseOptions() async {
    final options = super.expenseOptions();
    await _options.future;
    return options;
  }
}

class _FakeCustodyRepository extends CustodyRepository {
  _FakeCustodyRepository()
    : super(ApiClient(dio: Dio(), cookieJar: CookieJar()));

  @override
  Future<ExpenseOptions> expenseOptions({String? ownerId}) async =>
      const ExpenseOptions(
        centers: [],
        categories: [],
        contractors: [],
        people: [
          CustodyPerson(
            id: 'user-1',
            name: 'أحمد محمد',
            code: 'EMP-1',
            active: true,
            custodyId: 'custody-1',
          ),
        ],
        subCategories: [],
        costDetailsEnabled: true,
        today: '2026-10-26',
        custodyId: null,
      );
}
