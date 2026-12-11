import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_decision.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/app_toast.dart';
import '../data/hr_repository.dart';
import '../domain/hr_models.dart';
import 'hr_widgets.dart';

enum _Tab { devices, punches, lines }

/// «موافقات الحضور»: what waits for the direct manager, or HR without one:
/// requests to bind a phone, punches from a phone that is not the
/// employee's, and the team's overtime (with penalties for HR's reviewers)
/// awaiting approval.
class HrApprovalsScreen extends StatefulWidget {
  const HrApprovalsScreen({
    super.key,
    required this.repository,
    this.onChanged,
    this.onCountChanged,
    this.embedded = false,
    this.companyWide = false,
  });

  final HrRepository repository;

  /// After a decision, so the drawer's count follows.
  final VoidCallback? onChanged;

  /// How many items wait, each time they load.
  final ValueChanged<int>? onCountChanged;

  /// Inside another screen's tab: the three tables one under the other.
  final bool embedded;

  /// HR's reviewers: penalties awaiting approval too, company-wide.
  final bool companyWide;

  @override
  State<HrApprovalsScreen> createState() => _HrApprovalsScreenState();
}

class _HrApprovalsScreenState extends State<HrApprovalsScreen> {
  _Tab _tab = _Tab.devices;
  List<HrDeviceRequest> _requests = const [];
  List<HrPunch> _punches = const [];
  List<HrPendingLine> _lines = const [];
  bool _loaded = false;
  bool _loading = true;
  Object? _error;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final (requests, punches, lines) = await (
        widget.repository.deviceRequests(),
        widget.repository.heldPunches(),
        widget.repository.awaitingLines(companyWide: widget.companyWide),
      ).wait;
      if (!mounted) return;
      setState(() {
        _requests = requests;
        _punches = punches;
        _lines = lines;
        _loaded = true;
        // Open on whatever waits when the current table is done.
        if (_rowsOf(_tab) == 0) {
          _tab = _Tab.values.firstWhere(
            (tab) => _rowsOf(tab) > 0,
            orElse: () => _tab,
          );
        }
      });
      widget.onCountChanged?.call(
        requests.length + punches.length + lines.length,
      );
    } catch (error) {
      final cause = error is ParallelWaitError ? error.errors : error;
      if (mounted) setState(() => _error = _firstError(cause));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static Object? _firstError(Object? cause) => switch (cause) {
    (final Object? a, final Object? b, final Object? c) =>
      (a as AsyncError?)?.error ??
          (b as AsyncError?)?.error ??
          (c as AsyncError?)?.error,
    _ => cause,
  };

  int _rowsOf(_Tab tab) => switch (tab) {
    _Tab.devices => _requests.length,
    _Tab.punches => _punches.length,
    _Tab.lines => _lines.length,
  };

  Future<void> _run({
    required String id,
    required Future<void> Function() send,
    required String done,
  }) async {
    setState(() => _busy.add(id));
    try {
      await send();
      if (!mounted) return;
      showAppToast(context, done);
      widget.onChanged?.call();
      await _load();
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  /// A phone or a punch: the effect, an optional note, then the answer.
  Future<void> _decide({
    required String id,
    required bool approve,
    required _Decision decision,
    required Future<void> Function(String? note) send,
    required String done,
  }) async {
    final note = await showAppSheet<String>(
      context,
      builder: (context) =>
          _DecisionSheet(decision: decision, approve: approve),
    );
    if (note == null || !mounted) return;
    await _run(id: id, send: () => send(note), done: done);
  }

  void _decideRequest(HrDeviceRequest request, {required bool approve}) =>
      _decide(
        id: request.id,
        approve: approve,
        decision: _Decision.device(request),
        send: (note) => widget.repository.decideDeviceRequest(
          request,
          approve: approve,
          note: note,
        ),
        done: approve
            ? 'تم ربط جهاز ${request.employee.name}'
            : 'تم رفض طلب الربط',
      );

  void _decidePunch(HrPunch punch, {required bool approve}) => _decide(
    id: punch.id,
    approve: approve,
    decision: _Decision.punch(punch),
    send: (note) =>
        widget.repository.decidePunch(punch, approve: approve, note: note),
    done: approve ? 'تم اعتماد البصمة' : 'تم رفض البصمة',
  );

  /// A timesheet line takes no note on the server: a plain confirmation.
  Future<void> _decideLine(HrPendingLine item, {required bool approve}) async {
    final (day, line) = (item.day, item.line);
    final overtime = line.lineType == 'OVERTIME';
    final who = day.employee?.name ?? 'الموظف';
    final confirmed = await showAppConfirm(
      context,
      title: approve
          ? (overtime ? 'اعتماد الوقت الإضافي' : 'اعتماد الجزاء')
          : (overtime ? 'رفض الوقت الإضافي' : 'رفض الجزاء'),
      message: [
        '$who · ${hrDayLabel(day.workDate)} · ${lineText(line)}',
        approve
            ? (overtime
                  ? 'يُحتسب الوقت الإضافي في مرتب الموظف.'
                  : 'يُخصم الجزاء من مرتب الموظف.')
            : (overtime
                  ? 'لا يُحتسب الوقت الإضافي في المرتب.'
                  : 'لا يُطبَّق الجزاء على الموظف.'),
      ].join('\n'),
      confirmLabel: approve ? 'تأكيد الاعتماد' : 'تأكيد الرفض',
      icon: approve ? LucideIcons.check : LucideIcons.x,
      danger: !approve,
    );
    if (!confirmed || !mounted) return;
    await _run(
      id: line.id,
      send: () =>
          widget.repository.decideTimesheetLine(line, approve: approve),
      done: approve ? 'تم الاعتماد' : 'تم الرفض',
    );
  }

  /// The record at a glance; its two answers lead to the same decision.
  Future<void> _openRecord({
    required String title,
    required String subtitle,
    required List<(String, String)> facts,
    List<Widget> tags = const [],
    required void Function(bool approve) decide,
  }) async {
    final approve = await showAppSheet<bool>(
      context,
      builder: (context) => AppSheetScaffold(
        title: title,
        subtitle: subtitle,
        footer: AppSheetActions(
          primaryLabel: 'موافقة',
          primaryIcon: LucideIcons.check,
          onPrimary: () => Navigator.pop(context, true),
          secondaryLabel: 'رفض',
          secondaryDestructive: true,
          onSecondary: () => Navigator.pop(context, false),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HrFacts(rows: facts, sunken: true),
            if (tags.isNotEmpty) ...[
              const SizedBox(height: AppSpace.sm),
              Wrap(spacing: 6, runSpacing: 6, children: tags),
            ],
          ],
        ),
      ),
    );
    if (approve != null && mounted) decide(approve);
  }

  void _openRequest(HrDeviceRequest request) => _openRecord(
    title: 'طلب ربط جهاز',
    subtitle: '${request.employee.name} · ${request.employee.code}',
    facts: [
      ('الجهاز', request.model ?? request.deviceName),
      ('النظام', _platform(request.platform)),
      if (request.appVersion != null) ('إصدار التطبيق', request.appVersion!),
      if (request.requestedAt != null)
        ('تاريخ الطلب', _moment(request.requestedAt!)),
      if (request.replacesPhone != null)
        ('يحل محل', request.replacesPhone!),
    ],
    tags: _requestTags(request),
    decide: (approve) => _decideRequest(request, approve: approve),
  );

  void _openPunch(HrPunch punch) => _openRecord(
    title: 'بصمة من جهاز غير مربوط',
    subtitle: '${punch.employee?.name ?? '—'} · ${punch.employee?.code ?? ''}',
    facts: [
      ('البصمة', punchTypeLabel(punch.punchType)),
      ('الوقت', '${hrDayLabel(punch.dateTrx)} · ${hrClock(punch.punchedAt)}'),
      if (punch.location != null) ('الموقع', punch.location!.name),
      if (punch.distanceM != null) ('المسافة', '${punch.distanceM} م'),
      if (punch.note != null) ('ملاحظة الموظف', punch.note!),
    ],
    tags: _flagTags(punch),
    decide: (approve) => _decidePunch(punch, approve: approve),
  );

  void _openLine(HrPendingLine item) => _openRecord(
    title: lineTypeLabel(item.line.lineType),
    subtitle:
        '${item.day.employee?.name ?? '—'} · ${hrDayLabel(item.day.workDate)}',
    facts: [
      ('البند', lineText(item.line)),
      if (item.day.shift != null) ('الوردية', item.day.shift!.name),
      ('الحضور', hrClock(item.day.checkIn)),
      ('الانصراف', hrClock(item.day.checkOut)),
      ('ساعات العمل', hrDuration(item.day.workedMinutes)),
    ],
    decide: (approve) => _decideLine(item, approve: approve),
  );

  List<Widget> _requestTags(HrDeviceRequest request) => [
    if (request.takenByOther)
      const AppTag(
        'مربوط بحساب آخر',
        tone: AppTone.warning,
        icon: LucideIcons.userX,
      ),
    if (request.replacesPhone != null)
      AppTag('بدل ${request.replacesPhone}', icon: LucideIcons.repeat),
  ];

  List<Widget> _flagTags(HrPunch punch) => [
    for (final flag in punch.trustFlags)
      AppTag(trustFlagLabel(flag), tone: AppTone.warning),
  ];

  Widget _employee(HrRef? employee) => AppTableTitle(
    title: employee?.name ?? '—',
    subtitle: employee?.code,
  );

  Widget _decision(String id, void Function(bool approve) decide) =>
      AppRowDecision(
        enabled: !_busy.contains(id),
        onApprove: () => decide(true),
        onReject: () => decide(false),
      );

  Widget _table(_Tab tab) => switch (tab) {
    _Tab.devices => AppDataTable<HrDeviceRequest>(
      columns: const [
        AppTableColumn('الموظف', 150),
        AppTableColumn('القرار', 104),
        AppTableColumn('الجهاز', 150),
        AppTableColumn('تاريخ الطلب', 120),
        AppTableColumn('ملاحظات', 170),
      ],
      rows: _requests,
      loading: _loading,
      onTap: _openRequest,
      cells: (request) => [
        _employee(request.employee),
        _decision(
          request.id,
          (approve) => _decideRequest(request, approve: approve),
        ),
        AppTableTitle(
          title: request.model ?? request.deviceName,
          subtitle: [
            _platform(request.platform),
            if (request.appVersion != null) 'إصدار ${request.appVersion}',
          ].join(' · '),
        ),
        Text(
          request.requestedAt == null ? '—' : _moment(request.requestedAt!),
        ),
        _tagsCell(_requestTags(request)),
      ],
      empty: const AppEmptyState(
        icon: LucideIcons.smartphone,
        title: 'لا توجد طلبات ربط',
        message: 'تظهر هنا طلبات ربط الأجهزة من فريقك.',
      ),
    ),
    _Tab.punches => AppDataTable<HrPunch>(
      columns: const [
        AppTableColumn('الموظف', 150),
        AppTableColumn('القرار', 104),
        AppTableColumn('البصمة', 110),
        AppTableColumn('الموقع', 160),
        AppTableColumn('التنبيهات', 150),
        AppTableColumn('ملاحظة', 170),
      ],
      rows: _punches,
      loading: _loading,
      onTap: _openPunch,
      cells: (punch) => [
        _employee(punch.employee),
        _decision(punch.id, (approve) => _decidePunch(punch, approve: approve)),
        AppTableTitle(
          title:
              '${punchTypeLabel(punch.punchType)} ${hrClock(punch.punchedAt)}',
          subtitle: hrDayLabel(punch.dateTrx),
        ),
        AppTableTitle(
          title: punch.location?.name ?? '—',
          subtitle: punch.distanceM == null
              ? null
              : 'على بعد ${punch.distanceM} م',
        ),
        _tagsCell(_flagTags(punch)),
        Text(punch.note ?? '—'),
      ],
      empty: const AppEmptyState(
        icon: LucideIcons.fingerprint,
        title: 'لا توجد بصمات معلّقة',
        message: 'تظهر هنا البصمات من أجهزة غير مربوطة بحسابات أصحابها.',
      ),
    ),
    _Tab.lines => AppDataTable<HrPendingLine>(
      columns: const [
        AppTableColumn('الموظف', 150),
        AppTableColumn('القرار', 104),
        AppTableColumn('البند', 130),
        AppTableColumn('اليوم', 110),
        AppTableColumn('الحضور والانصراف', 130),
      ],
      rows: _lines,
      loading: _loading,
      onTap: _openLine,
      cells: (item) => [
        _employee(item.day.employee),
        _decision(
          item.line.id,
          (approve) => _decideLine(item, approve: approve),
        ),
        AppTableTitle(
          title: lineTypeLabel(item.line.lineType),
          subtitle: [
            if (item.line.minutes != null) '${item.line.minutes} دقيقة',
            if (item.line.occurrence != null) 'المرة ${item.line.occurrence}',
          ].join(' · '),
        ),
        Text(hrDayLabel(item.day.workDate)),
        Text(
          hrRange(hrClock(item.day.checkIn), hrClock(item.day.checkOut)),
        ),
      ],
      empty: AppEmptyState(
        icon: LucideIcons.clockArrowUp,
        title: widget.companyWide
            ? 'لا يوجد إضافي أو جزاءات معلّقة'
            : 'لا يوجد وقت إضافي معلّق',
        message: widget.companyWide
            ? 'يظهر هنا الوقت الإضافي والجزاءات التي تنتظر الاعتماد.'
            : 'يظهر هنا الوقت الإضافي لفريقك الذي ينتظر اعتمادك.',
      ),
    ),
  };

  /// One line in a fixed-height row: the first tag, and how many more.
  Widget _tagsCell(List<Widget> tags) => tags.isEmpty
      ? const Text('—')
      : Row(
          children: [
            Flexible(child: tags.first),
            if (tags.length > 1) Text('  +${tags.length - 1}'),
          ],
        );

  String _title(_Tab tab) => switch (tab) {
    _Tab.devices => 'ربط الأجهزة',
    _Tab.punches => 'البصمات',
    _Tab.lines => widget.companyWide ? 'الإضافي والجزاءات' : 'الوقت الإضافي',
  };

  Widget _section(_Tab tab) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppTableHeader(title: _title(tab), count: _loaded ? _rowsOf(tab) : null),
      _table(tab),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final content = <Widget>[
      if (_error != null)
        AppErrorPanel(error: _error, onRetry: _load)
      else if (!_loaded)
        const AppSkeletonList(rows: 3)
      else if (widget.embedded)
        for (final tab in _Tab.values) ...[
          _section(tab),
          const SizedBox(height: AppSpace.md),
        ]
      else
        _section(_tab),
      const SizedBox(height: AppSpace.xl),
    ];
    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: content,
      );
    }
    return AppScreen(
      title: 'موافقات الحضور',
      subtitle: 'ربط الأجهزة والبصمات المعلّقة والوقت الإضافي',
      onRefresh: _load,
      tabs: AppTabs<_Tab>(
        value: _tab,
        tabs: [
          for (final tab in _Tab.values)
            AppTab(tab, _title(tab), count: _rowsOf(tab)),
        ],
        onChanged: (tab) => setState(() => _tab = tab),
      ),
      body: content,
    );
  }
}

