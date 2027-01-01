import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/features/workorders/data/work_orders_repository.dart';
import 'package:fundflow_mob/features/workorders/domain/work_order_models.dart';
import 'package:fundflow_mob/features/workorders/presentation/phases_screen.dart';
import 'package:fundflow_mob/features/workorders/presentation/work_orders_screen.dart';

import 'support/currency_fixtures.dart';

void main() {
  setUpAll(_loadFonts);

  // The manager's list, order page, accept and return decisions, and the new-order sheet.
  testWidgets('manager runs an order from the list to accepting a phase', (
    tester,
  ) async {
    _phoneSize(tester);
    final repository = _FakeWorkOrders();
    await tester.pumpWidget(
      _app(WorkOrdersScreen(repository: repository, canCreate: true)),
    );
    await tester.pumpAndSettle();

    // The list: a table with the warnings beside the number, no raw status codes.
    expect(find.text('تصميم فيلا التجمع'), findsOneWidget);
    expect(find.text('لم يُحصَّل المقدم'), findsOneWidget);
    expect(find.text('متأخر'), findsOneWidget);
    expect(find.text('1 من 5'), findsOneWidget);
    expect(find.text('IN_PROGRESS'), findsNothing);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/work_orders_390x844.png'),
    );

    // The new-order sheet: the centre's contract is offered, the template list shows.
    await tester.tap(find.text('أمر عمل'));
    await tester.pumpAndSettle();
    expect(find.text('أمر عمل جديد'), findsOneWidget);
    expect(find.text('قالب المراحل'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/work_order_form_390x844.png'),
    );
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();

    // The order page: the progress panel, the contract and the phases.
    await tester.tap(find.text('تصميم فيلا التجمع'));
    await tester.pumpAndSettle();
    expect(find.text('من 5 مراحل مقبولة'), findsOneWidget);
    expect(find.text('مدير الأمر: م. خالد سمير'), findsOneWidget);
    expect(find.text('لم يُحصَّل المقدم — العمل غير متوقف'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/work_order_390x844.png'),
    );
    await tester.scrollUntilVisible(
      find.text('إعادة للتعديل'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('تبدأ بعد قبول «المخططات المعمارية»'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/work_order_phases_390x844.png'),
    );

    // Return for rework needs a reason; it is sent with the phase's version.
    await tester.tap(find.text('إعادة للتعديل'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/work_order_return_390x844.png'),
    );
    await tester.tap(find.text('إعادة'));
    await tester.pumpAndSettle();
    expect(find.text('اكتب سبب الإعادة.'), findsOneWidget);
    expect(repository.returned, isNull);
    await tester.enterText(find.byType(TextField).last, 'عدّل الواجهة');
    await tester.tap(find.text('إعادة'));
    await tester.pumpAndSettle();
    expect(repository.returned, ('phase-2', 'عدّل الواجهة'));

    // Accepting asks first and names the next phase.
    await tester.scrollUntilVisible(
      find.text('قبول'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('قبول'));
    await tester.pumpAndSettle();
    expect(find.textContaining('التالية «الإنشائي»'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/work_order_accept_390x844.png'),
    );
    await tester.tap(find.text('قبول').last);
    await tester.pumpAndSettle();
    expect(repository.accepted, 'phase-2');
  });

  // The responsible's «المراحل»: start, the waiting hint and delivering by a link.
  testWidgets('responsible starts and delivers their phases', (tester) async {
    _phoneSize(tester);
    final repository = _FakeWorkOrders();
    await tester.pumpWidget(_app(PhasesScreen(repository: repository)));
    await tester.pumpAndSettle();

    expect(find.text('المراحل'), findsOneWidget);
    expect(
      find.text('سبب الإعادة: أضف صور الحمامات بعد التركيب'),
      findsOneWidget,
    );
    expect(find.text('بانتظار قبول مدير الأمر'), findsOneWidget);
    expect(find.text('تبدأ بعد قبول المرحلة السابقة'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/work_order_my_phases_390x844.png'),
    );

    await tester.tap(find.text('بدء'));
    await tester.pumpAndSettle();
    expect(repository.started, 'phase-c');

    // The delivery sheet opens on «ملف» with the three ways to choose one.
    await tester.tap(find.text('تسليم').first);
    await tester.pumpAndSettle();
    expect(find.text('من الملفات'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/work_order_deliver_390x844.png'),
    );

    // A link must be https; a valid one is sent without a file.
    await tester.tap(find.text('رابط'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).first,
      'http://drive.example',
    );
    await tester.tap(find.text('تسليم').last);
    await tester.pumpAndSettle();
    expect(find.text('الرابط يجب أن يبدأ بـ https://'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).first,
      'https://drive.example/arch',
    );
    await tester.tap(find.text('تسليم').last);
    await tester.pumpAndSettle();
    expect(repository.delivered, (
      'phase-a',
      'https://drive.example/arch',
      null,
    ));
  });
}

// Sizes the test view like an iPhone 15.
void _phoneSize(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

// Wraps a screen in the app's theme, right to left.
Widget _app(Widget screen) => withCompanyCurrency(
  MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(body: screen),
    ),
  ),
);

// Loads Cairo and the icon font so the goldens show real text.
Future<void> _loadFonts() async {
  final cairo = FontLoader('Cairo')
    ..addFont(rootBundle.load('assets/fonts/Cairo.ttf'));
  final lucide = FontLoader('packages/lucide_icons_flutter/Lucide')
    ..addFont(
      rootBundle.load('packages/lucide_icons_flutter/assets/lucide.ttf'),
    );
  await Future.wait([cairo.load(), lucide.load()]);
}

Map<String, dynamic> _person(String id, String name) => {
  'id': id,
  'code': id.toUpperCase(),
  'name': name,
};

// A phase as the API sends it.
Map<String, dynamic> _phase(
  String id,
  int order,
  String title,
  String status, {
  Map<String, dynamic>? responsible,
  String start = '2027-01-03',
  String due = '2027-01-10',
  Map<String, dynamic> extra = const {},
}) => {
  'id': id,
  'workOrderId': 'order-1',
  'sortOrder': order,
  'title': title,
  'responsible': responsible,
  'plannedStart': start,
  'plannedDue': due,
  'status': status,
  'overdue': false,
  'version': 3,
  ...extra,
};

final _sara = _person('sara', 'م. سارة عادل');
final _omar = _person('omar', 'م. عمر فتحي');
final _khaled = _person('khaled', 'م. خالد سمير');

/// The prototype's example data, served without a network.
class _FakeWorkOrders extends WorkOrdersRepository {
  _FakeWorkOrders() : super(ApiClient(dio: Dio(), cookieJar: CookieJar()));

  (String, String)? returned;
  String? accepted;
  String? started;
  (String, String?, String?)? delivered;

  // Five orders, one late and one with the advance outstanding.
  @override
  Future<WorkOrderPage> list({
    String search = '',
    String status = '',
    int page = 0,
    int size = 20,
  }) async => WorkOrderPage.fromJson({
    'total': 5,
    'size': 20,
    'items': [
      _row(
        'order-1',
        'WO-26/0001',
        'تصميم فيلا التجمع',
        'IN_PROGRESS',
        1,
        5,
        '2027-02-28',
        advance: true,
      ),
      _row(
        'order-2',
        'WO-26/0002',
        'تشطيب شقة المعادي',
        'IN_PROGRESS',
        3,
        4,
        '2027-01-15',
        overdue: true,
      ),
      _row(
        'order-3',
        'WO-26/0003',
        'رفع مساحي — أرض العبور',
        'NOT_STARTED',
        0,
        2,
        '2027-02-02',
      ),
      _row(
        'order-4',
        'WO-26/0004',
        'تصميم داخلي مكتب الزمالك',
        'COMPLETED',
        3,
        3,
        '2026-12-20',
      ),
      _row(
        'order-5',
        'WO-26/0005',
        'ترخيص مبنى الشيخ زايد',
        'IN_PROGRESS',
        2,
        6,
        '2027-03-30',
      ),
    ],
  });

  // A list row as the API sends it.
  Map<String, dynamic> _row(
    String id,
    String no,
    String title,
    String status,
    int accepted,
    int count,
    String due, {
    bool overdue = false,
    bool advance = false,
  }) => {
    'id': id,
    'documentNo': no,
    'title': title,
    'status': status,
    'phaseCount': count,
    'acceptedCount': accepted,
    'dueDate': due,
    'overdue': overdue,
    'advanceOutstanding': advance ? true : null,
  };

  // The prototype's order: one accepted phase, one delivered, three waiting.
  @override
  Future<WorkOrder> order(String id) async => WorkOrder.fromJson({
    'id': 'order-1',
    'documentNo': 'WO-26/0001',
    'title': 'تصميم فيلا التجمع',
    'centerId': 'center-14',
    'centerName': 'P-014 فيلا التجمع',
    'contractId': 'contract-7',
    'manager': _khaled,
    'startDate': '2027-01-03',
    'dueDate': '2027-02-28',
    'status': 'IN_PROGRESS',
    'canManage': true,
    'version': 4,
    'money': {
      'contractNo': 'C-26/0007',
      'contractTotal': 180000,
      'settled': 0,
      'advance': 54000,
      'remaining': 180000,
      'advanceOutstanding': true,
    },
    'phases': [
      _phase(
        'phase-1',
        1,
        'المفهوم المبدئي',
        'ACCEPTED',
        responsible: _sara,
        extra: {
          'deliveredAt': '2027-01-08T12:00:00Z',
          'deliveryFile': {
            'id': 'file-1',
            'fileName': 'concept-v2.pdf',
            'contentType': 'application/pdf',
            'byteSize': 5033164,
          },
          'acceptedAt': '2027-01-09T09:00:00Z',
          'acceptedBy': _khaled,
        },
      ),
      _phase(
        'phase-2',
        2,
        'المخططات المعمارية',
        'DELIVERED',
        responsible: _sara,
        start: '2027-01-11',
        due: '2027-01-25',
        extra: {
          'deliveredAt': '2027-01-24T13:40:00Z',
          'deliveryLink': 'https://drive.google.com/arch',
          'deliveryNote': 'المساقط الأفقية والواجهات الأربع',
        },
      ),
      _phase(
        'phase-3',
        3,
        'الإنشائي',
        'NOT_STARTED',
        responsible: _omar,
        start: '2027-01-26',
        due: '2027-02-08',
      ),
      _phase(
        'phase-4',
        4,
        'الكهرباء والصحي',
        'NOT_STARTED',
        responsible: _omar,
        start: '2027-02-09',
        due: '2027-02-20',
      ),
      _phase(
        'phase-5',
        5,
        'اللوحات التنفيذية',
        'NOT_STARTED',
        responsible: _sara,
        start: '2027-02-21',
        due: '2027-02-28',
      ),
    ],
  });

  // The responsible's four open phases across three orders.
  @override
  Future<List<MyPhase>> myPhases() async => [
    MyPhase.fromJson({
      'workOrderNo': 'WO-26/0002',
      'workOrderTitle': 'تشطيب شقة المعادي',
      'previousPhasesAccepted': true,
      'phase': {
        ..._phase(
          'phase-a',
          2,
          'الإشراف على التشطيب',
          'IN_PROGRESS',
          responsible: _sara,
          due: '2027-01-15',
        ),
        'overdue': true,
        'returnReason': 'أضف صور الحمامات بعد التركيب',
      },
    }),
    MyPhase.fromJson({
      'workOrderNo': 'WO-26/0001',
      'workOrderTitle': 'تصميم فيلا التجمع',
      'previousPhasesAccepted': true,
      'phase': _phase(
        'phase-b',
        2,
        'المخططات المعمارية',
        'DELIVERED',
        responsible: _sara,
        due: '2027-01-25',
        extra: {
          'deliveredAt': '2027-01-24T13:40:00Z',
          'deliveryLink': 'https://drive.google.com/arch',
          'deliveryNote': 'المساقط الأفقية والواجهات الأربع',
        },
      ),
    }),
    MyPhase.fromJson({
      'workOrderNo': 'WO-26/0005',
      'workOrderTitle': 'ترخيص مبنى الشيخ زايد',
      'previousPhasesAccepted': true,
      'phase': _phase(
        'phase-c',
        1,
        'تجهيز ملف الترخيص',
        'NOT_STARTED',
        responsible: _sara,
        due: '2027-02-05',
      ),
    }),
    MyPhase.fromJson({
      'workOrderNo': 'WO-26/0001',
      'workOrderTitle': 'تصميم فيلا التجمع',
      'previousPhasesAccepted': false,
      'phase': _phase(
        'phase-d',
        5,
        'اللوحات التنفيذية',
        'NOT_STARTED',
        responsible: _sara,
        due: '2027-02-28',
      ),
    }),
  ];

  // The candidates for manager and responsible.
  @override
  Future<List<WorkOrderPerson>> people() async => [
    WorkOrderPerson.fromJson(_khaled),
    WorkOrderPerson.fromJson(_sara),
    WorkOrderPerson.fromJson(_omar),
  ];

  // One project centre with a free fixed-price contract.
  @override
  Future<WorkOrderLinkOptions> linkOptions() async =>
      WorkOrderLinkOptions.fromJson({
        'contractsShown': true,
        'centers': [
          {
            'id': 'center-14',
            'code': 'P-014',
            'name': 'فيلا التجمع',
            'contract': {
              'id': 'contract-7',
              'contractNo': 'C-26/0007',
              'billingType': 'FIXED_PRICE',
              'workOrderId': null,
            },
          },
        ],
      });

  // One active template.
  @override
  Future<List<PhaseTemplate>> templates() async => [
    PhaseTemplate.fromJson({
      'id': 'template-1',
      'name': 'تصميم فيلا',
      'active': true,
      'items': [{}, {}, {}, {}, {}],
    }),
  ];

  // Records the return.
  @override
  Future<void> returnForRework(WorkOrderPhase phase, String reason) async =>
      returned = (phase.id, reason);

  // Records the acceptance.
  @override
  Future<void> accept(WorkOrderPhase phase) async => accepted = phase.id;

  // Records the start.
  @override
  Future<void> start(WorkOrderPhase phase) async => started = phase.id;

  // Records the delivery.
  @override
  Future<void> deliver(
    WorkOrderPhase phase, {
    String? link,
    String? filePath,
    String? note,
  }) async => delivered = (phase.id, link, filePath);
}
