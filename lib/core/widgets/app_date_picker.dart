import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_theme.dart';
import 'app_dialogs.dart';

/// System date picker shown as a floating dialog above the current screen.
/// It opens on [initialDate] (today when null), kept inside the range, and
/// offers «اليوم» under the calendar whenever today can be chosen.
Future<DateTime?> showAppDatePicker({
  required BuildContext context,
  DateTime? initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final first = DateUtils.dateOnly(firstDate);
  final last = DateUtils.dateOnly(lastDate);
  var initial = DateUtils.dateOnly(initialDate ?? today);
  if (initial.isBefore(first)) initial = first;
  if (initial.isAfter(last)) initial = last;
  final todayAllowed = !today.isBefore(first) && !today.isAfter(last);
  return showDatePicker(
    context: context,
    initialDate: initial,
    currentDate: today,
    firstDate: first,
    lastDate: last,
    builder: (context, child) {
      final theme = Theme.of(context);
      final tokens = context.tokens;
      return Theme(
        data: theme.copyWith(
          datePickerTheme: theme.datePickerTheme.copyWith(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            headerBackgroundColor: tokens.brand,
            headerForegroundColor: Colors.white,
            headerHeadlineStyle: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
            headerHelpStyle: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
            weekdayStyle: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              color: tokens.muted,
              fontWeight: FontWeight.w600,
            ),
            dayStyle: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
            yearStyle: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
          ),
        ),
        child: Center(
          child: Transform.scale(
            scale: .88,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // The calendar dialog fills whatever height it gets; holding
                // it to its own height (568) plus its insets keeps «اليوم»
                // right under it.
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 568 + 48),
                    child: child!,
                  ),
                ),
                if (todayAllowed) ...[
                  const SizedBox(height: 10),
                  Material(
                    color: Colors.white,
                    shape: const StadiumBorder(),
                    child: InkWell(
                      key: const ValueKey('date-picker-today'),
                      customBorder: const StadiumBorder(),
                      onTap: () => Navigator.of(context).pop(today),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 10,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.calendarCheck,
                              size: 18,
                              color: tokens.brand,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'اليوم',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: tokens.brand,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// The one date field: tap to pick, shows dd/mm/yyyy, keeps the ISO value
/// ("2026-12-06") the API expects.
class AppDateField extends StatelessWidget {
  const AppDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.required = false,
    this.firstDate,
    this.lastDate,
    this.errorText,
    this.onClear,
  });

  final String label;

  /// ISO date, or empty when none is chosen.
  final String value;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final bool required;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final String? errorText;

  /// Shows a clear button while a date is chosen (optional dates only).
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final date = DateTime.tryParse(value);
    String two(int part) => part.toString().padLeft(2, '0');
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: !enabled
          ? null
          : () async {
              // An empty field opens on today, never on the range's end.
              final picked = await showAppDatePicker(
                context: context,
                initialDate: date,
                firstDate: firstDate ?? DateTime(2020),
                lastDate: lastDate ?? DateTime.now(),
              );
              if (picked != null) {
                onChanged(
                  '${picked.year}-${two(picked.month)}-${two(picked.day)}',
                );
              }
            },
      child: InputDecorator(
        isEmpty: date == null && value.isEmpty,
        decoration: InputDecoration(
          labelText: required ? '$label *' : label,
          enabled: enabled,
          errorText: errorText,
          suffixIcon: onClear != null && value.isNotEmpty && enabled
              ? IconButton(
                  tooltip: 'مسح التاريخ',
                  onPressed: onClear,
                  icon: const Icon(LucideIcons.x, size: 16),
                )
              : const Icon(LucideIcons.calendarDays, size: 18),
        ),
        child: Text(
          date == null
              ? value
              : '${two(date.day)}/${two(date.month)}/${date.year}',
          style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
        ),
      ),
    );
  }
}

/// The time twin of [AppDateField]: same frame, opens the app's time picker.
class AppTimeField extends StatelessWidget {
  const AppTimeField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.required = false,
    this.errorText,
    this.initialTime,
  });

  final String label;
  final TimeOfDay? value;
  final ValueChanged<TimeOfDay> onChanged;
  final bool enabled;
  final bool required;
  final String? errorText;

  /// Where an empty field's picker opens; the phone's time when null (a
  /// screen that keeps the server's time passes it here).
  final TimeOfDay? initialTime;

  @override
  Widget build(BuildContext context) {
    final time = value;
    String two(int part) => part.toString().padLeft(2, '0');
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: !enabled
          ? null
          : () async {
              final picked = await showAppTimePicker(
                context: context,
                initialTime: time ?? initialTime ?? TimeOfDay.now(),
              );
              if (picked != null) onChanged(picked);
            },
      child: InputDecorator(
        isEmpty: time == null,
        decoration: InputDecoration(
          labelText: required ? '$label *' : label,
          enabled: enabled,
          errorText: errorText,
          suffixIcon: const Icon(LucideIcons.clock3, size: 18),
        ),
        child: Text(
          time == null ? '' : '${two(time.hour)}:${two(time.minute)}',
          textDirection: TextDirection.ltr,
          style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
        ),
      ),
    );
  }
}
