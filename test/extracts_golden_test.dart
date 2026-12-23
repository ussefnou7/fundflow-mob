import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/network/api_page.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/features/extracts/data/extract_repository.dart';
import 'package:fundflow_mob/features/extracts/domain/extract_models.dart';
import 'package:fundflow_mob/features/extracts/presentation/contractor_extract_screen.dart';
import 'package:fundflow_mob/features/settings/domain/settings_models.dart';

void main() {
  setUpAll(_loadFonts);

  /// A tap on the list card opens the extract's page.

  Future<void> openExtract(WidgetTester tester) async {
    await tester.tap(find.text('المقاول أحمد').first);
    await tester.pumpAndSettle();
  }

  Future<void> pumpScreen(
    WidgetTester tester, {
    required Set<String> permissions,
    required bool financialsVisible,
    _FakeExtractRepository? repository,
    bool open = true,
  }) async {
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
            body: SafeArea(
              child: ContractorExtractScreen(
                repository:
                    repository ?? _FakeExtractRepository(financialsVisible),
                permissions: permissions,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (open) await openExtract(tester);
  }

  testWidgets('manager sees pending measurement and added line', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      financialsVisible: true,
      permissions: const {
        'CONTRACTOR_EXTRACT_VIEW',
        'CONTRACTOR_EXTRACT_CREATE',
        'CONTRACTOR_EXTRACT_APPROVE',
        'CONTRACTOR_EXTRACT_PRICES',
        'CONTRACTOR_EXTRACT_CLIENT_PRICE',
      },
      open: false,
    );

    // The list: a compact card per extract.
    expect(find.text('مستخلصات المقاولين'), findsOneWidget);
    expect(find.text('مستخلص جديد'), findsOneWidget);
    expect(find.text('بانتظار الاعتماد (2)'), findsOneWidget);
    expect(find.text('أعمال المحارة الداخلية'), findsNothing);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/extracts_list_390x844.png'),
    );

    // Its page: the summary hero, then the work.
    await openExtract(tester);
    expect(find.text('مستخلصات المقاولين'), findsNothing);
    expect(find.byTooltip('العودة للمستخلصات'), findsOneWidget);
    expect(find.text('المستحق'), findsOneWidget);
    expect(find.text('80% معلّق'), findsOneWidget);
    expect(find.text('بند مضاف'), findsOneWidget);
    expect(find.text('الكمية × سعر الوحدة'), findsOneWidget);
    expect(find.text('تعديل المستخلص'), findsOneWidget);
    // Items are stacked rows: nothing scrolls sideways on a phone.
    expect(find.byKey(const ValueKey('extract-items-list')), findsOneWidget);
    expect(
      find
          .byType(Scrollable)
          .evaluate()
          .where(
            (e) =>
                (e.widget as Scrollable).axisDirection == AxisDirection.left ||
                (e.widget as Scrollable).axisDirection == AxisDirection.right,
          ),
      isEmpty,
    );
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/extracts_manager_390x844.png'),
    );

    await tester.ensureVisible(find.text('تعديل المستخلص'));
    await tester.tap(find.text('تعديل المستخلص'));
    await tester.pumpAndSettle();
    expect(find.text('حفظ التعديلات'), findsOneWidget);
    final quantity = tester.widget<TextFormField>(
      find.widgetWithText(TextFormField, 'الكمية *').first,
    );
    final rate = tester.widget<TextFormField>(
      find.widgetWithText(TextFormField, 'سعر المقاول *').first,
    );
    expect(quantity.controller?.text, '120');
    expect(rate.controller?.text, '10');
  });

  testWidgets('engineer sees completion without money', (tester) async {
    await pumpScreen(
      tester,
      financialsVisible: false,
      permissions: const {
        'CONTRACTOR_EXTRACT_VIEW',
        'CONTRACTOR_EXTRACT_MEASURE',
      },
      open: false,
    );

    expect(find.text('مستخلصات المقاولين'), findsOneWidget);
    expect(find.text('مستخلص جديد'), findsNothing);
    await openExtract(tester);
    // Without money the hero names the extract, not an amount.
    expect(find.text('المستحق'), findsNothing);
    expect(find.text('الإنجاز'), findsOneWidget);
    expect(find.textContaining('سعر الوحدة'), findsNothing);
    expect(find.text('الإجمالي'), findsNothing);
    expect(find.text('متابعة التنفيذ والحصر'), findsOneWidget);
    expect(find.text('رفع حصر جديد'), findsOneWidget);
    expect(find.text('إضافة بند'), findsOneWidget);
    expect(find.byKey(const ValueKey('extract-items-list')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/extracts_engineer_390x844.png'),
    );

    await tester.tap(find.text('رفع حصر جديد'));
    await tester.pumpAndSettle();
    expect(find.text('نفس النسبة لكل البنود'), findsOneWidget);
    expect(find.text('حفظ الحصر (0 بنود)'), findsOneWidget);
  });

  testWidgets('engineer add item form accepts quantity and rate', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      financialsVisible: false,
      permissions: const {
        'CONTRACTOR_EXTRACT_VIEW',
        'CONTRACTOR_EXTRACT_MEASURE',
      },
    );

    await tester.ensureVisible(find.text('إضافة بند'));
    await tester.tap(find.text('إضافة بند'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, 'الكمية *'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'سعر الوحدة *'), findsOneWidget);
    expect(find.text('سيبقى البند بانتظار اعتماد المدير'), findsOneWidget);
  });

  testWidgets('create action uses create permission independently', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      financialsVisible: true,
      permissions: const {
        'CONTRACTOR_EXTRACT_VIEW',
        'CONTRACTOR_EXTRACT_CREATE',
        'CONTRACTOR_EXTRACT_PRICES',
      },
      open: false,
    );

    expect(find.text('مستخلص جديد'), findsOneWidget);
    await openExtract(tester);
    expect(find.text('تعديل المستخلص'), findsOneWidget);
    expect(find.text('إضافة بند'), findsNothing);
  });

  testWidgets('approval permission alone cannot create or edit an extract', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      financialsVisible: true,
      permissions: const {
        'CONTRACTOR_EXTRACT_VIEW',
        'CONTRACTOR_EXTRACT_APPROVE',
        'CONTRACTOR_EXTRACT_PRICES',
      },
      open: false,
    );

    expect(find.text('مستخلص جديد'), findsNothing);
    await openExtract(tester);
    expect(find.text('تعديل المستخلص'), findsNothing);
    expect(find.text('تسجيل حصر'), findsOneWidget);
  });

  testWidgets('manager decides a pending extract from the decision panel', (
    tester,
  ) async {
    final repository = _FakeExtractRepository(true, status: 'PENDING');
    await pumpScreen(
      tester,
      financialsVisible: true,
      repository: repository,
      permissions: const {
        'CONTRACTOR_EXTRACT_VIEW',
        'CONTRACTOR_EXTRACT_APPROVE',
        'CONTRACTOR_EXTRACT_PRICES',
      },
    );
    expect(find.text('المستخلص بانتظار اعتمادك'), findsOneWidget);
    // Row decisions sit next to the item, visible without scrolling sideways.
    expect(find.byTooltip('اعتماد').hitTestable(), findsWidgets);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/extracts_decision_390x844.png'),
    );

    await tester.tap(find.text('اعتماد المستخلص'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.decisions, ['APPROVED']);
    expect(find.text('تم اعتماد المستخلص'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('a notification opens the extract page; back returns', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      financialsVisible: true,
      permissions: const {
        'CONTRACTOR_EXTRACT_VIEW',
        'CONTRACTOR_EXTRACT_APPROVE',
      },
      open: false,
    );
    expect(find.text('أعمال المحارة الداخلية'), findsNothing);
    focusExtract('extract-1');
    await tester.pumpAndSettle();
    expect(find.text('أعمال المحارة الداخلية'), findsOneWidget);
    expect(find.byTooltip('العودة للمستخلصات'), findsOneWidget);
    await tester.tap(find.byTooltip('العودة للمستخلصات'));
    await tester.pumpAndSettle();
    expect(find.text('مستخلصات المقاولين'), findsOneWidget);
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

class _FakeExtractRepository extends ExtractRepository {
  _FakeExtractRepository(this.financialsVisible, {this.status = 'APPROVED'})
    : super(ApiClient(dio: Dio(), cookieJar: CookieJar()));

  final bool financialsVisible;
  String status;
  final decisions = <String>[];

  @override
  Future<ContractorExtract> review({
    required ContractorExtract extract,
    required String decision,
    String? reason,
  }) async {
    decisions.add(decision);
    status = decision;
    return _extract();
  }

  @override
  Future<ContractorExtract> get(String id) async => _extract();

  static const contractor = ReferenceRecord(
    id: 'contractor-1',
    code: 'CON-001',
    name: 'المقاول أحمد',
    active: true,
    version: 1,
    createdAt: '',
    updatedAt: '',
  );
  static const center = ReferenceRecord(
    id: 'center-1',
    code: 'CC-001',
    name: 'مشروع العاصمة',
    active: true,
    version: 1,
    createdAt: '',
    updatedAt: '',
  );
  static const unit = ReferenceRecord(
    id: 'unit-1',
    code: 'M2',
    name: 'متر مربع',
    active: true,
    version: 1,
    createdAt: '',
    updatedAt: '',
  );

  @override
  Future<ExtractOptions> options() async => const ExtractOptions(
    contractors: [contractor],
    centers: [center],
    units: [unit],
    lineTypes: [
      ExtractLineType(
        id: 'line-type-work',
        code: 'WORK',
        name: 'أعمال',
        behaviour: 'WORK',
        systemKey: 'WORK',
      ),
      ExtractLineType(
        id: 'line-type-penalty',
        code: 'PENALTY',
        name: 'غرامة',
        behaviour: 'DEDUCTION',
        systemKey: 'PENALTY',
      ),
    ],
  );

  // Serves the one extract as the only row of the first page.
  @override
  Future<ApiPage<ContractorExtract>> page({
    String? contractorId,
    String? centerId,
    bool waiting = false,
    String? status,
    String search = '',
    int page = 0,
    int size = 20,
  }) async => ApiPage(items: [_extract()], total: 1, page: page, size: size);

  // The extract every screen in this test shows, in its current status.
  ContractorExtract _extract() => ContractorExtract(
    id: 'extract-1',
    contractorId: 'contractor-1',
    contractorName: 'المقاول أحمد',
    centerId: 'center-1',
    centerName: 'مشروع العاصمة',
    extractNo: 7,
    extractDate: '2026-10-26',
    status: status,
    version: 2,
    financialsVisible: financialsVisible,
    net: financialsVisible ? '720.00' : null,
    outstanding: financialsVisible ? '320.00' : null,
    items: const [
      ExtractItem(
        id: 'item-1',
        lineTypeId: 'line-type-work',
        lineTypeName: 'أعمال',
        behaviour: 'WORK',
        lineNo: 1,
        description: 'أعمال المحارة الداخلية',
        unitId: 'unit-1',
        unitName: 'متر مربع',
        quantity: '120',
        rate: '10',
        percentage: '0.60',
        amount: '720',
        pendingPercentage: '0.80',
        pendingMeasurementId: 'measurement-1',
      ),
      ExtractItem(
        id: 'item-2',
        lineTypeId: 'line-type-work',
        lineTypeName: 'أعمال',
        behaviour: 'WORK',
        lineNo: 2,
        description: 'أعمال معالجة إضافية',
        unitId: 'unit-1',
        unitName: 'متر مربع',
        quantity: '20',
        rate: '12',
        percentage: '0',
        amount: '0',
        status: 'PENDING',
      ),
      ExtractItem(
        id: 'item-3',
        lineTypeId: 'line-type-work',
        lineTypeName: 'أعمال',
        behaviour: 'WORK',
        lineNo: 3,
        description: 'أعمال الدهانات',
        unitId: 'unit-1',
        unitName: 'متر مربع',
        quantity: '50',
        rate: '8',
        percentage: '0.25',
        amount: '100',
      ),
    ],
  );
}
