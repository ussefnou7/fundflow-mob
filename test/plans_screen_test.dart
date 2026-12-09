import 'package:clock/clock.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/features/plans/data/plan_repository.dart';
import 'package:fundflow_mob/features/plans/domain/plan_models.dart';
import 'package:fundflow_mob/features/plans/presentation/plans_screen.dart';

const _metrics = {
  'total': 4,
  'done': 1,
  'underReview': 1,
  'rejected': 0,
  'overdue': 1,
  'onTime': 1,
  'late': 0,
  'progress': 25,
};

Map<String, dynamic> _plan({String? qc = 'qc'}) => {
  'id': 'plan-1',
  'costCenterId': 'center-1',
  'projectCode': 'PRJ-01',
  'projectName': 'فيلا الشيخ زايد',
  'startDate': '2026-12-01',
  'endDate': '2027-02-28',
  'engineerUserId': 'engineer',
  'engineerName': 'م. أحمد',
  'qcUserId': qc,
  'qcName': qc == null ? null : 'م. سارة',
  'status': 'IN_PROGRESS',
  'version': 3,
  'metrics': _metrics,
};

Map<String, dynamic> _item(String id, String status, {String? title}) => {
  'id': id,
  'planId': 'plan-1',
  'projectName': 'فيلا الشيخ زايد',
  'sectionTitle': 'الدور الأرضي',
  'title': title ?? 'بند $id',
  'description': null,
  'startDate': '2026-12-05',
  'endDate': '2026-12-12',
  'contractorId': null,
  'contractorName': null,
  'qcNote': null,
  'cancelReason': null,
  'cancelledAt': null,
  'overdue': false,
  'durationDays': 7,
  'version': 1,
  'status': status,
};

class _FakePlans extends PlanRepository {
  _FakePlans({this.qc = 'qc'})
    : super(ApiClient(dio: Dio(), cookieJar: CookieJar()));

  final String? qc;
  final steps = <String>[];

  @override
  Future<List<ProjectPlan>> plans(String? status) async => [
    ProjectPlan.fromJson(_plan(qc: qc)),
  ];

  @override
  Future<List<PlanItem>> reviewQueue() async => [
    PlanItem.fromJson(_item('c', 'UNDER_REVIEW')),
  ];

  @override
  Future<PlanDetails> details(String id) async => PlanDetails.fromJson({
    'plan': _plan(qc: qc),
    'contractors': <Object>[],
    'sections': [
      {
        'id': 'section-1',
        'planWorkTitleId': 'title-1',
        'workTitle': 'أعمال المحارة',
        'title': 'الدور الأرضي',
        'startDate': '2026-12-01',
        'endDate': '2026-12-31',
        'contractorId': null,
        'contractorName': null,
        'version': 1,
        'metrics': _metrics,
        'items': [
          _item('a', 'DRAFTED', title: 'تجهيز السطح'),
          _item('b', 'IN_PROGRESS', title: 'طبقة البطانة'),
          _item('c', 'UNDER_REVIEW', title: 'طبقة الضهارة'),
        ],
      },
    ],
  });

  @override
  Future<void> step(
    PlanItem item,
    String action, [
    PlanJson fields = const {},
  ]) async => steps.add('${item.id}:$action');
}

