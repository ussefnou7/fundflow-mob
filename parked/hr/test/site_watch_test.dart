import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/features/hr/application/site_watch.dart';
import 'package:fundflow_mob/features/hr/domain/hr_models.dart';

class FakeNative implements SiteWatchNative {
  SiteWatchPermission granted = SiteWatchPermission.always;
  String? running;
  final started = <String>[];
  final watches = <HrSiteWatch>[];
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
    watches.add(watch);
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

/// A watch on a location set: the punch site first, then another open site.
const onSet = {
  ...open,
  'sites': [
    {
      'id': 'loc-a',
      'name': 'بوابة أ',
      'lat': 30.0444,
      'lng': 31.2357,
      'radiusM': 150,
    },
    {
      'id': 'loc-b',
      'name': 'المخزن',
      'lat': '30.0500',
      'lng': '31.2400',
      'radiusM': 300,
    },
  ],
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

  test('the watch reads every site of the location set', () {
    final watch = HrSiteWatch.fromJson(onSet);
    expect(watch.sites.map((site) => site.id), ['loc-a', 'loc-b']);
    expect(watch.sites.last.name, 'المخزن');
    expect(watch.sites.last.lat, 30.05);
    expect(watch.sites.last.lng, 31.24);
    expect(watch.sites.last.radiusM, 300);
  });

  test('a watch from an older server has no sites', () {
    final watch = HrSiteWatch.fromJson(open);
    expect(watch.sites, isEmpty);
    expect(MethodChannelSiteWatch.siteArguments(watch), isEmpty);
  });

  test('the native side gets each site with its id and radius', () {
    final watch = HrSiteWatch.fromJson({
      ...onSet,
      'sites': [
        ...onSet['sites'] as List,
        {'id': 'loc-c', 'name': 'بلا نطاق', 'lat': 30, 'lng': 31, 'radiusM': 0},
      ],
    });
    expect(MethodChannelSiteWatch.siteArguments(watch), [
      {
        'id': 'loc-a',
        'name': 'بوابة أ',
        'lat': 30.0444,
        'lng': 31.2357,
        'radiusM': 150,
      },
      {
        'id': 'loc-b',
        'name': 'المخزن',
        'lat': 30.05,
        'lng': 31.24,
        'radiusM': 300,
      },
    ]);
  });

  test('the coordinator hands the native side the whole set', () async {
    expect(
      await coordinator.sync(today(watch: onSet)),
      SiteWatchStatus.running,
    );
    expect(native.watches.single.sites.map((site) => site.id), [
      'loc-a',
      'loc-b',
    ]);
  });

  test('start sends the sites over the channel', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('com.monetizer.app/site_watch');
    final calls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await const MethodChannelSiteWatch().start(
      baseUrl: 'https://api.example.test',
      watch: HrSiteWatch.fromJson(onSet),
      token: 't',
    );
    final args = Map<String, dynamic>.from(calls.single.arguments as Map);
    expect(calls.single.method, 'start');
    expect(args['radiusM'], 150);
    expect((args['sites'] as List).map((site) => (site as Map)['id']), [
      'loc-a',
      'loc-b',
    ]);
  });

  test('a new punch-in replaces the running watch', () async {
    native.running = 'old';
    await coordinator.sync(today(watch: open));
    expect(native.running, 'w1');
  });
}
