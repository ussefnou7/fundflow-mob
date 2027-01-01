import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/core/widgets/app_screen.dart';
import 'package:fundflow_mob/features/scm/data/quotation_repository.dart';
import 'package:fundflow_mob/features/scm/data/scm_repository.dart';
import 'package:fundflow_mob/features/scm/domain/quotation_models.dart';
import 'package:fundflow_mob/features/scm/domain/scm_models.dart';
import 'package:fundflow_mob/features/scm/presentation/scm_quotations_screen.dart';
import 'package:fundflow_mob/features/workflow/data/workflow_repository.dart';
import 'package:fundflow_mob/features/workflow/domain/workflow_models.dart';

import 'support/currency_fixtures.dart';

// Loads the app fonts so text and icons lay out as on a phone.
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

// Shows a pushed page as the app does: with nothing behind it, so a page
// without its own background fails here too.
Widget _app(Widget child) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: AppTheme.light(),
  builder: (_, page) =>
      Directionality(textDirection: TextDirection.rtl, child: page!),
  home: child,
);

// The plaster item as the server sends it: 500 m² at 85.50, 42,750.00 in all.
Map<String, dynamic> _plasterItem({Map<String, dynamic>? approvedMaterial}) => {
  'id': 'item-1',
  'sortOrder': 1,
  'description': 'محارة داخلية',
  'unit': {'id': 'm2', 'name': 'م²'},
  'quantity': 500,
  'unitCost': 85.50,
  'totalCost': '42750.00',
  'materialQuotationCount': 1,
  'approvedMaterialQuotation': approvedMaterial,
  'contractorQuotationCount': 2,
  'approvedContractorQuotation': null,
};

// One contractor quotation on the plaster: 500 m² at [rate].
Map<String, dynamic> _contractorQuotation(
  String id,
  String name,
  String rate,
  String total,
  String status,
) => {
  'id': id,
  'documentNo': 'CQ-27/$id',
  'dateTrx': '2027-01-10',
  'estimateId': 'estimate-1',
  'estimateItemId': 'item-1',
  'contractor': {'id': 'contractor-$id', 'name': name},
  'totalAmount': total,
  'currencyId': egpId,
  'currencyCode': 'EGP',
  'status': status,
  'trail': <String, dynamic>{},
  'lines': [
    {
      'id': 'line-$id',
      'lineNo': 1,
      'description': 'محارة داخلية',
      'unit': {'id': 'm2', 'name': 'م²'},
      'quantity': 500,
      'rate': rate,
      'amount': total,
    },
  ],
  'version': 1,
};

const _estimateJson = <String, dynamic>{
  'id': 'estimate-1',
  'projectName': 'فيلا التجمع',
  'costCenter': {'id': 'centre-1', 'name': 'فيلا التجمع'},
  'currencyId': egpId,
  'currencyCode': 'EGP',
  'assignee': {'id': 'buyer-1', 'name': 'مسؤول المشتريات'},
};

// The item page: an approved cement quotation (14,300.00) and two contractor offers.
final _itemJson = <String, dynamic>{
  'estimate': {
    'id': 'estimate-1',
    'projectName': 'فيلا التجمع',
    'costCenter': {'id': 'centre-1', 'name': 'فيلا التجمع'},
    'currencyId': egpId,
    'currencyCode': 'EGP',
  },
  'item': _plasterItem(
    approvedMaterial: {
      'id': 'mq-1',
      'documentNo': 'MQ-27/0001',
      'party': {'id': 'supplier-1', 'name': 'مورد الأسمنت'},
      'totalAmount': '14300.00',
    },
  ),
  'materialQuotations': [
    {
      'id': 'mq-1',
      'documentNo': 'MQ-27/0001',
      'dateTrx': '2027-01-10',
      'estimateId': 'estimate-1',
      'estimateItemId': 'item-1',
      'supplier': {'id': 'supplier-1', 'name': 'مورد الأسمنت'},
      'totalAmount': '14300.00',
      'currencyId': egpId,
      'currencyCode': 'EGP',
      'status': 'APPROVED',
      'trail': <String, dynamic>{},
      'hasPurchaseOrder': false,
      'lines': [
        {
          'id': 'mql-1',
          'lineNo': 1,
          'material': {'id': 'cement', 'name': 'أسمنت'},
          'unit': {'id': 'bag', 'name': 'شيكارة'},
          'quantity': 100,
          'baseQuantity': 5,
          'unitPrice': '95.0000',
          'lineTotal': '9500.00',
        },
      ],
      'version': 2,
    },
  ],
  'contractorQuotations': [
    _contractorQuotation('0001', 'مقاول أ', '80.00', '40000.00', 'SUBMITTED'),
    _contractorQuotation('0002', 'مقاول ب', '90.00', '45000.00', 'DRAFT'),
  ],
};