Future<void> _pumpList(
  WidgetTester tester,
  PlanAccess access, [
  _FakePlans? repository,
]) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: Scaffold(
        body: PlansScreen(
          repository: repository ?? _FakePlans(),
          access: access,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openPlan(WidgetTester tester, {bool openGroup = true}) async {
  await tester.tap(find.text('فيلا الشيخ زايد').first);
  await tester.pumpAndSettle();
  if (!openGroup) return;
  // Groups start closed; open the one holding the items.
  await tester.scrollUntilVisible(
    find.text('الدور الأرضي'),
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('الدور الأرضي'));
  await tester.pumpAndSettle();
}

const _engineer = PlanAccess({
  'PROJECT_PLAN_SELF_VIEW',
  'PROJECT_PLAN_SUBMIT',
}, 'engineer');
const _qc = PlanAccess({'PROJECT_PLAN_VIEW', 'PROJECT_PLAN_QC_REVIEW'}, 'qc');
const _manager = PlanAccess({
  'PROJECT_PLAN_VIEW',
  'PROJECT_PLAN_MANAGE',
}, 'manager');
const _viewer = PlanAccess({'PROJECT_PLAN_VIEW'}, 'viewer');

void main() {
  setUpAll(() async {
    final cairo = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo.ttf'));
    final lucide = FontLoader('packages/lucide_icons_flutter/Lucide')
      ..addFont(
        rootBundle.load('packages/lucide_icons_flutter/assets/lucide.ttf'),
      );
    await Future.wait([cairo.load(), lucide.load()]);
  });

  group('item actions follow the server rules', () {
    final plan = ProjectPlan.fromJson(_plan());
    PlanItem item(String status) => PlanItem.fromJson(_item('x', status));

    test('the assigned engineer starts and submits, never reviews', () {
      expect(_engineer.actionsFor(plan, item('DRAFTED')).start, isTrue);
      expect(_engineer.actionsFor(plan, item('IN_PROGRESS')).submit, isTrue);
      expect(_engineer.actionsFor(plan, item('UNDER_REVIEW')).review, isFalse);
      expect(_engineer.actionsFor(plan, item('DRAFTED')).edit, isFalse);
    });

    test('another engineer with SUBMIT cannot work this plan', () {
      const other = PlanAccess({
        'PROJECT_PLAN_SELF_VIEW',
        'PROJECT_PLAN_SUBMIT',
      }, 'someone-else');
      expect(other.actionsFor(plan, item('DRAFTED')).any, isFalse);
    });

    test('only the named QC reviews, and only items under review', () {
      expect(_qc.actionsFor(plan, item('UNDER_REVIEW')).review, isTrue);
      expect(_qc.actionsFor(plan, item('IN_PROGRESS')).review, isFalse);
      const otherQc = PlanAccess({'PROJECT_PLAN_QC_REVIEW'}, 'other-qc');
      expect(otherQc.actionsFor(plan, item('UNDER_REVIEW')).review, isFalse);
    });

    test('a manager works and manages but does not review', () {
      final actions = _manager.actionsFor(plan, item('DRAFTED'));
      expect(actions.start && actions.edit && actions.assign, isTrue);
      expect(actions.cancel, isTrue);
      expect(_manager.actionsFor(plan, item('UNDER_REVIEW')).review, isFalse);
    });

    test('view only does nothing', () {
      expect(_viewer.actionsFor(plan, item('DRAFTED')).any, isFalse);
    });

    test('submitting waits for a QC, and says so', () {
      final noQc = ProjectPlan.fromJson(_plan(qc: null));
      final actions = _engineer.actionsFor(noQc, item('IN_PROGRESS'));
      expect(actions.submit, isFalse);
      expect(actions.blockedReason, contains('مهندس الجودة'));
    });

    test('nothing opens on a done or cancelled item but its history', () {
      expect(_manager.actionsFor(plan, item('DONE')).cancel, isFalse);
      final cancelled = PlanItem.fromJson({
        ..._item('x', 'DRAFTED'),
        'cancelledAt': '2026-12-02T10:00:00Z',
      });
      expect(_manager.actionsFor(plan, cancelled).any, isFalse);
    });
  });

  testWidgets('tabs and the add button follow each role', (tester) async {
    await _pumpList(tester, _viewer);
    expect(find.text('خطة جديدة'), findsNothing);
    expect(find.text('بنودي'), findsNothing);
    expect(find.text('المراجعة'), findsNothing);

    await _pumpList(tester, _manager);
    expect(find.text('خطة جديدة'), findsOneWidget);
    // Review is for the quality engineer or whoever holds QC_REVIEW.
    expect(find.text('المراجعة'), findsNothing);

    await _pumpList(tester, _engineer);
    // Items live inside each plan, not in a tab of their own.
    expect(find.text('بنودي'), findsNothing);
    expect(find.text('المراجعة'), findsNothing);
    expect(find.textContaining('المشاريع المسندة إليك'), findsOneWidget);

    await _pumpList(tester, _qc);
    expect(find.text('المراجعة'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/plans_list_390x844.png'),
    );
  });

  testWidgets('the engineer sees start and submit, and no management', (
    tester,
  ) async {
    final repository = _FakePlans();
    await _pumpList(tester, _engineer, repository);
    await _openPlan(tester);
    expect(find.text('بدء التنفيذ'), findsOneWidget);
    expect(find.text('تسليم للمراجعة'), findsOneWidget);
    expect(find.text('البند بانتظار مراجعتك'), findsNothing);
    expect(find.text('تعديل المدة'), findsNothing);
    expect(find.text('المقاول'), findsNothing);
    expect(find.byTooltip('إسناد مهندس المشروع'), findsNothing);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/plan_detail_engineer_390x844.png'),
    );

    await tester.ensureVisible(find.text('بدء التنفيذ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بدء التنفيذ'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repository.steps, ['a:start']);
    expect(find.text('بدأ تنفيذ البند'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'from the review queue the item opens in place, ready to decide',
    (tester) async {
      await _pumpList(tester, _qc);
      await tester.tap(find.text('المراجعة'));
      await tester.pumpAndSettle();
      expect(find.text('مراجعة البند'), findsOneWidget);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/plans_review_list_390x844.png'),
      );
      await tester.tap(find.text('مراجعة البند'));
      await tester.pumpAndSettle();
      // No separate «البند المطلوب» block: its group opens and scrolls to it.
      expect(find.text('البند المطلوب'), findsNothing);
      expect(find.text('البند بانتظار مراجعتك'), findsOneWidget);
      expect(find.text('بدء التنفيذ'), findsNothing);
      expect(find.text('إلغاء'), findsNothing);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/plan_detail_review_390x844.png'),
      );
    },
  );

  testWidgets('the manager manages the plan, its team and its items', (
    tester,
  ) async {
    await _pumpList(tester, _manager);
    await _openPlan(tester, openGroup: false);
    expect(find.byTooltip('إسناد مهندس المشروع'), findsOneWidget);
    expect(find.text('تعديل المدة'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('الدور الأرضي'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('الدور الأرضي'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.text('إلغاء'), findsWidgets);
    expect(find.text('نوع أعمال جديد'), findsOneWidget);
    expect(find.text('بند جديد'), findsOneWidget);
    expect(find.text('البند بانتظار مراجعتك'), findsNothing);
  });

  testWidgets('without a QC the engineer is told why he cannot submit', (
    tester,
  ) async {
    await _pumpList(tester, _engineer, _FakePlans(qc: null));
    await _openPlan(tester);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(find.text('تسليم للمراجعة'), findsNothing);
    expect(find.text('بانتظار إسناد مهندس الجودة قبل التسليم'), findsOneWidget);
  });

  testWidgets('a notification opens the plan inside the page; back returns', (
    tester,
  ) async {
    final repository = _FakePlans();
    await _pumpList(tester, _viewer, repository);
    await openPlan(
      tester.element(find.byType(PlansScreen)),
      repository: repository,
      access: _viewer,
      id: 'plan-1',
    );
    await tester.pumpAndSettle();
    expect(find.text('فريق المشروع'), findsOneWidget);
    await tester.tap(find.byTooltip('العودة للخطط'));
    await tester.pumpAndSettle();
    expect(find.text('فريق المشروع'), findsNothing);
    expect(find.text('خطط المشاريع'), findsOneWidget);
  });

  testWidgets('the timesheet is for full plan viewers only', (tester) async {
    await withClock(Clock.fixed(DateTime(2026, 12, 10)), () async {
      await _pumpList(tester, _engineer);
      await _openPlan(tester, openGroup: false);
      expect(find.text('Timesheet'), findsNothing);

      await _pumpList(tester, _viewer);
      await _openPlan(tester, openGroup: false);
      await tester.tap(find.text('Timesheet'));
      await tester.pumpAndSettle();
      expect(find.text('Timesheet المشروع'), findsOneWidget);
      expect(find.text('90 يوم'), findsOneWidget);
      expect(find.text('الدور الأرضي'), findsOneWidget);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/plan_timesheet_390x844.png'),
      );
    });
  });
}
