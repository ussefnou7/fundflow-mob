import 'package:flutter/material.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/server_clock.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_screen.dart';
import '../data/meetings_repository.dart';
import '../../crm/domain/crm_models.dart';
import '../domain/meeting_models.dart';
import 'meetings_section.dart';

class MeetingsScreen extends StatefulWidget {
  const MeetingsScreen({super.key, required this.repository});
  final MeetingsRepository repository;
  @override
  State<MeetingsScreen> createState() => _MeetingsScreenState();
}

class _MeetingsScreenState extends State<MeetingsScreen> {
  List<Meeting>? _items;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await widget.repository.mine();
      if (mounted) {
        setState(() {
          _items = items;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _items ?? const <Meeting>[];
    return AppScreen(
      title: 'الاجتماعات',
      subtitle: '${rows.length} اجتماع',
      onRefresh: _load,
      body: [
        if (_error != null)
          AppErrorPanel(error: _error, onRetry: _load)
        else
          AppDataTable<Meeting>(
            loading: _items == null,
            rows: rows,
            onTap: (meeting) => showMeetingDetail(context, meeting),
            columns: const [
              AppTableColumn('الموعد', 150),
              AppTableColumn('العنوان', 180),
              AppTableColumn('السجل', 150),
              AppTableColumn('الحالة', 110),
              AppTableColumn('المكان/الرابط', 180),
            ],
            cells: (item) => [
              Text(_format(item.startAt)),
              AppTableTitle(
                title: item.title,
                subtitle: meetingTypeLabels[item.meetingType],
              ),
              Text(item.ownerLabel),
              AppTag(
                meetingStatusLabels[item.status] ?? item.status,
                tone: meetingTone(item.status),
              ),
              Text(item.link ?? item.location ?? '—', maxLines: 2),
            ],
          ),
        const SizedBox(height: 24),
      ],
    );
  }

  String _format(String value) {
    final date = serverWallTime(value);
    if (date == null) return '—';
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/${date.year} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }
}

/// One meeting, to read: when, where, who, and how it went.
Future<void> showMeetingDetail(BuildContext context, Meeting meeting) =>
    showAppSheet<void>(
      context,
      builder: (context) => AppSheetScaffold(
        title: meeting.title,
        subtitle: meeting.ownerLabel,
        child: _MeetingDetail(meeting: meeting),
      ),
    );

class _MeetingDetail extends StatelessWidget {
  const _MeetingDetail({required this.meeting});

  final Meeting meeting;

  @override
  Widget build(BuildContext context) {
    final m = meeting;
    final rows = <(String, String)>[
      ('الموعد', _when(m.startAt, m.endAt)),
      ('النوع', meetingTypeLabels[m.meetingType] ?? m.meetingType),
      if (m.location?.isNotEmpty == true) ('المكان', m.location!),
      if (m.link?.isNotEmpty == true) ('الرابط', m.link!),
      ('المنظّم', m.organizer.name),
      if (m.attendees.isNotEmpty)
        (
          'الحضور',
          m.attendees.map((a) => a.user?.name ?? a.name ?? '—').join('، '),
        ),
      if (m.notes?.isNotEmpty == true) ('ملاحظات', m.notes!),
      if (m.outcome?.isNotEmpty == true) ('النتيجة', m.outcome!),
      if (m.cancelReason?.isNotEmpty == true) ('سبب الإلغاء', m.cancelReason!),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppTag(
            meetingStatusLabels[m.status] ?? m.status,
            tone: meetingTone(m.status),
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        for (final (label, value) in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 84,
                  child: Text(label, style: context.text.caption),
                ),
                Expanded(child: Text(value, style: context.text.body)),
              ],
            ),
          ),
      ],
    );
  }

  static String _when(String start, String? end) {
    String one(String value) {
      final date = serverWallTime(value);
      if (date == null) return '—';
      String two(int part) => part.toString().padLeft(2, '0');
      return '${date.day}/${date.month}/${date.year} ${two(date.hour)}:${two(date.minute)}';
    }

    final startText = one(start);
    if (end == null || end.isEmpty) return startText;
    final endDate = serverWallTime(end);
    if (endDate == null) return startText;
    String two(int part) => part.toString().padLeft(2, '0');
    return '$startText — ${two(endDate.hour)}:${two(endDate.minute)}';
  }
}
