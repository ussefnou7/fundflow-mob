import 'dart:async';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/cache/last_seen_cache.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/core/widgets/monetizer_loader.dart';
import 'package:fundflow_mob/features/dashboard/data/dashboard_repository.dart';
import 'package:fundflow_mob/features/dashboard/domain/dashboard_models.dart';
import 'package:fundflow_mob/features/dashboard/presentation/dashboard_screen.dart';

void main() {
  setUpAll(_loadFonts);

  test('last-seen values are isolated by user and company', () async {
    final cache = MemoryLastSeenCache();
    cache.setScope(userId: 'user-1', companyId: 'company-1');
    await cache.write('dashboard', {'value': 1});

    cache.setScope(userId: 'user-1', companyId: 'company-2');
    expect(await cache.read('dashboard'), isNull);

    cache.setScope(userId: 'user-2', companyId: 'company-1');
    expect(await cache.read('dashboard'), isNull);

    cache.setScope(userId: 'user-1', companyId: 'company-1');
    expect((await cache.read('dashboard'))?.data, {'value': 1});
  });

  testWidgets('cached dashboard is visible while refresh remains in flight', (
    tester,
  ) async {
    await _setPhone(tester);
    final repository = _CachedDashboardRepository();
    await tester.pumpWidget(
      _app(DashboardScreen(repository: repository, onOpen: (_) {})),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.textContaining('آخر بيانات محفوظة'), findsOneWidget);
    expect(find.text('لوحة المتابعة'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/phase1_cached_dashboard_390x844.png'),
    );
  });

  testWidgets('first load uses content-shaped skeletons', (tester) async {
    await _setPhone(tester);
    final repository = _PendingDashboardRepository();
    await tester.pumpWidget(
      _app(DashboardScreen(repository: repository, onOpen: (_) {})),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(MonetizerLoader), findsNothing);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/phase1_skeleton_390x844.png'),
    );
  });
}

Widget _app(Widget child) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: AppTheme.light(),
  locale: const Locale('ar'),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: child),
  ),
);

Future<void> _setPhone(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

FollowUpBoard _board() => FollowUpBoard.fromJson({
  'today': '2026-11-27',
  'inbox': [
    {'kind': 'APPROVALS', 'count': 3},
    {'kind': 'TREASURY', 'count': 2},
  ],
  'alerts': <Object>[],
});

class _CachedDashboardRepository extends DashboardRepository {
  _CachedDashboardRepository()
    : super(ApiClient(dio: Dio(), cookieJar: CookieJar()));

  final Completer<FollowUpBoard> _fresh = Completer();

  @override
  Future<FollowUpBoard> load() => _fresh.future;

  @override
  Future<(FollowUpBoard, DateTime)?> cached() async =>
      (_board(), DateTime(2026, 11, 27, 9, 35));
}

class _PendingDashboardRepository extends DashboardRepository {
  _PendingDashboardRepository()
    : super(ApiClient(dio: Dio(), cookieJar: CookieJar()));

  final Completer<FollowUpBoard> _fresh = Completer();

  @override
  Future<FollowUpBoard> load() => _fresh.future;

  @override
  Future<(FollowUpBoard, DateTime)?> cached() async => null;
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
