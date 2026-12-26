import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/app_value.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_filter.dart';
import '../../../core/widgets/app_pagination.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_stat_card.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_toast.dart';
import '../application/punch_sensors.dart';
import '../data/hr_repository.dart';
import '../domain/hr_models.dart';
import 'attendance_punch_screen.dart';
import 'hr_approvals_screen.dart';
import 'hr_request_form.dart';
import 'hr_widgets.dart';

enum _LogTab { mine, team, approvals }

/// «الحضور»: the employee's days for one month; for a manager, the
/// team's days and «موافقات الحضور» in their own tabs.
class AttendanceLogScreen extends StatefulWidget {
  const AttendanceLogScreen({
    super.key,
    required this.repository,
    this.sensors,
    this.showTeam = false,
    this.companyWide = false,
    this.showApprovals = false,
    this.onApprovalsChanged,
  });

  final HrRepository repository;
  final PunchSensors? sensors;

  final bool showTeam;
  final bool companyWide;
  final bool showApprovals;
  final VoidCallback? onApprovalsChanged;

  @override
  State<AttendanceLogScreen> createState() => _AttendanceLogScreenState();
}

class _AttendanceLogScreenState extends State<AttendanceLogScreen> {
  /// Opens on the server's month, known after the first answer.
  DateTime? _month;
  DateTime? _now;
  List<HrTimesheetDay> _days = const [];
  List<HrTimesheetDay> _teamDays = const [];

  /// The month's extra and short hours as the server adds them up; null when
  /// not loaded or not available.
  HrHoursBalance? _balance;
  bool _loaded = false;
  bool _loading = true;
  Object? _error;
  _LogTab _tab = _LogTab.mine;
  int _teamPage = 0;
  int _teamPageSize = 20;
  int _waiting = 0;

  /// Renewed on every refresh so the approvals tab loads again too.
  int _refreshes = 0;

