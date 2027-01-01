import 'dart:async';

import '../../../core/cache/last_seen_cache.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../domain/dashboard_models.dart';

class DashboardRepository {
  DashboardRepository(this._client, {LastSeenCache? cache}) : _cache = cache;
  final ApiClient _client;
  final LastSeenCache? _cache;

  /// Names boards whose totals carry a currency ID, so that a board cached
  /// before those IDs is not read and its currencies mixed in one chart.
  static const _cacheKey = 'dashboard-currency-ids';

  /// Loads the board and keeps it for the next opening's first paint.
  Future<FollowUpBoard> load() async {
    final json = requireMap(await _client.get('/dashboard'));
    unawaited(_cache?.write(_cacheKey, json));
    return FollowUpBoard.fromJson(json);
  }

  /// The employee's own board; always fresh, never cached.
  Future<MyBoard> mine() async =>
      MyBoard.fromJson(requireMap(await _client.get('/dashboard/me')));

  /// حضور اليوم by name; always fresh.
  Future<TeamDay> teamDay() async => TeamDay.fromJson(
    requireMap(await _client.get('/hr/attendance/team-day')),
  );

  /// The last board seen for this user and company with when it was saved.
  Future<(FollowUpBoard, DateTime)?> cached() async {
    final cached = await _cache?.read(_cacheKey);
    if (cached?.data case final Map data) {
      return (
        FollowUpBoard.fromJson(Map<String, dynamic>.from(data)),
        cached!.savedAt,
      );
    }
    return null;
  }
}
