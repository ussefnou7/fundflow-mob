import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/app_time.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_table.dart';
import '../data/dashboard_repository.dart';
import '../domain/dashboard_models.dart';

/// What a figure on the board counts, and the list it opens.
enum TeamFilter { all, present, absent, late, leave, offSite, held }

const _labels = {
  TeamFilter.all: 'الكل',
  TeamFilter.present: 'حاضر',
  TeamFilter.absent: 'غائب',
  TeamFilter.late: 'متأخر',
  TeamFilter.leave: 'إجازة',
  TeamFilter.offSite: 'خارج الموقع',
  TeamFilter.held: 'بصمة معلّقة',
};

bool _keeps(TeamFilter filter, TeamDayRow r) => switch (filter) {
  TeamFilter.all => true,
  TeamFilter.present => r.status == 'PRESENT' || r.status == 'PERMISSION',
  TeamFilter.absent => r.status == 'ABSENT',
  TeamFilter.late => r.lateMinutes > 0,
  TeamFilter.leave => r.status == 'LEAVE' || r.status == 'MISSION',
  TeamFilter.offSite => r.away,
  TeamFilter.held => r.heldPunches > 0,
};

const _site = {
  'INSIDE': 'داخل الموقع',
  'OUTSIDE': 'خارج الموقع',
  'LOCATION_OFF': 'الموقع مغلق',
  'NO_CONTACT': 'انقطع الاتصال',
};

AppTag _status(String status) => switch (status) {
  'PRESENT' => const AppTag('حاضر', tone: AppTone.success),
  'ABSENT' => const AppTag('غائب', tone: AppTone.danger),
  'LEAVE' => const AppTag('إجازة', tone: AppTone.info),
  'PERMISSION' => const AppTag('إذن', tone: AppTone.info),
  'MISSION' => const AppTag('مأمورية', tone: AppTone.info),
  'HOLIDAY' => const AppTag('عطلة رسمية'),
  'REST_DAY' => const AppTag('راحة'),
  _ => AppTag(status),
};

/// حضور اليوم by name: the company for an attendance reviewer, the manager's
/// direct reports otherwise. Opened from a figure on the board, already
/// filtered to what that figure counts.
class TeamDayScreen extends StatefulWidget {
  const TeamDayScreen({
    super.key,
    required this.repository,
    this.initial = TeamFilter.all,
  });
  final DashboardRepository repository;
  final TeamFilter initial;

  @override
  State<TeamDayScreen> createState() => _TeamDayScreenState();
}

class _TeamDayScreenState extends State<TeamDayScreen> {
  TeamDay? _day;
  Object? _error;
  late TeamFilter _filter = widget.initial;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final day = await widget.repository.teamDay();
      if (mounted) {
        setState(() {
          _day = day;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _day?.rows ?? const <TeamDayRow>[];
    final rows = all.where((r) => _keeps(_filter, r)).toList();
    return AppDetailScaffold(
      title: 'حضور اليوم',
      subtitle: _day == null
          ? null
          : _day!.team
          ? 'فريقك المباشر'
          : 'كل موظفي الشركة',
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(AppSpace.md),
          children: [
            AppTabs<TeamFilter>(
              value: _filter,
              tabs: [
                for (final f in TeamFilter.values)
                  AppTab(
                    f,
                    _labels[f]!,
                    count: all.where((r) => _keeps(f, r)).length,
                  ),
              ],
              onChanged: (f) => setState(() => _filter = f),
            ),
            const SizedBox(height: AppSpace.md),
            if (_day == null && _error != null)
              AppErrorPanel(error: _error, onRetry: _load)
            else
              AppDataTable<TeamDayRow>(
                loading: _day == null,
                rows: rows,
                empty: const AppEmptyState(
                  icon: LucideIcons.users,
                  title: 'لا يوجد أحد في هذه القائمة',
                ),
                columns: const [
                  AppTableColumn('الموظف', 150),
                  AppTableColumn('الحالة', 104),
                  AppTableColumn('الحضور', 76),
                  AppTableColumn('الانصراف', 76),
                  AppTableColumn('الموقع', 120),
                ],
                cells: (r) => [
                  AppTableTitle(title: r.name, subtitle: r.code),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _tag(r),
                  ),
                  Text(appTime(r.checkIn), maxLines: 1),
                  Text(appTime(r.checkOut), maxLines: 1),
                  r.siteState == null
                      ? const Text('—')
                      : Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: AppTag(
                            _site[r.siteState] ?? r.siteState!,
                            tone: r.away ? AppTone.danger : AppTone.success,
                          ),
                        ),
                ],
              ),
            const SizedBox(height: AppSpace.xl),
          ],
        ),
      ),
    );
  }

  /// What most needs the manager's eye: a missing punch, lateness, a held
  /// punch, else the day's status.
  static AppTag _tag(TeamDayRow r) {
    if (r.missingPunch) {
      return const AppTag('بصمة ناقصة', tone: AppTone.warning);
    }
    if (r.lateMinutes > 0 && r.status == 'PRESENT') {
      return AppTag('متأخر ${r.lateMinutes} د', tone: AppTone.warning);
    }
    if (r.heldPunches > 0) {
      return const AppTag('معلّقة', tone: AppTone.warning);
    }
    return _status(r.status);
  }
}
