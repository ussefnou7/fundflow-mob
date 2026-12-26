import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_table.dart';
import '../domain/hr_models.dart';
import '../../../core/format/app_time.dart';

const _weekdays = [
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
  'السبت',
  'الأحد',
];

const hrMonths = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

String hrWeekday(DateTime day) => _weekdays[day.weekday - 1];

String two(int value) => value.toString().padLeft(2, '0');

String hrClock(DateTime? value) => appTime(value);

String hrDate(String iso) {
  final day = DateTime.tryParse(iso);
  if (day == null) return iso;
  return '${two(day.day)}/${two(day.month)}/${day.year}';
}

String hrDayLabel(String iso) {
  final day = DateTime.tryParse(iso);
  if (day == null) return iso;
  return '${hrWeekday(day)} ${two(day.day)}/${two(day.month)}';
}

/// «08:30:00» from the API → «8:30 ص».
String hrTime(String? value) {
  if (value == null || value.length < 5) return value ?? '—';
  final hour = int.tryParse(value.substring(0, 2));
  final minute = int.tryParse(value.substring(3, 5));
  if (hour == null || minute == null) return value.substring(0, 5);
  return appClock(hour, minute);
}

/// A from–to range of times or dates, isolated left-to-right so Arabic text
/// around it cannot flip it into «16:00 – 08:00».
String hrRange(String from, String to) => '\u2066$from – $to\u2069';

/// A from–to range of times: «8:00 ص – 4:00 م», kept right to left so the
/// ص and م stay with their own times.
String hrTimeRange(String from, String to) => '\u2067$from – $to\u2069';

/// Minutes as hours and minutes: 95 → «1:35».
String hrDuration(int minutes) => '${minutes ~/ 60}:${two(minutes % 60)}';

/// The Arabic name of an HR request type; an unknown type shows as sent.
String requestTypeLabel(String type) => switch (type) {
  'LEAVE' => 'إجازة',
  'PERMISSION' => 'إذن',
  'MISSION' => 'مأمورية',
  'ATTENDANCE_CORRECTION' => 'تصحيح حضور',
  'OVERTIME' => 'ساعات إضافية',
  _ => type,
};

/// The icon of an HR request type, with a plain document for unknown ones.
IconData requestTypeIcon(String type) => switch (type) {
  'LEAVE' => LucideIcons.palmtree,
  'PERMISSION' => LucideIcons.clock,
  'MISSION' => LucideIcons.briefcase,
  'ATTENDANCE_CORRECTION' => LucideIcons.fingerprint,
  'OVERTIME' => LucideIcons.clockArrowUp,
  _ => LucideIcons.fileText,
};

String requestStatusLabel(String status) => switch (status) {
  'APPROVED' => 'مقبول',
  'REJECTED' => 'مرفوض',
  'CANCELLED' => 'ملغى',
  _ => 'قيد المراجعة',
};

AppTag requestStatusTag(String status) => switch (status) {
  'APPROVED' => const AppTag(
    'مقبول',
    tone: AppTone.success,
    icon: LucideIcons.check,
  ),
  'REJECTED' => const AppTag(
    'مرفوض',
    tone: AppTone.danger,
    icon: LucideIcons.x,
  ),
  'CANCELLED' => const AppTag('ملغى', icon: LucideIcons.ban),
  _ => const AppTag(
    'قيد المراجعة',
    tone: AppTone.warning,
    icon: LucideIcons.clock,
  ),
};

AppTag dayStatusTag(HrTimesheetDay day) {
  if (day.missingPunch) {
    return const AppTag('بصمة ناقصة', tone: AppTone.warning);
  }
  return switch (day.status) {
    'PRESENT' => const AppTag('حضور', tone: AppTone.success),
    'ABSENT' => const AppTag('غياب', tone: AppTone.danger),
    'LEAVE' => const AppTag('إجازة', tone: AppTone.info),
    'PERMISSION' => const AppTag('إذن', tone: AppTone.info),
    'MISSION' => const AppTag('مأمورية', tone: AppTone.info),
    'HOLIDAY' => const AppTag('عطلة رسمية'),
    'REST_DAY' => const AppTag('راحة'),
    _ => AppTag(day.status),
  };
}