String _platform(String platform) => platform == 'IOS' ? 'iOS' : 'Android';

/// «الأربعاء 28/10 · 08:12», on the server's clock as the API sent it.
String _moment(DateTime value) =>
    '${hrDayLabel(_iso(value))} · ${hrClock(value)}';

String _iso(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${two(day.month)}-${two(day.day)}';

/// What the decision sheet says about the item and what deciding does.
class _Decision {
  const _Decision({
    required this.subtitle,
    required this.approveTitle,
    required this.rejectTitle,
    required this.approveEffect,
    required this.rejectEffect,
  });

  factory _Decision.device(HrDeviceRequest request) => _Decision(
    subtitle:
        '${request.employee.name} · ${request.model ?? request.deviceName}',
    approveTitle: 'الموافقة على ربط الجهاز',
    rejectTitle: 'رفض ربط الجهاز',
    approveEffect: [
      'يُربط الجهاز بحساب ${request.employee.name} ويدخل منه بالبصمة.',
      if (request.takenByOther)
        'يُلغى ربط الجهاز بالحساب الآخر ويصل لصاحبه إشعار.',
      if (request.replacesPhone != null)
        // The Latin name last, with nothing after it to flip around in RTL.
        'يُلغى ربط جهازه السابق: ${request.replacesPhone}',
      'تُعتمد بصماته المعلّقة من هذا الجهاز.',
    ].join('\n'),
    rejectEffect:
        'يبقى كل شيء كما هو، ويصل للموظف إشعار بالرفض وملاحظتك إن وُجدت.',
  );

  factory _Decision.punch(HrPunch punch) => _Decision(
    subtitle:
        '${punch.employee?.name ?? ''} · ${punchTypeLabel(punch.punchType)} ${hrClock(punch.punchedAt)}',
    approveTitle: 'اعتماد البصمة',
    rejectTitle: 'رفض البصمة',
    approveEffect: 'تُحتسب البصمة في يوم الموظف ويصله إشعار بالاعتماد.',
    rejectEffect: 'لا تُحتسب البصمة، ويصل للموظف إشعار بالرفض وملاحظتك.',
  );

  final String subtitle;
  final String approveTitle;
  final String rejectTitle;
  final String approveEffect;
  final String rejectEffect;
}

/// Confirms a decision with an optional note for the employee. Pops with the
/// note (possibly empty) or null when cancelled.
class _DecisionSheet extends StatefulWidget {
  const _DecisionSheet({required this.decision, required this.approve});
  final _Decision decision;
  final bool approve;

  @override
  State<_DecisionSheet> createState() => _DecisionSheetState();
}

class _DecisionSheetState extends State<_DecisionSheet> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final decision = widget.decision;
    final approve = widget.approve;
    return AppSheetScaffold(
      title: approve ? decision.approveTitle : decision.rejectTitle,
      subtitle: decision.subtitle,
      footer: AppSheetActions(
        primaryLabel: approve ? 'تأكيد الموافقة' : 'تأكيد الرفض',
        primaryIcon: approve ? LucideIcons.check : LucideIcons.x,
        destructive: !approve,
        onPrimary: () => Navigator.pop(context, _note.text.trim()),
        secondaryLabel: 'إلغاء',
        onSecondary: () => Navigator.pop(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppNotice(
            message: approve ? decision.approveEffect : decision.rejectEffect,
            icon: approve ? LucideIcons.info : LucideIcons.triangleAlert,
            tone: approve ? AppTone.info : AppTone.danger,
          ),
          const SizedBox(height: AppSpace.sm),
          AppTextField(
            label: 'ملاحظة للموظف',
            hint: 'اختياري',
            controller: _note,
            maxLength: 500,
            showCounter: false,
            minLines: 2,
            maxLines: 3,
          ),
        ],
      ),
    );
  }
}
