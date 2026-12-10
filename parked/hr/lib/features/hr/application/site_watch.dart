import 'package:flutter/services.dart';

import '../domain/hr_models.dart';

/// What the phone may do with location, as the native side reads it.
enum SiteWatchPermission {
  /// Location at all times: the watch runs with the app closed.
  always,

  /// Only while the app is open: not enough for the watch.
  whileInUse,
  denied,

  /// Location services are off for the whole phone.
  servicesOff,
}

/// The native side of the site watch (`SiteWatchPlugin` on Android and iOS).
/// It keeps running with the app closed: it watches the circle, takes one
/// reading every few minutes, reports with the watch's own token and queues
/// what it cannot send. Behind an interface so tests fake it.
abstract class SiteWatchNative {
  Future<SiteWatchPermission> permission();

  /// Asks for location at all times. On Android 11+ this opens the app's
  /// settings, where the employee picks «السماح طوال الوقت».
  Future<SiteWatchPermission> requestAlways();

  /// Whether the phone may stop the app to save battery (Android); false on iOS.
  Future<bool> batteryRestricted();

  Future<void> openBatterySettings();

  /// The watch running now, or null.
  Future<String?> runningWatchId();

  Future<void> start({
    required String baseUrl,
    required HrSiteWatch watch,
    required String token,
  });

  Future<void> stop();
}

class MethodChannelSiteWatch implements SiteWatchNative {
  const MethodChannelSiteWatch();
  static const _channel = MethodChannel('com.monetizer.app/site_watch');

  static SiteWatchPermission _permission(Object? value) => switch (value) {
    'always' => SiteWatchPermission.always,
    'whileInUse' => SiteWatchPermission.whileInUse,
    'servicesOff' => SiteWatchPermission.servicesOff,
    _ => SiteWatchPermission.denied,
  };

  @override
  Future<SiteWatchPermission> permission() async =>
      _permission(await _channel.invokeMethod<String>('permission'));

  @override
  Future<SiteWatchPermission> requestAlways() async =>
      _permission(await _channel.invokeMethod<String>('requestAlways'));

  @override
  Future<bool> batteryRestricted() async =>
      await _channel.invokeMethod<bool>('batteryRestricted') ?? false;

  @override
  Future<void> openBatterySettings() =>
      _channel.invokeMethod<void>('openBatterySettings');

  @override
  Future<String?> runningWatchId() =>
      _channel.invokeMethod<String>('runningWatchId');

  @override
  Future<void> start({
    required String baseUrl,
    required HrSiteWatch watch,
    required String token,
  }) => _channel.invokeMethod<void>('start', {
    'baseUrl': baseUrl,
    'watchId': watch.id,
    'token': token,
    'lat': watch.lat,
    'lng': watch.lng,
    'radiusM': watch.radiusM,
    'heartbeatMin': watch.heartbeatMin,
    'locationName': watch.locationName,
    'sites': siteArguments(watch),
  });

  /// The circles handed to the native side: each with its id, so the phone
  /// can report its distance from it. Empty when the server sent none; the
  /// native side then watches the single circle (`lat`, `lng`, `radiusM`).
  static List<Map<String, Object>> siteArguments(HrSiteWatch watch) => [
    for (final site in watch.sites)
      if (site.id.isNotEmpty && site.radiusM > 0)
        {
          'id': site.id,
          'name': site.name,
          'lat': site.lat,
          'lng': site.lng,
          'radiusM': site.radiusM,
        },
  ];

  @override
  Future<void> stop() => _channel.invokeMethod<void>('stop');
}

/// Where the watch stands for the employee's punch screen.
enum SiteWatchStatus {
  /// No watch today, or the company does not watch sites.
  none,

  /// Running with the app closed.
  running,

  /// A watch is open but the phone does not allow location at all times.
  needsPermission,

  /// Location services are off on the phone.
  servicesOff,
}

/// Keeps the native watch in step with the server's day: started with a
/// fresh token when a watch is open and not running here, stopped when none
/// is. Nothing is shown or asked here; the screen asks for the permission.
class SiteWatchCoordinator {
  SiteWatchCoordinator({
    required this.native,
    required this.issueToken,
    required this.baseUrl,
  });

  final SiteWatchNative native;

  /// A fresh token for the watch's background reports (`HrRepository.siteWatchToken`).
  final Future<String> Function(String watchId) issueToken;
  final String baseUrl;

  Future<SiteWatchStatus> sync(HrToday today) async {
    final watch = today.siteWatch;
    if (watch == null || !watch.open) {
      if (await native.runningWatchId() != null) await native.stop();
      return SiteWatchStatus.none;
    }
    final permission = await native.permission();
    if (permission == SiteWatchPermission.servicesOff) {
      return SiteWatchStatus.servicesOff;
    }
    if (permission != SiteWatchPermission.always) {
      return SiteWatchStatus.needsPermission;
    }
    if (await native.runningWatchId() != watch.id) {
      final token = await issueToken(watch.id);
      await native.start(baseUrl: baseUrl, watch: watch, token: token);
    }
    return SiteWatchStatus.running;
  }
}
