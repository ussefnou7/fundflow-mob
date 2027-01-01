import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/features/extracts/presentation/extract_form_page.dart';
import 'package:fundflow_mob/features/extracts/presentation/extract_line_sheet.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/network/api_page.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/features/extracts/data/extract_repository.dart';
import 'package:fundflow_mob/features/extracts/domain/extract_models.dart';
import 'package:fundflow_mob/features/extracts/presentation/contractor_extract_screen.dart';
import 'package:fundflow_mob/features/settings/domain/settings_models.dart';

import 'support/currency_fixtures.dart';

/// What a manager with every extract permission holds.
const _manager = {
  'CONTRACTOR_EXTRACT_VIEW',
  'CONTRACTOR_EXTRACT_CREATE',
  'CONTRACTOR_EXTRACT_MEASURE',
  'CONTRACTOR_EXTRACT_APPROVE',
  'CONTRACTOR_EXTRACT_PRICES',
  'CONTRACTOR_EXTRACT_CLIENT_PRICE',
};

/// The site engineer: no prices, measures and adds lines.
const _engineer = {'CONTRACTOR_EXTRACT_VIEW', 'CONTRACTOR_EXTRACT_MEASURE'};

void main() {
  setUpAll(_loadFonts);

  // Taps the extract's row in the list.
  Future<void> openExtract(WidgetTester tester) async {
    await tester.tap(find.text('المقاول أحمد').first);
    await tester.pumpAndSettle();
  }

  // Opens the ⋮ menu of the extract's page.
  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('إجراءات المستخلص'));
    await tester.pumpAndSettle();
  }

  // Lets a toast finish, so no timer outlives the test.
  Future<void> letToastPass(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  }

  // Shows the list on a phone, then the extract when [open].
  Future<_FakeExtractRepository> pumpScreen(
    WidgetTester tester, {
    required Set<String> permissions,
    _FakeExtractRepository? repository,
    bool open = true,
  }) async {
    final extracts =
        repository ??
        _FakeExtractRepository(
          permissions.contains('CONTRACTOR_EXTRACT_APPROVE') ||
              permissions.contains('CONTRACTOR_EXTRACT_PRICES'),
        );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      withCompanyCurrency(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          // Around the navigator, so pushed pages read right to left.
          builder: (context, page) =>
              Directionality(textDirection: TextDirection.rtl, child: page!),
          home: Scaffold(
            body: SafeArea(
              child: ContractorExtractScreen(
                repository: extracts,
                permissions: permissions,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (open) await openExtract(tester);
    return extracts;
  }

  // The list: compact rows, one status each, and the everyday views.
  testWidgets('list shows what is due and switches views on the server', (
    tester,
  ) async {
    final repository = await pumpScreen(
      tester,
      permissions: _manager,
      open: false,
    );
    expect(find.text('المستخلصات'), findsOneWidget);
    expect(find.text('مستخلص جديد'), findsOneWidget);
    expect(find.text('حصر للاعتماد'), findsOneWidget);
    expect(find.text('المتبقي 320.00'), findsOneWidget);
    expect(find.text('ينتظر الاعتماد (1)'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/extracts_list_390x844.png'),
    );

    await tester.tap(find.text('عليه متبقٍّ'));
    await tester.pumpAndSettle();
    expect(repository.lastPaymentState, 'OUTSTANDING');
    expect(repository.lastWaiting, isFalse);
    await tester.tap(find.text('ينتظر الاعتماد (1)'));
    await tester.pumpAndSettle();
    expect(repository.lastPaymentState, isNull);
    expect(repository.lastWaiting, isTrue);
  });

  // The page: amounts, what waits, the items, and the rest behind ⋮.
  testWidgets('manager sees the due amount and what waits for a decision', (
    tester,
  ) async {
    await pumpScreen(tester, permissions: _manager);
    expect(find.text('المستحق حتى الآن'), findsOneWidget);
    expect(find.text('حصر بانتظار قرارك'), findsOneWidget);
    expect(find.text('بند واحد، يزيد المستحق 240.00'), findsOneWidget);
    expect(find.text('بند مضاف بانتظار قرارك'), findsOneWidget);
    expect(find.text('المطلوب \u200E80%'), findsOneWidget);
    expect(find.text('-50.00'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/extracts_manager_390x844.png'),
    );
    await openMenu(tester);
    expect(find.text('تعديل المستخلص'), findsOneWidget);
    expect(find.text('تسجيل حصر'), findsOneWidget);
    expect(find.text('إضافة بند'), findsOneWidget);
  });

  // The review: 150 × 10 × 80% against 120 × 10 × 60%, as the server says.
  testWidgets('manager reviews a measurement and approves it', (tester) async {
    final repository = await pumpScreen(
      tester,
      permissions: _manager,
      repository: _FakeExtractRepository(
        true,
        pendingQuantity: '150.000',
        pendingChange: '480.00',
        netAfter: '1150.00',
      ),
    );
    expect(find.text('الكمية المطلوبة 150 متر مربع'), findsOneWidget);
    await tester.tap(find.text('حصر بانتظار قرارك'));
    await tester.pumpAndSettle();
    expect(find.text('المستحق بعد الاعتماد'), findsOneWidget);
    expect(find.text('البنود المتغيرة (1)'), findsOneWidget);
    expect(find.text('+480.00'), findsOneWidget);
    expect(find.text('أعمال الدهانات'), findsNothing);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/extracts_review_390x844.png'),
    );

    await tester.tap(find.text('اعتماد الحصر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.reviewedMeasurements.single.$1, ['measurement-1']);
    expect(repository.reviewedMeasurements.single.$2, 'APPROVED');
    await letToastPass(tester);
    expect(find.text('المستحق حتى الآن'), findsOneWidget);
  });

  // An added line is decided on its own, with its price in the same sheet.
  testWidgets('manager decides an added line with its price', (tester) async {
    final repository = await pumpScreen(tester, permissions: _manager);
    await tester.tap(find.text('بند مضاف بانتظار قرارك'));
    await tester.pumpAndSettle();
    expect(find.text('مراجعة البند المضاف'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'سعر المقاول *'),
      '15',
    );
    await tester.tap(find.text('اعتماد البند'));
    await tester.pumpAndSettle();
    expect(repository.reviewedItems, [('item-2', 'APPROVED', '15')]);
    await letToastPass(tester);
  });

  // No figure in money reaches the engineer's page, and measuring is its
  // one fixed button.
  testWidgets('engineer sees completion without money', (tester) async {
    await pumpScreen(tester, permissions: _engineer, open: false);
    expect(find.text('مستخلص جديد'), findsNothing);
    expect(find.text('عليه متبقٍّ'), findsNothing);
    expect(find.textContaining('المتبقي'), findsNothing);
    await openExtract(tester);
    expect(find.text('المستحق حتى الآن'), findsNothing);
    expect(find.text('حصر بانتظار الاعتماد'), findsOneWidget);
    expect(find.text('بند مضاف بانتظار قرارك'), findsNothing);
    expect(find.textContaining('×'), findsNothing);
    expect(find.text('تسجيل حصر'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/extracts_engineer_390x844.png'),
    );
    await tester.tap(find.text('حصر بانتظار الاعتماد'));
    await tester.pumpAndSettle();
    expect(find.text('اعتماد الحصر'), findsNothing);
    expect(find.text('المستحق بعد الاعتماد'), findsNothing);
  });

  // The engineer types the price of a line they add.
  testWidgets('engineer add item form accepts quantity and rate', (
    tester,
  ) async {
    await pumpScreen(tester, permissions: _engineer);
    await openMenu(tester);
    await tester.tap(find.text('إضافة بند'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, 'الكمية *'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'سعر الوحدة *'), findsOneWidget);
    expect(find.text('سيبقى البند بانتظار اعتماد المدير'), findsOneWidget);
  });

  // The engineer corrects a quantity; only what changed on each line is sent.
  testWidgets('engineer sends a changed quantity with the measurement', (
    tester,
  ) async {
    final repository = await pumpScreen(tester, permissions: _engineer);
    await tester.tap(find.text('تسجيل حصر'));
    await tester.pumpAndSettle();
    // The line with a waiting measurement and the added one are not here.
    expect(find.text('بنود الأعمال (2)'), findsOneWidget);
    expect(find.text('أعمال المحارة الداخلية'), findsNothing);

    final quantity = find.byKey(const ValueKey('measure-quantity-item-3'));
    // More decimals than the server keeps are refused, not rounded.
    await tester.enterText(quantity, '60.1234');
    await tester.pumpAndSettle();
    expect(find.text('ثلاث منازل عشرية على الأكثر'), findsOneWidget);
    await tester.tap(find.text('إرسال الحصر (بند واحد)'));
    await tester.pumpAndSettle();
    expect(repository.sentLines, isEmpty);

    await tester.enterText(quantity, '60.5');
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/extracts_measuring_390x844.png'),
    );
    await tester.tap(find.text('إرسال الحصر (بند واحد)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.sentLines.map((line) => line.toJson()), [
      {'itemId': 'item-3', 'percentage': null, 'quantity': '60.5'},
    ]);
    await letToastPass(tester);
  });

  // The steps stop at 0 and 100; one percentage fills every line; leaving
  // with entries asks first.
  testWidgets('steps, the shared percentage and the unsaved warning', (
    tester,
  ) async {
    final repository = await pumpScreen(tester, permissions: _engineer);
    await tester.tap(find.text('تسجيل حصر'));
    await tester.pumpAndSettle();
    // The figure in one line's percentage field.
    String percentageOf(String id) => tester
        .widget<TextField>(find.byKey(ValueKey('measure-percentage-$id')))
        .controller!
        .text;
    await tester.tap(find.byTooltip('زيادة النسبة').first);
    await tester.pumpAndSettle();
    expect(percentageOf('item-3'), '30');
    await tester.tap(find.byTooltip('زيادة النسبة').last);
    await tester.pumpAndSettle();
    expect(percentageOf('item-4'), '100');

    await tester.tap(find.text('نسبة واحدة للكل'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'نسبة الإنجاز % *'),
      '40',
    );
    await tester.tap(find.text('تطبيق النسبة'));
    await tester.pumpAndSettle();
    expect(percentageOf('item-3'), '40');
    expect(percentageOf('item-4'), '40');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('الخروج دون حفظ'), findsOneWidget);
    await tester.tap(find.text('متابعة الإدخال'));
    await tester.pumpAndSettle();
    expect(find.text('تسجيل الحصر'), findsOneWidget);
    await tester.tap(find.text('إرسال الحصر (بندان)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.sentLines.map((line) => line.toJson()), [
      {'itemId': 'item-3', 'percentage': '0.40', 'quantity': null},
      {'itemId': 'item-4', 'percentage': '0.40', 'quantity': null},
    ]);
    await letToastPass(tester);
  });

  // A new extract: one line typed in its editor, then 120 × 85.5 at the
  // bottom and on the wire.
  testWidgets('creates an extract from compact lines', (tester) async {
    final repository = await pumpScreen(
      tester,
      open: false,
      permissions: const {
        'CONTRACTOR_EXTRACT_VIEW',
        'CONTRACTOR_EXTRACT_CREATE',
        'CONTRACTOR_EXTRACT_PRICES',
      },
    );
    ExtractFormPage.today = () => DateTime(2026, 12, 25);
    addTearDown(() => ExtractFormPage.today = DateTime.now);
    await tester.tap(find.text('مستخلص جديد'));
    await tester.pumpAndSettle();
    // Picks an option of a select by its label.
    Future<void> choose(String label, String option) async {
      // The label floats on the field, whose own area takes the tap.
      await tester.tap(find.text(label).last, warnIfMissed: false);
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    await choose('المقاول *', 'المقاول أحمد');
    await choose('مركز التكلفة *', 'مشروع العاصمة');
    await tester.tap(find.text('حفظ المستخلص'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('أضف بندًا واحدًا على الأقل'), findsOneWidget);
    await letToastPass(tester);

    await tester.tap(find.text('إضافة بند'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'بيان الأعمال *'),
      'محارة',
    );
    await choose('الوحدة *', 'متر مربع');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'الكمية *'),
      '120',
    );
    // Without the client-price permission there is one price only.
    expect(find.text('سعر العميل'), findsNothing);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'سعر الوحدة *'),
      '85.5',
    );
    await tester.tap(find.text('إضافة البند'));
    await tester.pumpAndSettle();
    expect(find.text('10,260.00'), findsNWidgets(2));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/extracts_form_390x844.png'),
    );
    await tester.tap(find.text('حفظ المستخلص'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.savedItems.single.toJson(), {
      'lineTypeId': 'line-type-work',
      'description': 'محارة',
      'unitId': 'unit-1',
      'quantity': '120',
      'rate': '85.5',
    });
    await letToastPass(tester);
  });

  // Editing one line leaves the others, and every completion, as they were.
  testWidgets('editing keeps completions and removes a line on request', (
    tester,
  ) async {
    final repository = await pumpScreen(tester, permissions: _manager);
    await openMenu(tester);
    await tester.tap(find.text('تعديل المستخلص'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أعمال المحارة الداخلية'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'الكمية *'),
      '130',
    );
    await tester.tap(find.text('حفظ البند'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('أعمال الدهانات'));
    await tester.tap(find.text('أعمال الدهانات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف البند'));
    await tester.pumpAndSettle();
    // The line has approved work, so the removal is confirmed first.
    await tester.tap(find.text('حذف البند').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ التعديلات'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.savedItems.map((item) => item.description), [
      'أعمال المحارة الداخلية',
      'أعمال معالجة إضافية',
      'أعمال النجارة',
      'غرامة تأخير',
    ]);
    expect(repository.savedItems.first.quantity, '130');
    expect(repository.savedItems.first.percentage, '0.60');
    await letToastPass(tester);
  });

  // Removing or cancelling a line with approved work warns first; a cancelled
  // line is sent as cancelled and a restore sends it counted again.
  testWidgets(
    'a line with completion warns before delete or cancel; cancel and restore',
    (tester) async {
      final repository = await pumpScreen(tester, permissions: _manager);
      await openMenu(tester);
      await tester.tap(find.text('تعديل المستخلص'));
      await tester.pumpAndSettle();

      // Delete warns, and «تراجع» keeps the line.
      await tester.tap(find.text('أعمال المحارة الداخلية'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حذف البند'));
      await tester.pumpAndSettle();
      expect(find.text('حذف بند عليه إنجاز'), findsOneWidget);
      await tester.tap(find.text('تراجع'));
      await tester.pumpAndSettle();

      // Cancel warns too, then keeps the line marked «ملغي».
      await tester.ensureVisible(
        find.text('إلغاء البند (يبقى ظاهرًا بقيمة صفر)'),
      );
      await tester.tap(find.text('إلغاء البند (يبقى ظاهرًا بقيمة صفر)'));
      await tester.pumpAndSettle();
      expect(find.text('إلغاء بند عليه إنجاز'), findsOneWidget);
      await tester.tap(find.text('إلغاء البند').last);
      await tester.pumpAndSettle();
      expect(find.text('ملغي'), findsOneWidget);

      await tester.tap(find.text('حفظ التعديلات'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(repository.savedItems.first.description, 'أعمال المحارة الداخلية');
      expect(repository.savedItems.first.toJson()['cancelled'], true);
      // Its figures stay for a restore.
      expect(repository.savedItems.first.percentage, '0.60');
      await letToastPass(tester);
    },
  );

  // A cancelled line opens read-only and «إعادة البند» counts it again.
  test('a restored line is sent counted with its saved figures', () {
    final cancelled = ExtractDraftLine(
      lineTypeId: 'work',
      lineTypeName: 'أعمال',
      behaviour: 'WORK',
      description: 'محارة',
      unitId: 'm2',
      unitName: 'متر مربع',
      quantity: '10',
      rate: '100',
      percentage: '0.5',
      saved: true,
      cancelled: true,
    );
    expect(cancelled.signedAmount.toString(), '0');
    expect(
      cancelled.toInput(withClientRate: false).toJson()['cancelled'],
      true,
    );
    final restored = cancelled.withCancelled(false);
    expect(restored.signedAmount.toString(), '1000');
    expect(
      restored.toInput(withClientRate: false).toJson().containsKey('cancelled'),
      isFalse,
    );
    expect(
      restored.toInput(withClientRate: false).toJson()['percentage'],
      '0.5',
    );
  });

  // Creating carries editing, and nothing else.
  testWidgets('create action uses create permission independently', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      permissions: const {
        'CONTRACTOR_EXTRACT_VIEW',
        'CONTRACTOR_EXTRACT_CREATE',
        'CONTRACTOR_EXTRACT_PRICES',
      },
      open: false,
    );
    expect(find.text('مستخلص جديد'), findsOneWidget);
    await openExtract(tester);
    await openMenu(tester);
    expect(find.text('تعديل المستخلص'), findsOneWidget);
    expect(find.text('إضافة بند'), findsNothing);
    expect(find.text('تسجيل حصر'), findsNothing);
  });

  // The server asks for the measuring permission to add a line.
  testWidgets('approval permission alone cannot create, edit or add', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      permissions: const {
        'CONTRACTOR_EXTRACT_VIEW',
        'CONTRACTOR_EXTRACT_APPROVE',
      },
      open: false,
    );
    expect(find.text('مستخلص جديد'), findsNothing);
    await openExtract(tester);
    await openMenu(tester);
    expect(find.text('تعديل المستخلص'), findsNothing);
    expect(find.text('تسجيل حصر'), findsOneWidget);
    expect(find.text('إضافة بند'), findsNothing);
  });

  // A pending extract shows its full value, since nothing is due yet, and is
  // decided from the fixed footer.
  testWidgets('manager decides a pending extract from its page', (
    tester,
  ) async {
    final repository = await pumpScreen(
      tester,
      repository: _FakeExtractRepository(true, status: 'PENDING'),
      permissions: const {
        'CONTRACTOR_EXTRACT_VIEW',
        'CONTRACTOR_EXTRACT_APPROVE',
      },
    );
    expect(find.text('القيمة عند تمام الإنجاز'), findsOneWidget);
    expect(find.text('المستحق حتى الآن'), findsNothing);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/extracts_decision_390x844.png'),
    );
    await tester.tap(find.text('اعتماد المستخلص'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.decisions, ['APPROVED']);
    expect(find.text('تم اعتماد المستخلص'), findsOneWidget);
    await letToastPass(tester);
    expect(find.text('المستخلصات'), findsOneWidget);
  });

  // The reason used to be left out of the phone altogether.
  testWidgets('a rejected extract says why', (tester) async {
    await pumpScreen(
      tester,
      repository: _FakeExtractRepository(true, status: 'REJECTED'),
      permissions: _manager,
    );
    expect(find.text('سبب الرفض'), findsOneWidget);
    expect(find.text('الكميات غير مطابقة'), findsOneWidget);
  });

  // The page opens over the list, which stays where it was.
  testWidgets('a notification opens the extract page; back returns', (
    tester,
  ) async {
    await pumpScreen(tester, permissions: _manager, open: false);
    expect(find.text('أعمال المحارة الداخلية'), findsNothing);
    focusExtract('extract-1');
    await tester.pumpAndSettle();
    expect(find.text('أعمال المحارة الداخلية'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('المستخلصات'), findsOneWidget);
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
  // Serves one extract; [pendingQuantity] is what its measurement asks for.
  _FakeExtractRepository(
    this.financialsVisible, {
    this.status = 'APPROVED',
    this.pendingQuantity,
    this.pendingChange = '240.00',
    this.netAfter = '910.00',
  }) : super(ApiClient(dio: Dio(), cookieJar: CookieJar()));

  final String? pendingQuantity;
  final String pendingChange, netAfter;
  final sentLines = <MeasurementLineInput>[];

  // Keeps the sent lines for the test to read.
  @override
  Future<void> recordMeasurement({
    required String extractId,
    required List<MeasurementLineInput> lines,
  }) async => sentLines.addAll(lines);

  final bool financialsVisible;
  String status;
  final decisions = <String>[];
  final reviewedMeasurements = <(List<String>, String)>[];
  final reviewedItems = <(String, String, String?)>[];
  List<ExtractLineInput> savedItems = const [];

  /// The filters of the last page asked for by the list itself, not by the
  /// waiting count.
  bool? lastWaiting;
  String? lastPaymentState;

  // Keeps the decision on the waiting measurement.
  @override
  Future<void> reviewMeasurements({
    required String extractId,
    required List<String> ids,
    required String decision,
  }) async => reviewedMeasurements.add((ids, decision));

  // Keeps the decision on an added line and its price.
  @override
  Future<ContractorExtract> reviewItem({
    required String extractId,
    required String itemId,
    required String decision,
    String? rate,
    String? clientRate,
  }) async {
    reviewedItems.add((itemId, decision, rate));
    return _extract();
  }

  // Keeps the lines of a new extract.
  @override
  Future<ContractorExtract> create({
    required String contractorId,
    required String centerId,
    required String extractDate,
    required List<ExtractLineInput> items,
    String? note,
  }) async {
    savedItems = items;
    return _extract();
  }

  // Keeps the lines of an edited extract.
  @override
  Future<ContractorExtract> update({
    required ContractorExtract extract,
    required String extractDate,
    required List<ExtractLineInput> items,
    String? note,
  }) async {
    savedItems = items;
    return _extract();
  }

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
    String? paymentState,
    String search = '',
    int page = 0,
    int size = 20,
  }) async {
    if (size > 1) {
      lastWaiting = waiting;
      lastPaymentState = paymentState;
    }
    return ApiPage(items: [_extract()], total: 1, page: page, size: size);
  }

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
    net: financialsVisible ? '670.00' : null,
    settled: financialsVisible ? '350.00' : null,
    outstanding: financialsVisible ? '320.00' : null,
    valueAtCompletion: financialsVisible ? '1990.00' : null,
    rejectionReason: status == 'REJECTED' ? 'الكميات غير مطابقة' : null,
    pendingItemCount: 1,
    pendingMeasurements: [
      PendingMeasurement(
        lineCount: 1,
        change: financialsVisible ? pendingChange : null,
        netAfter: financialsVisible ? netAfter : null,
      ),
    ],
    items: [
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
        pendingQuantity: pendingQuantity,
        pendingChange: financialsVisible ? pendingChange : null,
        pendingMeasurementId: 'measurement-1',
      ),
      const ExtractItem(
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
      const ExtractItem(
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
      const ExtractItem(
        id: 'item-4',
        lineTypeId: 'line-type-work',
        lineTypeName: 'أعمال',
        behaviour: 'WORK',
        lineNo: 4,
        description: 'أعمال النجارة',
        unitId: 'unit-1',
        unitName: 'متر مربع',
        quantity: '10',
        rate: '20',
        percentage: '0.98',
        amount: '196',
      ),
      const ExtractItem(
        id: 'item-5',
        lineTypeId: 'line-type-penalty',
        lineTypeName: 'غرامة',
        behaviour: 'DEDUCTION',
        lineNo: 5,
        description: 'غرامة تأخير',
        unitId: 'unit-1',
        unitName: 'متر مربع',
        quantity: '1',
        rate: '50',
        amount: '50',
      ),
    ],
  );
}