  /// The punch screen, opened in place of the log (a page in the shell).
  bool _punchOpen = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Loads the month's days, the team's when shown, and the month's hours
  /// balance, which never blocks the rest when it fails.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final now = _now = await widget.repository.serverNow();
      final month = _month ??= DateTime(now.year, now.month);
      final end = DateTime(month.year, month.month + 1, 0);
      final balance = widget.repository
          .hoursBalance(from: month, to: end)
          .then<HrHoursBalance?>((value) => value)
          .catchError((Object _) => null);
      final results = await Future.wait([
        widget.repository.timesheet(from: month, to: end),
        if (widget.showTeam)
          widget.repository.teamTimesheet(
            from: month,
            to: end,
            companyWide: widget.companyWide,
          ),
      ]);
      final monthBalance = await balance;
      if (!mounted) return;
      setState(() {
        _loaded = true;
        _balance = monthBalance;
        _days = results.first..sort((a, b) => b.workDate.compareTo(a.workDate));
        _teamDays = widget.showTeam
            ? (results.last..sort((a, b) {
                final byDate = b.workDate.compareTo(a.workDate);
                return byDate != 0
                    ? byDate
                    : (a.employee?.name ?? '').compareTo(
                        b.employee?.name ?? '',
                      );
              }))
            : const [];
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async {
    setState(() => _refreshes++);
    await _load();
  }

  void _setMonth(DateTime month) {
    setState(() {
      _month = month;
      _teamPage = 0;
    });
    _load();
  }

  String _monthLabel(DateTime month) =>
      '${hrMonths[month.month - 1]} ${month.year}';

  bool get _currentMonth {
    final (month, now) = (_month, _now);
    return month == null ||
        now == null ||
        (month.year == now.year && month.month == now.month);
  }

  /// The month (the last twelve, on the server's calendar) and the team's
  /// rows per page.
  Future<void> _openFilters() async {
    final now = _now;
    final month = _month;
    if (now == null || month == null) return;
    final months = [
      for (var i = 0; i < 12; i++) DateTime(now.year, now.month - i),
    ];
    final result = await showAppFilterSheet<(DateTime, int)>(
      context: context,
      subtitle: 'الحضور',
      initial: (month, _teamPageSize),
      empty: (months.first, _teamPageSize),
      isActive: (draft) => draft.$1 != months.first,
      fields: (context, draft, update) => AppFilterGrid(
        children: [
          AppSelect<DateTime>(
            compact: true,
            label: 'الشهر',
            value: draft.$1,
            options: [
              for (final option in months)
                AppSelectOption(value: option, label: _monthLabel(option)),
            ],
            onChanged: (value) => update((value ?? draft.$1, draft.$2)),
          ),
          if (widget.showTeam)
            appPageSizeField(
              value: draft.$2,
              onChanged: (size) => update((draft.$1, size)),
            ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    _teamPageSize = result.$2;
    if (result.$1 != month) {
      _setMonth(result.$1);
    } else {
      setState(() => _teamPage = 0);
    }
  }

  Future<void> _openDay(HrTimesheetDay day) async {
    final correct = await showAppSheet<bool>(
      context,
      builder: (context) => _DaySheet(day: day, repository: widget.repository),
    );
    if (correct != true || !mounted) return;
    final filed = await showHrRequestForm(
      context,
      repository: widget.repository,
      type: 'ATTENDANCE_CORRECTION',
      date: DateTime.tryParse(day.workDate),
    );
    if (filed && mounted) showAppToast(context, 'تم إرسال طلب تصحيح الحضور');
  }

  @override
  Widget build(BuildContext context) {
    final sensors = widget.sensors;
    if (_punchOpen && sensors != null) {
      return AttendancePunchScreen(
        repository: widget.repository,
        sensors: sensors,
        onBack: () {
          setState(() => _punchOpen = false);
          _load();
        },
      );
    }
    final tabs = [
      const AppTab(_LogTab.mine, 'الحضور الشخصي'),
      if (widget.showTeam) const AppTab(_LogTab.team, 'حضور الفريق'),
      if (widget.showApprovals)
        AppTab(_LogTab.approvals, 'موافقات الحضور', count: _waiting),
    ];
    final month = _month;
    return AppScreen(
      title: 'الحضور',
      actions: [
        if (sensors != null)
          AppAddButton(
            label: 'تسجيل بصمة',
            icon: LucideIcons.fingerprint,
            onPressed: () => setState(() => _punchOpen = true),
          ),
      ],
      onRefresh: _refresh,
      tabs: tabs.length < 2
          ? null
          : AppTabs<_LogTab>(
              value: _tab,
              tabs: tabs,
              onChanged: (tab) => setState(() => _tab = tab),
            ),
      body: [
        if (_tab != _LogTab.approvals) ...[
          AppFilterBar(
            onOpen: _openFilters,
            activeCount: _currentMonth ? 0 : 1,
            summary: month == null ? '' : _monthLabel(month),
            onClear: _currentMonth || _now == null
                ? null
                : () => _setMonth(DateTime(_now!.year, _now!.month)),
          ),
          const SizedBox(height: 10),
        ],
        if (_error != null && _tab != _LogTab.approvals)
          AppErrorPanel(error: _error, onRetry: _load)
        else
          switch (_tab) {
            _LogTab.mine => _mine(context),
            _LogTab.team => _team(context),
            _LogTab.approvals => HrApprovalsScreen(
              key: ValueKey('approvals-$_refreshes'),
              repository: widget.repository,
              companyWide: widget.companyWide,
              embedded: true,
              onChanged: widget.onApprovalsChanged,
              onCountChanged: (count) {
                if (mounted && count != _waiting) {
                  setState(() => _waiting = count);
                }
              },
            ),
          },
        const SizedBox(height: AppSpace.xl),
      ],
    );
  }

  Color? _rowColor(HrTimesheetDay day) => day.status == 'ABSENT'
      ? AppTokens.dangerTint
      : day.missingPunch
      ? AppTokens.warningTint
      : null;

  /// The employee's month: counts, the hours balance when there is extra or
  /// short time, and one row per day.
  Widget _mine(BuildContext context) {
    final balance = _balance;
    final present = _days
        .where(
          (d) => const {'PRESENT', 'MISSION', 'PERMISSION'}.contains(d.status),
        )
        .length;
    final absent = _days.where((d) => d.status == 'ABSENT').length;
    final late = _days.fold<int>(
      0,
      (sum, d) => sum + d.lateMinutes + d.earlyLeaveMinutes,
    );
    final overtime = _days.fold<int>(0, (sum, d) => sum + d.overtimeMinutes);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppStatGrid(
          children: [
            AppStatCard(
              label: 'أيام الحضور',
              value: AppValue.count(present),
              icon: LucideIcons.userCheck,
              figureFirst: true,
            ),
            AppStatCard(
              label: 'أيام الغياب',
              value: AppValue.count(absent),
              icon: LucideIcons.userX,
              tone: absent > 0 ? AppTone.danger : AppTone.brand,
              figureFirst: true,
            ),
            AppStatCard(
              label: 'التأخير والانصراف المبكر',
              value: AppValue.text(hrDuration(late)),
              icon: LucideIcons.clockAlert,
              tone: late > 0 ? AppTone.warning : AppTone.brand,
              figureFirst: true,
            ),
            AppStatCard(
              label: 'الوقت الإضافي',
              value: AppValue.text(hrDuration(overtime)),
              icon: LucideIcons.clockArrowUp,
              tone: overtime > 0 ? AppTone.success : AppTone.brand,
              figureFirst: true,
            ),
            if (balance != null && balance.hasHours) ...[
              AppStatCard(
                label: 'الزيادة في الشهر',
                value: AppValue.text(hrDuration(balance.extraMinutes)),
                icon: LucideIcons.trendingUp,
                tone: AppTone.success,
                figureFirst: true,
              ),
              AppStatCard(
                label: 'النقص في الشهر',
                value: AppValue.text(hrDuration(balance.shortageMinutes)),
                icon: LucideIcons.trendingDown,
                tone: balance.shortageMinutes > 0
                    ? AppTone.warning
                    : AppTone.brand,
                figureFirst: true,
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpace.sm),
        // A calendar month is the page: at most 31 rows.
        AppTableHeader(
          title: 'أيام الشهر',
          count: _loaded ? _days.length : null,
        ),
        AppDataTable<HrTimesheetDay>(
          columns: const [
            AppTableColumn('اليوم', 130),
            AppTableColumn('الحالة', 110),
            AppTableColumn('الحضور', 76),
            AppTableColumn('الانصراف', 76),
            AppTableColumn('التواجد', 76),
            AppTableColumn('ساعات العمل', 92),
            AppTableColumn('التأخير', 76),
            AppTableColumn('النقص', 76),
            AppTableColumn('الزيادة', 76),
            AppTableColumn('الإضافي', 76),
          ],
          rows: _days,
          loading: _loading,
          rowColor: _rowColor,
          onTap: _openDay,
          cells: (day) => [
            AppTableTitle(
              title: hrDayLabel(day.workDate),
              subtitle: day.shift?.name,
            ),
            dayStatusTag(day),
            _Time(day.checkIn),
            _Time(day.checkOut),
            _Minutes(day.presenceMinutes, asDuration: true),
            _Minutes(day.workedMinutes, asDuration: true),
            _Minutes(
              day.lateMinutes + day.earlyLeaveMinutes,
              color: AppTokens.warning,
            ),
            _Minutes(
              day.shortageMinutes,
              color: AppTokens.warning,
              asDuration: true,
            ),
            _Minutes(
              day.extraMinutes,
              color: AppTokens.success,
              asDuration: true,
            ),
            _Minutes(day.overtimeMinutes, color: AppTokens.success),
          ],
          empty: const AppEmptyState(
            icon: LucideIcons.calendarX2,
            title: 'لا توجد أيام مسجلة لهذا الشهر',
          ),
        ),
      ],
    );
  }

  /// The team's days, paged on the phone: presence, work and extra time.
  Widget _team(BuildContext context) {
    final people = _teamDays
        .map((day) => day.employee?.id)
        .whereType<String>()
        .toSet()
        .length;
    final visible = _teamDays
        .skip(_teamPage * _teamPageSize)
        .take(_teamPageSize)
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTableHeader(title: 'حضور الفريق', count: _loaded ? people : null),
        AppDataTable<HrTimesheetDay>(
          columns: const [
            AppTableColumn('الموظف', 150),
            AppTableColumn('اليوم', 100),
            AppTableColumn('الحالة', 104),
            AppTableColumn('الحضور', 76),
            AppTableColumn('الانصراف', 76),
            AppTableColumn('التواجد', 76),
            AppTableColumn('ساعات العمل', 92),
            AppTableColumn('الزيادة', 76),
          ],
          rows: visible,
          loading: _loading,
          rowColor: _rowColor,
          cells: (day) => [
            AppTableTitle(
              title: day.employee?.name ?? '—',
              subtitle: day.employee?.code,
            ),
            Text(hrDayLabel(day.workDate)),
            dayStatusTag(day),
            _Time(day.checkIn),
            _Time(day.checkOut),
            _Minutes(day.presenceMinutes, asDuration: true),
            _Minutes(day.workedMinutes, asDuration: true),
            _Minutes(
              day.extraMinutes,
              color: AppTokens.success,
              asDuration: true,
            ),
          ],
          empty: const AppEmptyState(
            icon: LucideIcons.users,
            title: 'لا توجد بيانات حضور للفريق',
          ),
        ),
        if (_teamDays.length > _teamPageSize) ...[
          const SizedBox(height: AppSpace.sm),
          AppPagination(
            page: _teamPage,
            size: _teamPageSize,
            total: _teamDays.length,
            onChanged: (page) => setState(() => _teamPage = page),
          ),
        ],
      ],
    );
  }
}

class _Time extends StatelessWidget {
  const _Time(this.value);
  final DateTime? value;

  @override
  Widget build(BuildContext context) => Text(
    hrClock(value),
    textDirection: TextDirection.ltr,
    style: TextStyle(
      color: value == null ? context.tokens.muted : context.tokens.ink,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}

class _Minutes extends StatelessWidget {
  const _Minutes(this.minutes, {this.color, this.asDuration = false});
  final int minutes;
  final Color? color;
  final bool asDuration;

  @override
  Widget build(BuildContext context) => Text(
    minutes == 0 ? '—' : (asDuration ? hrDuration(minutes) : '$minutes د'),
    textDirection: asDuration ? TextDirection.ltr : null,
    style: TextStyle(
      color: minutes == 0
          ? context.tokens.muted
          : (color ?? context.tokens.ink),
      fontWeight: minutes == 0 ? FontWeight.w500 : FontWeight.w800,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}

/// One day: its figures, the deductions or overtime it produced and the raw
/// punches. Pops true when the employee asks to correct it.
class _DaySheet extends StatefulWidget {
  const _DaySheet({required this.day, required this.repository});
  final HrTimesheetDay day;
  final HrRepository repository;

  @override
  State<_DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends State<_DaySheet> {
  late final Future<List<HrPunch>> _punches = () {
    final date = DateTime.tryParse(widget.day.workDate);
    return date == null
        ? Future.value(const <HrPunch>[])
        : widget.repository.punches(from: date, to: date);
  }();

  /// The day's figures, including presence, extra and short time when there
  /// are any, then its lines and raw punches.
  @override
  Widget build(BuildContext context) {
    final day = widget.day;
    final tokens = context.tokens;
    final rows = <(String, String)>[
      if (day.shift != null)
        (
          'الوردية',
          '${day.shift!.name} · ${hrTimeRange(hrClock(day.shiftStart), hrClock(day.shiftEnd))}',
        ),
      ('الحضور', hrClock(day.checkIn)),
      ('الانصراف', hrClock(day.checkOut)),
      ('الساعات المقررة', hrDuration(day.plannedMinutes)),
      if (day.presenceMinutes > 0)
        ('مدة التواجد', hrDuration(day.presenceMinutes)),
      ('ساعات العمل', hrDuration(day.workedMinutes)),
      if (day.extraMinutes > 0) ('الزيادة', hrDuration(day.extraMinutes)),
      if (day.shortageMinutes > 0) ('النقص', hrDuration(day.shortageMinutes)),
      if (day.lateMinutes > 0) ('التأخير', '${day.lateMinutes} دقيقة'),
      if (day.earlyLeaveMinutes > 0)
        ('الانصراف المبكر', '${day.earlyLeaveMinutes} دقيقة'),
      if (day.permissionMinutes > 0)
        ('الإذن', '${day.permissionMinutes} دقيقة'),
      if (day.overtimeMinutes > 0)
        (
          'الوقت الإضافي',
          '${day.overtimeMinutes} دقيقة · المعتمد ${day.approvedOvertimeMinutes}',
        ),
    ];
    return AppSheetScaffold(
      title: hrDayLabel(day.workDate),
      subtitle: day.locked ? 'يوم مغلق ضمن فترة مرتبات' : null,
      footer: day.locked
          ? null
          : AppSheetActions(
              primaryLabel: 'طلب تصحيح حضور',
              primaryIcon: LucideIcons.fingerprint,
              onPrimary: () => Navigator.pop(context, true),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: dayStatusTag(day),
          ),
          const SizedBox(height: AppSpace.sm),
          HrFacts(rows: rows, sunken: true),
          if (day.lines.isNotEmpty) ...[
            const HrSheetHeading('التأثير على المرتب'),
            for (final line in day.lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: AppNotice(
                  message: lineText(line),
                  icon: line.lineType == 'OVERTIME'
                      ? LucideIcons.clockArrowUp
                      : LucideIcons.clockAlert,
                  tone: switch (line.status) {
                    'REJECTED' => AppTone.neutral,
                    'DRAFT' => AppTone.info,
                    _ =>
                      line.lineType == 'OVERTIME'
                          ? AppTone.success
                          : AppTone.warning,
                  },
                  title: lineStatusLabel(line.status),
                ),
              ),
          ],
          const HrSheetHeading('بصمات اليوم'),
          FutureBuilder<List<HrPunch>>(
            future: _punches,
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Padding(
                  padding: EdgeInsets.all(12),
                  child: LinearProgressIndicator(minHeight: 2),
                );
              }
              final punches = snapshot.data!;
              if (punches.isEmpty) {
                return Text(
                  'لا توجد بصمات لهذا اليوم',
                  style: TextStyle(color: tokens.muted, fontSize: 13),
                );
              }
              return HrFacts(
                sunken: true,
                rows: [
                  for (final punch in punches)
                    (
                      punchTypeLabel(punch.punchType),
                      [
                        hrClock(punch.punchedAt),
                        if (punch.location != null) punch.location!.name,
                        if (punch.status == 'PENDING') 'معلّقة',
                        if (punch.status == 'REJECTED') 'مرفوضة',
                      ].join(' · '),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