void main() {
  setUpAll(_loadFonts);

  // The server's item reads into cards with the difference from the actual cost.
  test('an item with its quotations reads from the server shape', () {
    final details = ItemQuotations.fromJson(_itemJson);
    expect(details.item.totalCost, '42750.00');
    expect(details.item.approvedMaterialQuotation?.party.name, 'مورد الأسمنت');
    expect(details.materialQuotations.single.lines.single.price, '95.0000');
    expect(details.contractorQuotations.map((q) => q.party.name), [
      'مقاول أ',
      'مقاول ب',
    ]);

    final below = differenceFromActualCost('40000.00', '42750.00')!;
    expect(below.money(), '-2,750.00');
    final above = differenceFromActualCost('45000.00', '42750.00')!;
    expect(above.money(), '2,250.00');
    expect(differenceFromActualCost('45000.00', null), isNull);
  });

  // An order line keeps its quotation link, so editing the order sends it back.
  test('an order line reads its material quotation line', () {
    final line = ScmDocumentLine.fromJson({
      'id': 'pol-1',
      'material': {'id': 'cement', 'name': 'أسمنت'},
      'unit': {'id': 'bag', 'name': 'شيكارة'},
      'quantity': 100,
      'materialQuotationLineId': 'mql-1',
    });
    expect(line.materialQuotationLineId, 'mql-1');
  });

  // Both pages opened from the list cover the workspace, so each needs its own
  // background, status bar room and working back button.
  testWidgets('the estimate and item pages open as full pages', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 40);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(
        Scaffold(
          body: SafeArea(
            child: ScmQuotationEstimatesScreen(
              scm: _FakeScm(_FakeQuotations()),
              permissions: const {'SCM_QUOTATIONS_MANAGE'},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('فيلا التجمع').first);
    await tester.pumpAndSettle();
    expect(find.byType(AppDetailScaffold), findsOneWidget);
    expect(find.text('التكلفة الفعلية 42,750.00 EGP'), findsOneWidget);
    expect(find.text('25'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('التكلفة الفعلية 42,750.00 EGP')).dy,
      greaterThan(40),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/scm_quotation_board_390x844.png'),
    );

    await tester.tap(find.text('محارة داخلية'));
    await tester.pumpAndSettle();
    expect(find.byType(AppDetailScaffold), findsOneWidget);
    expect(find.text('خامات'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/scm_quotation_item_390x844.png'),
    );

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('25'), findsOneWidget);
  });

  // The buyer and approver see the offers side by side and act on the right document.
  testWidgets('the item page compares offers and approves from the card', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final quotations = _FakeQuotations();
    final workflow = _FakeWorkflow();

    await tester.pumpWidget(
      _app(
        QuotationItemScreen(
          scm: _FakeScm(quotations),
          itemId: 'item-1',
          permissions: const {
            'SCM_QUOTATIONS_MANAGE',
            'SCM_QUOTATIONS_APPROVE',
            'SCM_ORDERS_MANAGE',
          },
          workflow: workflow,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The materials tab opens first, closed by its approval and ready for the order.
    expect(find.text('محارة داخلية'), findsWidgets);
    expect(find.text('اعتُمد عرض خامات لهذا البند'), findsOneWidget);
    expect(find.text('إنشاء أمر شراء'), findsOneWidget);
    expect(find.text('عرض خامات'), findsNothing);
    expect(find.text('مقاول أ'), findsNothing);

    // The contractors tab compares both offers against the actual cost and still takes offers.
    await tester.tap(find.text('مقاولون'));
    await tester.pumpAndSettle();
    expect(find.text('أقل من التكلفة الفعلية بـ 2,750.00'), findsOneWidget);
    expect(find.text('أعلى من التكلفة الفعلية بـ 2,250.00'), findsOneWidget);
    expect(find.text('عرض مقاول'), findsOneWidget);

    await tester.ensureVisible(find.text('موافقة'));
    await tester.tap(find.text('موافقة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد موافقة'));
    await tester.pumpAndSettle();
    expect(workflow.actions, [('CONTRACTOR_QUOTATION', '0001', 'APPROVE')]);

    await tester.ensureVisible(find.text('إرسال للاعتماد'));
    await tester.tap(find.text('إرسال للاعتماد'));
    await tester.pumpAndSettle();
    expect(quotations.submitted, ['0002']);
  });

  // An approver without the manage permission sees the offers but no write buttons.
  testWidgets('an approver alone gets no write buttons', (tester) async {
    tester.view.physicalSize = const Size(390, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _app(
        QuotationItemScreen(
          scm: _FakeScm(_FakeQuotations()),
          itemId: 'item-1',
          initialType: QuotationType.contractor,
          permissions: const {'SCM_QUOTATIONS_APPROVE'},
          workflow: _FakeWorkflow(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Opened on the contractors tab, as an approval of a contractor quotation does.
    expect(find.text('مقاول أ'), findsOneWidget);
    expect(find.text('موافقة'), findsOneWidget);
    expect(find.text('إنشاء أمر شراء'), findsNothing);
    expect(find.text('إرسال للاعتماد'), findsNothing);
    expect(find.text('عرض مقاول'), findsNothing);
  });
}

// Hands the screen the fake quotations instead of a network client.
class _FakeScm extends ScmRepository {
  _FakeScm(this._quotations) : super(_client());

  final QuotationRepository _quotations;

  @override
  QuotationRepository get quotations => _quotations;
}

// Serves the estimates, their items and the item page, and records submissions.
class _FakeQuotations extends QuotationRepository {
  _FakeQuotations() : super(_client());

  final submitted = <String>[];

  @override
  Future<List<QuotableEstimate>> estimates() async => [
    QuotableEstimate.fromJson(_estimateJson),
  ];

  @override
  Future<QuotationBoard> board(String estimateId) async =>
      QuotationBoard.fromJson({
        'estimate': _estimateJson,
        'totalCost': '42750.00',
        'items': [
          {..._plasterItem(), 'quantity': 25.0},
        ],
      });

  @override
  Future<ItemQuotations> item(String estimateItemId) async =>
      ItemQuotations.fromJson(_itemJson);

  @override
  Future<Quotation> submit(Quotation quotation) async {
    submitted.add(quotation.id);
    return quotation;
  }
}

// Offers approval on submitted quotations and records each decision.
class _FakeWorkflow extends WorkflowRepository {
  _FakeWorkflow() : super(_client());

  final actions = <(String, String, String)>[];

  @override
  Future<WorkflowState> state(String docType, String docId) async =>
      WorkflowState(
        status: docId == '0001' ? 'PENDING' : 'COMPLETED',
        currentStep: 'الاعتماد',
        actions: docId == '0001'
            ? const [
                WorkflowAction(
                  code: 'APPROVE',
                  label: 'موافقة',
                  commentRequired: false,
                ),
              ]
            : const [],
        steps: const [],
        history: const [],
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
