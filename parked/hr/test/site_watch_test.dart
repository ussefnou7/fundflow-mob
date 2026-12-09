import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/features/hr/application/site_watch.dart';
import 'package:fundflow_mob/features/hr/domain/hr_models.dart';

class FakeNative implements SiteWatchNative {
  SiteWatchPermission granted = SiteWatchPermission.always;
  String? running;
  final started = <String>[];
  int stops = 0;

  @override
  Future<SiteWatchPermission> permission() async => granted;

  @override
  Future<SiteWatchPermission> requestAlways() async => granted;

  @override
  Future<bool> batteryRestricted() async => false;

  @override
  Future<void> openBatterySettings() async {}

  @override
  Future<String?> runningWatchId() async => running;

  @override
  Future<void> start({
    required String baseUrl,
    required HrSiteWatch watch,
    required String token,
  }) async {
    running = watch.id;
    started.add('${watch.id}:$token');
  }

  @override
  Future<void> stop() async {
    running = null;
    stops++;
  }
}

HrToday today({Map<String, dynamic>? watch}) => HrToday.fromJson({
  'status': 'ACTIVE',
  'dateTrx': '2026-12-06',
  'attendanceType': 'SINGLE',
  'places': const [],
  'punches': const [],
  'siteWatch': watch,
});

const open = {
  'id': 'w1',
  'open': true,
  'locationName': 'بوابة أ',
  'lat': 30.0444,
  'lng': 31.2357,
  'radiusM': 150,
  'heartbeatMin': 10,
  'stateType': 'INSIDE',
};

void main() {
  late FakeNative native;
  late List<String> tokensAsked;
  late SiteWatchCoordinator coordinator;

  setUp(() {
    native = FakeNative();
    tokensAsked = [];
    coordinator = SiteWatchCoordinator(
      native: native,
      issueToken: (id) async {
        tokensAsked.add(id);
        return 'token-${tokensAsked.length}';
      },
      baseUrl: 'https://api.example.test',
    );
  });

  test('an open watch starts once with a fresh token', () async {
    expect(await coordinator.sync(today(watch: open)), SiteWatchStatus.running);
    expect(await coordinator.sync(today(watch: open)), SiteWatchStatus.running);
    expect(native.started, ['w1:token-1']);
    expect(tokensAsked, ['w1']);
  });

  test('nothing starts without location at all times', () async {
    native.granted = SiteWatchPermission.whileInUse;
    expect(
      await coordinator.sync(today(watch: open)),
      SiteWatchStatus.needsPermission,
    );
    native.granted = SiteWatchPermission.servicesOff;
    expect(
      await coordinator.sync(today(watch: open)),
      SiteWatchStatus.servicesOff,
    );
    expect(native.started, isEmpty);
    expect(tokensAsked, isEmpty);
  });

  test('the punch-out stops a running watch', () async {
    await coordinator.sync(today(watch: open));
    expect(await coordinator.sync(today()), SiteWatchStatus.none);
    expect(native.stops, 1);
    expect(native.running, isNull);
  });

  test('a new punch-in replaces the running watch', () async {
    native.running = 'old';
    await coordinator.sync(today(watch: open));
    expect(native.running, 'w1');
  });
}
