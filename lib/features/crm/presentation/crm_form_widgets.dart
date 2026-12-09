import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_date_picker.dart';
import '../../../core/widgets/app_sheet.dart';

/// A CRM form in the app's sheet frame; pops true once saved.
class CrmFormSheet extends StatelessWidget {
  const CrmFormSheet({
    super.key,
    required this.title,
    required this.subtitle,
    required this.primaryLabel,
    required this.busy,
    required this.onSave,
    required this.children,
    this.error,
  });
  final String title, subtitle, primaryLabel;
  final bool busy;
  final VoidCallback? onSave;
  final String? error;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AppSheetScaffold(
    title: title,
    subtitle: subtitle,
    closeEnabled: !busy,
    footer: AppSheetActions(
      primaryLabel: primaryLabel,
      busy: busy,
      onPrimary: onSave,
      secondaryLabel: 'إلغاء',
      onSecondary: () => Navigator.pop(context),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              error!,
              style: const TextStyle(color: AppTokens.danger),
            ),
          ),
        ...children,
      ],
    ),
  );
}

class CrmDateTimePickerFields extends StatelessWidget {
  const CrmDateTimePickerFields({
    super.key,
    required this.date,
    required this.time,
    required this.dateLabel,
    required this.timeLabel,
    required this.onDate,
    required this.onTime,
  });
  final DateTime? date;
  final TimeOfDay? time;
  final String dateLabel;
  final String timeLabel;
  final ValueChanged<DateTime> onDate;
  final ValueChanged<TimeOfDay> onTime;

  @override
  Widget build(BuildContext context) {
    String two(int part) => part.toString().padLeft(2, '0');
    final now = DateTime.now();
    return Row(
      children: [
        Expanded(
          child: AppDateField(
            label: dateLabel,
            value: date == null
                ? ''
                : '${date!.year}-${two(date!.month)}-${two(date!.day)}',
            firstDate: DateTime(now.year - 5),
            lastDate: DateTime(now.year + 10),
            onChanged: (iso) => onDate(DateTime.parse(iso)),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: AppTimeField(label: timeLabel, value: time, onChanged: onTime),
        ),
      ],
    );
  }
}

DateTime crmDateAtTime(DateTime date, TimeOfDay time) =>
    DateTime(date.year, date.month, date.day, time.hour, time.minute);
