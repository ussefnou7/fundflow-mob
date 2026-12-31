import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/network/api_error.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/features/custody/data/custody_repository.dart';
import 'package:fundflow_mob/features/custody/domain/custody_models.dart';
import 'package:fundflow_mob/features/custody/presentation/expense_form_sheet.dart';
import 'package:fundflow_mob/features/scm/domain/scm_models.dart';

// The categories a custody expense offers follow the chosen cost centre.
void main() {
  // Opens a select by its label and picks the option with this name.
  Future<void> choose(WidgetTester tester, String label, String option) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  // The ledger identifies a statement even when the employee attached no image.
  test('statement label is independent of images', () {
    final item = LedgerItem.fromExpense({
      'id': '1',
      'evidenceType': 'STATEMENT',
    });
    expect(item.contractor, 'بيان');
    expect(item.invoices, isEmpty);
  });

  // Opens the real expense form as an employee without the invoice exemption.
  Future<_CentreRepository> openForm(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1400);
    addTearDown(tester.view.reset);
    final repository = _CentreRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (_, page) =>
            Directionality(textDirection: TextDirection.rtl, child: page!),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showExpenseForm(
                context: context,
                repository: repository,
                currentUserId: 'engineer',
                permissions: const {},
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return repository;
  }

  // A statement can reach the server without a photo or a stale contractor.
  testWidgets('submits statement text without evidence files', (tester) async {
    final repository = await openForm(tester);
    await choose(tester, 'مركز التكلفة *', 'فيلا');
    await choose(tester, 'بند الصرف *', 'محارة / مصنعية');
    await tester.enterText(find.byType(EditableText).first, '10');
    await tester.enterText(find.byType(EditableText).at(1), 'نقل');
    await tester.tap(find.text('مقاول'));
    await tester.pumpAndSettle();
    await choose(tester, 'المقاول *', 'أحمد');
    await tester.tap(find.text('بيان'));
    await tester.pumpAndSettle();
    expect(find.text('صور البيان (اختياري)'), findsOneWidget);
    await tester.tap(find.text('إضافة البند'));
    await tester.pumpAndSettle();
    expect(repository.sent, ['labour']);
    expect(repository.evidence, 'STATEMENT');
    expect(repository.images, isEmpty);
    expect(repository.contractor, isNull);
  });

  // Changing the centre drops the category and rechecks availability.
  testWidgets('the form offers only what the chosen centre allows', (
    tester,
  ) async {
    final repository = await openForm(tester);
    expect(find.text('اختر مركز التكلفة أولًا'), findsOneWidget);

    await choose(tester, 'مركز التكلفة *', 'فيلا');
    await choose(tester, 'بند الصرف *', 'محارة / مصنعية');
    expect(find.text('2 · محارة / مصنعية'), findsOneWidget);

    // Another centre drops the choice and has nothing to offer.
    await choose(tester, 'مركز التكلفة *', 'شقة');
    expect(find.text('2 · محارة / مصنعية'), findsNothing);
    expect(find.text('لا توجد بنود متاحة لهذا المركز'), findsOneWidget);
    expect(repository.asked, ['villa', 'flat']);

    // The server refuses a category closed meanwhile: a fresh list, no resend.
    await choose(tester, 'مركز التكلفة *', 'فيلا');
    await choose(tester, 'بند الصرف *', 'محارة / مصنعية');
    await tester.enterText(find.byType(EditableText).first, '10');
    await tester.enterText(find.byType(EditableText).at(1), 'مصنعية');
    await tester.tap(find.text('مقاول'));
    await tester.pumpAndSettle();
    await choose(tester, 'المقاول *', 'أحمد');
    await tester.tap(find.text('إضافة البند'));
    await tester.pumpAndSettle();
    expect(repository.sent, ['labour']);
    expect(repository.asked, ['villa', 'flat', 'villa', 'villa']);
    expect(find.text('بند الصرف غير متاح لهذا المركز'), findsOneWidget);
    expect(find.text('2 · محارة / مصنعية'), findsNothing);
  });

  // A sack of 50 kg reads 50 for users who see materials through the options.
  test('a material unit keeps its conversion for every role', () {
    final material = ScmMaterial.fromJson({
      'id': 'cement',
      'name': 'أسمنت',
      'baseUnit': {'id': 'kg', 'name': 'كيلو جرام'},
      'units': [
        {'id': 'kg', 'name': 'كيلو جرام', 'conversionToBase': 1},
        {'id': 'sack', 'name': 'شيكارة', 'conversionToBase': 50.0},
      ],
    });
    final shown = ScmCatalogMaterial.fromOption(material);
    expect(shown.conversions.map((unit) => unit.conversionToBase), [
      '1',
      '50.0',
    ]);
  });
}

class _CentreRepository extends CustodyRepository {
  _CentreRepository() : super(ApiClient(dio: Dio(), cookieJar: CookieJar()));

  final asked = <String>[];
  final sent = <String>[];
  String? evidence;
  String? contractor;
  List<String>? images;

  // Refuses every expense the way the server does for a closed category.
  @override
  Future<void> createExpense({
    required String centerId,
    required String categoryId,
    required String amount,
    required String entryDate,
    required String description,
    required String evidenceType,
    String? note,
    String? centerType,
    String? contractorId,
    String? ownerId,
    List<String> invoicePaths = const [],
  }) async {
    evidence = evidenceType;
    contractor = contractorId;
    images = invoicePaths;
    sent.add(categoryId);
    throw const ApiError(
      'بند الصرف غير متاح لهذا المركز',
      code: 'EXPENSE_CATEGORY_NOT_AVAILABLE',
    );
  }

  // One centre offers plastering and its labour; the other offers nothing.
  @override
  Future<List<ExpenseReference>> expenseCategories(String centerId) async {
    asked.add(centerId);
    if (centerId != 'villa') return const [];
    return offeredCategories([
      {'id': 'plaster', 'name': 'محارة', 'code': '1', 'parentId': null},
      {'id': 'labour', 'name': 'مصنعية', 'code': '2', 'parentId': 'plaster'},
    ]);
  }

  @override
  Future<ExpenseOptions> expenseOptions({String? ownerId}) async =>
      const ExpenseOptions(
        centers: [
          ExpenseReference(id: 'villa', name: 'فيلا', code: 'V'),
          ExpenseReference(id: 'flat', name: 'شقة', code: 'F'),
        ],
        categories: [],
        contractors: [ExpenseReference(id: 'ahmed', name: 'أحمد', code: 'A')],
        people: [],
        subCategories: [],
        costDetailsEnabled: false,
        today: '2026-12-25',
        custodyId: 'custody',
      );

  @override
  Future<CustodyBalance> balance([String? ownerId]) async =>
      CustodyBalance.fromJson(const {'remaining': '100.00'});

  @override
  Future<bool> cashInvoiceRequired() async => false;
}
