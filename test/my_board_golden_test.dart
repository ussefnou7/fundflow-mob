import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/features/dashboard/data/dashboard_repository.dart';
import 'package:fundflow_mob/features/dashboard/domain/dashboard_models.dart';
import 'package:fundflow_mob/features/dashboard/presentation/dashboard_screen.dart';

/// The employee's board on a narrow Android phone: nothing in the attendance
/// card is cut off, whether or not they punched in.
void main() {
  setUpAll(_loadFonts);
  _managerTests();

  for (final (name, attendance) in [
    (
      'not_punched',
      {
        'shiftStart': '2026-12-12T14:00:00+02:00',
        'shiftEnd': '2026-12-12T18:00:00+02:00',
        'stillIn': false,
      },
    ),
    (
      'present',
      {
        'shiftStart': '2026-12-12T08:00:00+02:00',
        'shiftEnd': '2026-12-12T16:00:00+02:00',
        'firstIn': '2026-12-12T08:04:00+02:00',
        'elapsedMinutes': 155,
        'stillIn': true,
        'siteState': 'INSIDE',
      },
    ),
  ]) {
    testWidgets('employee board, $name', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 780);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final opened = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          locale: const Locale('ar'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: MyBoardScreen(
                repository: _Board(
                  MyBoard.fromJson({
                    'today': '2026-12-12',
                    'attendance': attendance,
                    'tasks': {'today': 2, 'overdue': 1},
                    'requests': {'pending': 0},
                  }),
                ),
                onOpen: opened.add,
                reviewLabel: 'خطط المشاريع',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('حضور اليوم'), findsOneWidget);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/my_board_${name}_360x780.png'),
      );
      await tester.tap(find.text('الوردية'));
      await tester.pumpAndSettle();
      expect(opened, contains(BoardTargets.attendance));
    });
  }
}

Map<String, dynamic> _row(
  String name,
  String status, {
  String? checkIn,
  int late = 0,
  String? site,
  bool missing = false,
}) => {
  'employee': {'id': name, 'code': 'E-$name', 'name': name},
  'status': status,
  'checkIn': checkIn,
  'lateMinutes': late,
  'missingPunch': missing,
  'heldPunches': 0,
  'siteState': site,
  'location': site == null ? null : 'برج النخيل',
};

void _managerTests() {
  testWidgets('manager board, team today and the list by name', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final repository = _Board(
      MyBoard.fromJson({
        'today': '2026-12-12',
        'attendance': {
          'shiftStart': '2026-12-12T08:00:00+02:00',
          'shiftEnd': '2026-12-12T16:00:00+02:00',
          'firstIn': '2026-12-12T07:52:00+02:00',
          'elapsedMinutes': 130,
          'stillIn': true,
        },
        'team': {
          'present': 3,
          'absent': 1,
          'onLeave': 1,
          'late': 1,
          'heldPunches': 0,
          'offSite': 1,
          'pendingRequests': 2,
          'team': true,
        },
        'tasks': {'today': 1, 'overdue': 0},
      }),
      TeamDay.fromJson({
        'workDate': '2026-12-12',
        'team': true,
        'rows': [
          _row(
            'أحمد سمير',
            'PRESENT',
            checkIn: '2026-12-12T07:55:00+02:00',
            site: 'INSIDE',
          ),
          _row(
            'محمود علي',
            'PRESENT',
            checkIn: '2026-12-12T08:40:00+02:00',
            late: 40,
            site: 'OUTSIDE',
          ),
          _row(
            'كريم حسن',
            'PRESENT',
            checkIn: '2026-12-12T08:01:00+02:00',
            missing: true,
          ),
          _row('عمر خالد', 'ABSENT'),
          _row('ياسر فتحي', 'LEAVE'),
        ],
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        locale: const Locale('ar'),
        builder: (context, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: Scaffold(
          body: MyBoardScreen(
            repository: repository,
            onOpen: (_) {},
            reviewLabel: 'خطط المشاريع',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('فريقي اليوم'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/my_board_manager_360x780.png'),
    );

    await tester.tap(find.text('غائب'));
    await tester.pumpAndSettle();
    expect(find.text('عمر خالد'), findsOneWidget);
    expect(find.text('أحمد سمير'), findsNothing);
    await tester.tap(find.text('الكل').first);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/team_day_all_360x780.png'),
    );
  });
}

class _Board extends DashboardRepository {
  _Board(this.board, [this.team])
    : super(ApiClient(dio: Dio(), cookieJar: CookieJar()));
  final MyBoard board;
  final TeamDay? team;

  @override
  Future<MyBoard> mine() async => board;

  @override
  Future<TeamDay> teamDay() async => team!;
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
