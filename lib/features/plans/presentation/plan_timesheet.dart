import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_table.dart';
import '../domain/plan_models.dart';
import 'plan_form.dart';

const _dayWidth = 30.0;
const _rowHeight = 54.0;
const _headerHeight = 44.0;
const _labelWidth = 128.0;
const _weekdays = ['اثن', 'ثلا', 'أرب', 'خمي', 'جمع', 'سبت', 'أحد'];

/// The plan's timesheet, as on the web: one column per real day, one row
/// per group, a bar for its dates filled to its progress. The group names
/// stay fixed at the start while the days scroll; dates run left to right.
class PlanTimesheet extends StatefulWidget {
  const PlanTimesheet({super.key, required this.details});

  final PlanDetails details;

  @override
  State<PlanTimesheet> createState() => _PlanTimesheetState();
}

class _PlanTimesheetState extends State<PlanTimesheet> {
  ScrollController? _days;

  @override
  void dispose() {
    _days?.dispose();
    super.dispose();
  }

  static DateTime _date(String iso) {
    final value = DateTime.parse(iso);
    return DateTime.utc(value.year, value.month, value.day);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final plan = widget.details.plan;
    final sections = widget.details.sections;
    if (sections.isEmpty) {
      return const AppEmptyState(
        icon: LucideIcons.calendarRange,
        title: 'لا توجد مجموعات لعرضها في الـ Timesheet',
        message: 'أضف مجموعات الأعمال أولًا لتظهر مددها هنا.',
      );
    }
    final start = _date(plan.start);
    final end = _date(plan.end);
    final count = end.difference(start).inDays + 1;
    final days = [
      for (var i = 0; i < (count < 1 ? 1 : count); i++)
        start.add(Duration(days: i)),
    ];
    // Only the today marker depends on it, so the phone's date is enough.
    final now = clock.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final todayOffset = today.isBefore(start) || today.isAfter(end)
        ? null
        : today.difference(start).inDays;
    final width = days.length * _dayWidth;
    // Opens on today, with two days before it for context.
    _days ??= ScrollController(
      initialScrollOffset: todayOffset == null
          ? 0
          : ((todayOffset - 2) * _dayWidth).clamp(0, double.infinity),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(LucideIcons.calendarRange, size: 17, color: tokens.brand),
            const SizedBox(width: 6),
            Expanded(
              child: Text('Timesheet المشروع', style: context.text.section),
            ),
            Text('${days.length} يوم', style: context.text.caption),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          'كل عمود يوم فعلي، والشريط يوضح مدة المجموعة ونسبة إنجازها.',
          style: context.text.caption,
        ),
        const SizedBox(height: AppSpace.sm),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: tokens.line),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Group names stay put at the start.
              SizedBox(
                width: _labelWidth,
                child: Column(
                  children: [
                    Container(
                      height: _headerHeight,
                      alignment: AlignmentDirectional.centerStart,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      color: tokens.sunken,
                      child: Text(
                        'المجموعة والمقاول',
                        style: context.text.caption,
                      ),
                    ),
                    for (final section in sections)
                      Container(
                        height: _rowHeight,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          border: Border(top: BorderSide(color: tokens.line)),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              section.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.label.copyWith(
                                color: tokens.ink,
                                fontSize: 12.5,
                              ),
                            ),
                            Text(
                              '${_contractor(section)} · ${section.metrics.progress}%',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.caption.copyWith(
                                fontSize: 10.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              Container(width: 1, color: tokens.line),
              // The days scroll sideways, left to right like a calendar.
              Expanded(
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: SingleChildScrollView(
                    key: const ValueKey('plan-timesheet-days'),
                    controller: _days,
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: width,
                      height: _headerHeight + sections.length * _rowHeight,
                      child: Stack(
                        children: [
                          for (final (i, date) in days.indexed)
                            if (date.weekday == DateTime.friday ||
                                date.weekday == DateTime.saturday)
                              Positioned(
                                left: i * _dayWidth,
                                top: 0,
                                bottom: 0,
                                width: _dayWidth,
                                child: ColoredBox(color: tokens.sunken),
                              ),
                          Positioned(
                            left: 0,
                            right: 0,
                            top: 0,
                            height: _headerHeight,
                            child: Row(
                              children: [
                                for (final date in days)
                                  SizedBox(
                                    width: _dayWidth,
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          _weekdays[date.weekday - 1],
                                          style: context.text.caption.copyWith(
                                            fontSize: 9,
                                          ),
                                        ),
                                        Text(
                                          '${date.day}/${date.month}',
                                          style: context.text.caption.copyWith(
                                            fontSize: 9.5,
                                            color: tokens.ink,
                                            fontWeight: FontWeight.w700,
                                            fontFeatures: AppTypography.tabular,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          for (final (row, section) in sections.indexed)
                            _bar(
                              context,
                              section,
                              row: row,
                              start: start,
                              today: today,
                            ),
                          if (todayOffset != null)
                            Positioned(
                              left: (todayOffset + .5) * _dayWidth - 1,
                              top: 0,
                              bottom: 0,
                              width: 2,
                              child: const ColoredBox(color: AppTokens.danger),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.xs),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            _Legend(color: tokens.brand, label: 'الجزء المنجز'),
            _Legend(color: tokens.washStrong, label: 'المدة المتبقية'),
            _Legend(color: tokens.sunken, label: 'الجمعة والسبت'),
            if (todayOffset != null)
              const _Legend(color: AppTokens.danger, label: 'تاريخ اليوم'),
          ],
        ),
      ],
    );
  }

  Widget _bar(
    BuildContext context,
    PlanSection section, {
    required int row,
    required DateTime start,
    required DateTime today,
  }) {
    final tokens = context.tokens;
    final from = _date(section.start);
    final to = _date(section.end);
    final offset = from.difference(start).inDays.clamp(0, 100000);
    final length = (to.difference(from).inDays + 1).clamp(1, 100000);
    final progress = (section.metrics.progress.toDouble() / 100).clamp(
      0.0,
      1.0,
    );
    final color = progress >= 1
        ? AppTokens.success
        : to.isBefore(today)
        ? AppTokens.danger
        : progress < .5
        ? AppTokens.warning
        : tokens.brand;
    final top = _headerHeight + row * _rowHeight;
    return Positioned(
      left: offset * _dayWidth + 3,
      top: top + 14,
      width: length * _dayWidth - 6,
      height: _rowHeight - 28,
      child: Tooltip(
        message:
            '${section.title}: ${displayPlanDate(section.start)} — ${displayPlanDate(section.end)} · ${section.metrics.progress}%',
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: Stack(
            children: [
              Positioned.fill(
                child: ColoredBox(color: color.withValues(alpha: .18)),
              ),
              FractionallySizedBox(
                widthFactor: progress,
                heightFactor: 1,
                child: ColoredBox(color: color),
              ),
              Center(
                child: Text(
                  '${section.metrics.progress}%',
                  style: context.text.caption.copyWith(
                    fontSize: 10,
                    color: progress >= .5 ? Colors.white : tokens.ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _contractor(PlanSection section) {
    if (section.contractor != null) return section.contractor!;
    final names = {
      for (final item in section.items)
        if (!item.cancelled && item.contractor != null) item.contractor!,
    };
    if (names.length > 1) return 'مقاولون مختلفون';
    return names.firstOrNull ?? 'غير مسند';
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: context.tokens.line),
        ),
      ),
      const SizedBox(width: 5),
      Text(label, style: context.text.caption),
    ],
  );
}
