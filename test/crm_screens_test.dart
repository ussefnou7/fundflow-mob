import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/features/crm/data/crm_repository.dart';
import 'package:fundflow_mob/features/crm/domain/crm_models.dart';
import 'package:fundflow_mob/features/crm/presentation/inspection_detail_screen.dart';
import 'package:fundflow_mob/features/crm/presentation/lead_file_screen.dart';
import 'package:fundflow_mob/features/custody/data/custody_repository.dart';
import 'package:fundflow_mob/features/custody/domain/custody_models.dart'
    show LedgerKind;
import 'package:fundflow_mob/features/meetings/data/meetings_repository.dart';
import 'package:fundflow_mob/features/meetings/domain/meeting_models.dart';

void main() {
  setUpAll(_loadFonts);

  testWidgets('lead file lists each sub-tab as a table and adds in a sheet', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final crm = _FakeCrmRepository();

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: LeadFileScreen(
              repository: crm,
              meetings: _FakeMeetingsRepository(),
              id: 'lead-1',
              embedded: true,
              permissions: const {'CRM_LEAD_MANAGE', 'CRM_INSPECTION_MANAGE'},
              onEdit: (_) async => false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The client's fields show; only the dealing counters fold.
    expect(find.text('المصدر'), findsOneWidget);
    expect(find.text('إلغاء من الشركة'), findsNothing);
    await tester.tap(find.text('سجل تعامل العميل'));
    await tester.pumpAndSettle();
    expect(find.text('إلغاء من الشركة'), findsOneWidget);
    await tester.tap(find.text('سجل تعامل العميل'));
    await tester.pumpAndSettle();
    expect(find.text('إلغاء من الشركة'), findsNothing);

    // Inspections: compact rows, the add button above them.
    await tester.scrollUntilVisible(
      find.textContaining('م. كريم'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('حجز معاينة'), findsOneWidget);
    expect(find.textContaining('م. كريم'), findsOneWidget);
    expect(find.text('محجوزة'), findsOneWidget);

    // Follow-ups: labels, not codes.
    await tester.tap(find.text('المتابعة'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('أرسلت عرض السعر'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('النتيجة'), findsOneWidget);
    expect(find.text('واتساب'), findsOneWidget);
    expect(find.text('لم يرد'), findsWidgets);
    expect(find.text('WHATSAPP'), findsNothing);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/crm_lead_follow_ups_390x844.png'),
    );

    // A new follow-up opens a bottom sheet, not an inline form.
    await tester.tap(find.text('حجز متابعة'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('حفظ المتابعة'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/crm_follow_up_sheet_390x844.png'),
    );
    await tester.tap(find.text('حفظ المتابعة'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(crm.followUpsAdded, 1);

    // Meetings: a table with Arabic type and status.
    await tester.tap(find.text('الاجتماعات'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('حضوري'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('مجدول'), findsOneWidget);

    await tester.tap(find.text('حجز اجتماع'));
    await tester.pumpAndSettle();
    final invite = find.text('إضافة حاضر');
    await tester.ensureVisible(invite);
    await tester.tap(invite);
    await tester.pumpAndSettle();
    await tester.tap(find.text('كريم محمود').last);
    await tester.pumpAndSettle();
    await tester.tap(invite);
    await tester.pumpAndSettle();
    await tester.tap(find.text('سلمى أحمد').last);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(InputChip, 'كريم محمود'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'سلمى أحمد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'an assigned engineer can open the map and record inspection money',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final crm = _FakeCrmRepository();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: InspectionDetailScreen(
              repository: crm,
              id: 'inspection-1',
              permissions: const {'CRM_INSPECTION_OWN'},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('الخرائط'), findsOneWidget);
      expect(find.text('اتصال'), findsOneWidget);
      expect(find.text('واتساب'), findsOneWidget);
      expect(find.text('المهندسون'), findsOneWidget);
      expect(find.text('م. كريم، م. سلمى'), findsOneWidget);
      expect(find.text('125 م²'), findsOneWidget);
      expect(find.text('1.5 ساعة'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('تسجيل التحصيل'), 180);
      await tester.pumpAndSettle();
      await tester.tap(find.text('تسجيل التحصيل'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'المبلغ المحصل فعليًا *'),
        '1450',
      );
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(crm.collected, 1450);
      expect(find.text('1,450.00'), findsOneWidget);
      expect(find.text('تسجيل التحصيل'), findsNothing);

      await tester.scrollUntilVisible(find.text('إضافة مصروف'), 120);
      await tester.pumpAndSettle();
      await tester.tap(find.text('إضافة مصروف'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'نوع المصروف *'),
        'انتقال',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'مبلغ المصروف *'),
        '50',
      );
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(find.text('انتقال'), findsOneWidget);
      expect(crm.inspectionExpenses.single.amount, '50');
      expect(find.text('نوع المصروف'), findsOneWidget);
      expect(find.text('الإجمالي'), findsOneWidget);
    },
  );

  // Someone other than the engineer cannot save before naming who has the money.
  testWidgets('a manager names whose custody the net goes to', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final crm = _FakeCrmRepository()..namesCustodyHolder = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: InspectionDetailScreen(
            repository: crm,
            id: 'inspection-1',
            permissions: const {'CRM_INSPECTION_MANAGE'},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('تسجيل التحصيل'), 180);
    await tester.pumpAndSettle();
    await tester.tap(find.text('تسجيل التحصيل'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(crm.collected, isNull);
    expect(
      find.text('حدّد من استلم المبلغ لينزل الصافي في عهدته.'),
      findsOneWidget,
    );

    await tester.tap(find.text('اختر من استلم المبلغ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('م. سلمى').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(crm.collected, 1500);
    expect(crm.custodyHolder, 'user-2');
  });

  // The statement opts in to inspection rows and keeps the server's amounts signed.
  test('the custody statement reads the signed inspection nets', () async {
    // Builds the ledger's new union member, including a positive or negative amount.
    Map<String, Object?> inspectionRow(String id, String amount) => {
      'inspectionNet': {
        'id': id,
        'ownerName': 'م. كريم',
        'amount': amount,
        'description': 'إضافة من معاينة أحمد',
        'entryDate': '2027-01-01',
      },
    };

    final dio = Dio(BaseOptions(baseUrl: 'https://fundflow.example'));
    final client = ApiClient(dio: dio, cookieJar: CookieJar());
    client.companyId = 'company-1';
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          expect(options.uri.path, '/api/custody/ledger');
          expect(options.uri.queryParameters['includeInspectionNet'], 'true');
          expect(options.headers['X-Company-Id'], 'company-1');
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {
                'items': [
                  inspectionRow('net-1', '850.00'),
                  inspectionRow('net-2', '-150.00'),
                ],
                'total': 2,
              },
            ),
          );
        },
      ),
    );

    final page = await CustodyRepository(client).ledger();
    expect(page.items.first.kind, LedgerKind.inspectionNet);
    expect(page.items.first.description, 'إضافة من معاينة أحمد');
    expect(page.items.map((line) => line.amount), ['850.00', '-150.00']);
  });

  testWidgets('client inspection tab opens management and print options', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final crm = _FakeCrmRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: LeadFileScreen(
            repository: crm,
            id: 'lead-1',
            permissions: const {'CRM_INSPECTION_MANAGE'},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.textContaining('م. كريم'), 300);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('م. كريم'));
    await tester.pumpAndSettle();
    // The inspection opens in its own screen, with no hero card.
    expect(find.text('تفاصيل المعاينة'), findsOneWidget);
    expect(find.text('موعد المعاينة'), findsNothing);
    await tester.scrollUntilVisible(find.text('الطباعة و PDF'), 250);
    await tester.pumpAndSettle();
    expect(find.text('تعديل المعاينة'), findsOneWidget);
    expect(find.text('تأجيل'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('رفع صورة التقرير'), 180);
    await tester.pumpAndSettle();
    await tester.tap(find.text('رفع صورة التقرير'));
    await tester.pumpAndSettle();
    expect(find.text('التقاط صورة'), findsOneWidget);
    expect(find.text('اختيار صورة'), findsOneWidget);
    Navigator.of(tester.element(find.text('التقاط صورة'))).pop();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('الطباعة و PDF'), 180);
    await tester.pumpAndSettle();
    expect(find.text('إلغاء المعاينة'), findsOneWidget);
    await tester.tap(find.text('الطباعة و PDF'));
    await tester.pumpAndSettle();
    expect(find.text('طباعة'), findsOneWidget);
    expect(find.text('حفظ PDF'), findsOneWidget);
    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('إلغاء المعاينة'), 150);
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء المعاينة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اختر…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('العميل').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'السبب'),
      'طلب العميل',
    );
    await tester.tap(find.text('تأكيد الإلغاء'));
    await tester.pumpAndSettle();
    expect(crm.cancelledBy, 'CLIENT');
    expect(find.text('طلب العميل'), findsOneWidget);
    expect(find.text('تأجيل'), findsNothing);
    expect(tester.takeException(), isNull);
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

const _lead = CrmLeadDetail(
  id: 'lead-1',
  name: 'أحمد سمير',
  mobile: '01001234567',
  status: 'INSPECTION_BOOKED',
  version: 1,
  address: 'فيلا 12، الحي الثالث',
  behaviour: CrmBehaviour(
    inspections: 1,
    clientCancellations: 0,
    clientReschedules: 0,
    companyCancellations: 0,
    noShows: 0,
    noAnswers: 1,
  ),
);

class _FakeCrmRepository extends CrmRepository {
  _FakeCrmRepository() : super(ApiClient(dio: Dio(), cookieJar: CookieJar()));

  int followUpsAdded = 0;

  num? collected;
  String? custodyHolder;

  /// Whether the server asks this user to name who received the money.
  bool namesCustodyHolder = false;
  String? cancelledBy;
  String? cancelReason;

  @override
  Future<Uint8List?> inspectionReportLogo() async => null;

  @override
  Future<CrmInspection> changeInspectionAppointment(
    CrmInspection item, {
    required String side,
    required String reason,
    String? scheduledAt,
  }) async {
    cancelledBy = side;
    cancelReason = reason;
    return inspection(item.id);
  }

  final inspectionExpenses = <CrmExpense>[];

  @override
  Future<CrmInspection> inspection(String id) async => CrmInspection.fromJson({
    'id': id,
    'lead': {'id': _lead.id, 'name': _lead.name, 'mobile': _lead.mobile},
    'status': cancelledBy != null
        ? 'CANCELLED'
        : (collected == null ? 'BOOKED' : 'DONE'),
    'cancelledBySide': cancelledBy,
    'cancelReason': cancelReason,
    'version': collected == null ? 1 : 2,
    'agreedPrice': 1500,
    'scheduledAt': '2026-12-05T14:00:00+02:00',
    'address': 'العبور',
    'inspectionType': {'id': 'type-1', 'name': 'مطعم'},
    'collectedAmount': collected,
    'locationUrl': 'https://maps.apple.com/?q=Cairo',
    'mapsUrl': 'https://maps.apple.com/?q=Cairo',
    'area': 125,
    'expectedHours': 1.5,
    'engineers': [
      {'id': 'user-1', 'name': 'م. كريم'},
      {'id': 'user-2', 'name': 'م. سلمى'},
    ],
    'custodyHolderOptions': [
      if (namesCustodyHolder) ...[
        {'id': 'user-1', 'name': 'م. كريم'},
        {'id': 'user-2', 'name': 'م. سلمى'},
      ],
    ],
    'canCollect': cancelledBy == null && collected == null,
    'canAddExpense': cancelledBy == null,
    'canEditReport': cancelledBy == null,
    'expensesTotal': inspectionExpenses.fold<num>(
      0,
      (total, expense) => total + num.parse(expense.amount),
    ),
    'expenses': [
      for (final expense in inspectionExpenses)
        {
          'id': expense.id,
          'expenseType': expense.expenseType,
          'amount': expense.amount,
        },
    ],
  });

  @override
  Future<void> collectInspection(
    CrmInspection item,
    num amount, {
    String? custodyHolderId,
  }) async {
    expect(item.version, 1);
    collected = amount;
    custodyHolder = custodyHolderId;
  }

  @override
  Future<void> addInspectionExpense(
    String id, {
    required String expenseType,
    required num amount,
    required String note,
  }) async {
    inspectionExpenses.add(
      CrmExpense(
        id: 'expense-1',
        expenseType: expenseType,
        amount: amount.toString(),
        note: note,
        version: 1,
      ),
    );
  }

  @override
  Future<CrmLeadDetail> lead(String id) async => _lead;

  Future<List<CrmRef>> organizationUsers() async => const [
    CrmRef(id: 'user-1', name: 'م. كريم'),
  ];

  @override
  Future<CrmPage<CrmInspection>> inspections({
    String? from,
    String? to,
    String? status,
    String? engineerId,
    String? leadId,
    int page = 0,
    int size = 20,
  }) async => const CrmPage(
    items: [
      CrmInspection(
        id: 'inspection-1',
        lead: _lead,
        scheduledAt: '2026-11-25T10:30:00+02:00',
        engineer: CrmRef(id: 'user-1', name: 'م. كريم'),
        agreedPrice: '1500',
        status: 'BOOKED',
        expensesTotal: '0',
        version: 1,
        address: 'فيلا 12، الحي الثالث',
      ),
    ],
    total: 1,
    page: 0,
    size: 100,
  );

  @override
  Future<List<CrmFollowUp>> followUps(String leadId) async => const [
    CrmFollowUp(
      id: 'follow-1',
      channel: 'WHATSAPP',
      occurredAt: '2026-11-23T12:00:00+02:00',
      actor: CrmRef(id: 'user-2', name: 'منى'),
      outcome: 'NO_ANSWER',
      note: 'أرسلت عرض السعر',
      nextFollowUpAt: '2026-11-26T11:00:00+02:00',
    ),
  ];

  @override
  Future<CrmFollowUp> addFollowUp(
    String leadId, {
    required String channel,
    String? outcome,
    String? note,
    String? nextFollowUpAt,
    String? inspectionId,
  }) async {
    followUpsAdded++;
    return CrmFollowUp(
      id: 'follow-2',
      channel: channel,
      occurredAt: '2026-11-24T12:00:00+02:00',
      actor: const CrmRef(id: 'user-2', name: 'منى'),
      outcome: outcome,
    );
  }
}

class _FakeMeetingsRepository extends MeetingsRepository {
  _FakeMeetingsRepository()
    : super(ApiClient(dio: Dio(), cookieJar: CookieJar()));

  @override
  Future<List<CrmRef>> leadInvitees(String leadId) async => const [
    CrmRef(id: 'kareem', name: 'كريم محمود'),
    CrmRef(id: 'salma', name: 'سلمى أحمد'),
  ];

  @override
  Future<List<Meeting>> forOwner(String ownerType, String ownerId) async =>
      const [
        Meeting(
          id: 'meeting-1',
          ownerType: 'CRM_LEAD',
          ownerId: 'lead-1',
          ownerLabel: 'أحمد سمير',
          title: 'اجتماع مع أحمد سمير',
          meetingType: 'IN_PERSON',
          startAt: '2026-11-27T13:00:00+02:00',
          organizer: CrmRef(id: 'user-2', name: 'منى'),
          status: 'SCHEDULED',
          remindBeforeMinutes: 60,
          attendees: [],
          version: 1,
          location: 'مقر الشركة',
        ),
      ];
}