String lineTypeLabel(String type) => switch (type) {
  'LATE' => 'تأخير',
  'EARLY_LEAVE' => 'انصراف مبكر',
  'ABSENCE' => 'غياب',
  'MISSING_PUNCH' => 'بصمة ناقصة',
  'OVERTIME' => 'وقت إضافي',
  _ => type,
};

/// «وقت إضافي · 90 دقيقة · المرة 2».
String lineText(HrTimesheetLine line) => [
  lineTypeLabel(line.lineType),
  if (line.minutes != null) '${line.minutes} دقيقة',
  if (line.occurrence != null) 'المرة ${line.occurrence}',
].join(' · ');

String punchTypeLabel(String type) => type == 'IN' ? 'حضور' : 'انصراف';

String lineStatusLabel(String status) => switch (status) {
  'APPLIED' => 'مطبّق',
  'DRAFT' => 'بانتظار الموافقة',
  'REJECTED' => 'مرفوض',
  _ => status,
};

/// What the server noted about a punch; informational, never a block.
String trustFlagLabel(String flag) => switch (flag) {
  'OTHER_DEVICE' => 'من جهاز آخر',
  'NO_LOCATION' => 'بدون موقع',
  'OUT_OF_RANGE' => 'خارج النطاق',
  'LOW_ACCURACY' => 'دقة موقع ضعيفة',
  'MOCK_LOCATION' => 'موقع غير حقيقي',
  'BIOMETRIC_FAILED' => 'لم يتم التحقق بالبصمة',
  'OUTSIDE_WINDOW' => 'خارج مواعيد الوردية',
  'CLOCK_SKEW' => 'ساعة الجهاز غير مضبوطة',
  'SELFIE_MISSING' => 'بدون صورة',
  'LIVENESS_FAILED' => 'لم يكتمل التحقق الحي',
  'NO_FACE' => 'لا يظهر وجه في الصورة',
  'NO_FACE_TEMPLATE' => 'الوجه غير مسجّل',
  'FACE_MISMATCH' => 'الوجه غير مطابق',
  'FACE_UNCHECKED' => 'لم تُطابق الصورة',
  _ => flag,
};

String attendanceTypeLabel(String type) => switch (type) {
  'SINGLE' => 'موقع محدد',
  'MULTI' => 'مجموعة مواقع',
  'FREE' => 'من أي مكان',
  _ => type,
};

String contractTypeLabel(String type) => switch (type) {
  'PERMANENT' => 'دائم',
  'FIXED_TERM' => 'محدد المدة',
  'PART_TIME' => 'دوام جزئي',
  'DAILY' => 'يومية',
  _ => type,
};

String employeeStatusLabel(String status) => switch (status) {
  'ACTIVE' => 'على رأس العمل',
  'SUSPENDED' => 'موقوف',
  'TERMINATED' => 'منتهي الخدمة',
  _ => status,
};

/// A record's facts, label beside value, one per row: a day, a request, a
/// section of the employee's file. [sunken] for inside a sheet.
class HrFacts extends StatelessWidget {
  const HrFacts({super.key, required this.rows, this.sunken = false});
  final List<(String, String)> rows;
  final bool sunken;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
      decoration: BoxDecoration(
        color: sunken ? tokens.sunken : Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: tokens.line),
      ),
      child: Column(
        children: [
          for (final (i, (label, value)) in rows.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                border: i == 0
                    ? null
                    : Border(top: BorderSide(color: tokens.line)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: context.text.caption),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Text(
                      value,
                      textAlign: TextAlign.left,
                      style: context.text.label.copyWith(color: tokens.ink),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A small heading over a block inside a sheet.
class HrSheetHeading extends StatelessWidget {
  const HrSheetHeading(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpace.md, bottom: AppSpace.xs),
    child: Text(text, style: context.text.label),
  );
}
