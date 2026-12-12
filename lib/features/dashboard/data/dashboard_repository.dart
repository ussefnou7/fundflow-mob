import 'dart:async';

import '../../../core/cache/last_seen_cache.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../domain/dashboard_models.dart';

class DashboardRepository {
  DashboardRepository(this._client, {LastSeenCache? cache}) : _cache = cache;
  final ApiClient _client;
  final LastSeenCache? _cache;

  Future<FollowUpBoard> load() async {
    final json = requireMap(await _client.get('/dashboard'));
    unawaited(_cache?.write('dashboard', json));
    return FollowUpBoard.fromJson(json);
  }

  /// The employee's own board; always fresh, never cached.
  Future<MyBoard> mine() async =>
      MyBoard.fromJson(requireMap(await _client.get('/dashboard/me')));

  /// حضور اليوم by name; always fresh.
  Future<TeamDay> teamDay() async => TeamDay.fromJson(
    requireMap(await _client.get('/hr/attendance/team-day')),
  );

  Future<(FollowUpBoard, DateTime)?> cached() async {
    final cached = await _cache?.read('dashboard');
    if (cached?.data case final Map data) {
      return (
        FollowUpBoard.fromJson(Map<String, dynamic>.from(data)),
        cached!.savedAt,
      );
    }
    return null;
  }
}
