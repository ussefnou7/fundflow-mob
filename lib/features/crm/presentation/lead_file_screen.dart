import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/navigation/app_page_route.dart';
import '../../../core/widgets/monetizer_loader.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/interaction/app_feedback.dart';
import '../../custody/domain/custody_models.dart' as custody show money;
import '../../custody/presentation/custody_widgets.dart';
import '../../meetings/data/meetings_repository.dart';
import '../../meetings/presentation/meetings_section.dart';
import '../data/crm_repository.dart';
import '../domain/crm_models.dart';
import 'crm_form_widgets.dart';
import 'inspection_detail_screen.dart';
import 'inspection_form_sheet.dart';
import 'inspection_report.dart';

class LeadFileScreen extends StatefulWidget {
  const LeadFileScreen({
    super.key,
    required this.repository,
    required this.id,
    required this.permissions,
    this.initialSection = 0,
    this.meetings,
    this.embedded = false,
    this.onBack,
    this.onEdit,
  });
  final CrmRepository repository;
  final String id;
  final Set<String> permissions;
  final int initialSection;
  final MeetingsRepository? meetings;
  final bool embedded;
  final VoidCallback? onBack;

  /// Opens the lead's edit sheet; true when it saved.
  final Future<bool> Function(CrmLeadDetail lead)? onEdit;
  @override
  State<LeadFileScreen> createState() => _LeadFileScreenState();
}

class _LeadFileScreenState extends State<LeadFileScreen> {
  CrmLeadDetail? _lead;
  CrmPage<CrmInspection>? _inspections;
  List<CrmFollowUp>? _followUps;
  late int _section;
  int _meetingRevision = 0;
  String? _error;
  @override
  void initState() {
    super.initState();
    _section = widget.initialSection;
    _load();
  }

  Future<void> _load() async {
    try {
      final values = await Future.wait([
        widget.repository.lead(widget.id),
        widget.repository.inspections(leadId: widget.id, size: 100),
        widget.repository.followUps(widget.id),
      ]);
      if (mounted) {
        setState(() {
          _lead = values[0] as CrmLeadDetail;
          _inspections = values[1] as CrmPage<CrmInspection>;
          _followUps = values[2] as List<CrmFollowUp>;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  /// An inspection opens in its own screen; the file reloads on return.
  Future<void> _openInspection(CrmInspection item) async {
    await Navigator.of(context).push(
      AppPageRoute(
        builder: (_) => InspectionDetailScreen(
          repository: widget.repository,
          id: item.id,
          permissions: widget.permissions,
          initialLeadName: item.lead.name,
        ),
      ),
    );
    if (mounted) await _load();
  }

  /// A sales manager works every lead; a salesperson only reaches the leads they own.
  bool get _canWorkLead =>
      widget.permissions.contains('CRM_LEAD_MANAGE') ||
      widget.permissions.contains('CRM_LEAD_OWN');

  Future<void> _edit(CrmLeadDetail lead) async {
    if (await widget.onEdit?.call(lead) == true) await _load();
  }

  /// Every "new" in a sub-tab is a sheet; the tab reloads once it saves.
  Future<void> _add(Widget Function(BuildContext) sheet, String done) async {
    final saved = await showAppSheet<bool>(
      context,
      tall: true,
      dismissible: false,
      builder: sheet,
    );
    if (saved != true || !mounted) return;
    showAppToast(context, done);
    if (_section == 2) {
      setState(() => _meetingRevision++);
    } else {
      await _load();
    }
  }

  /// The current tab's header: its name, count and the one "add".
  Widget _sectionHeader(CrmLeadDetail lead) {
    final canLead = _canWorkLead;
    return switch (_section) {
      0 => AppTableHeader(
        title: 'المعاينات',
        count: _inspections?.items.length,
        addLabel: 'حجز معاينة',
        onAdd: widget.permissions.contains('CRM_INSPECTION_MANAGE')
            ? () => _add(
                (_) => InspectionFormSheet(
                  repository: widget.repository,
                  lead: lead,
                  initialAddress: lead.address,
                ),
                'تم حجز المعاينة',
              )
            : null,
      ),
      1 => AppTableHeader(
        title: 'المتابعات',
        count: _followUps?.length,
        addLabel: 'حجز متابعة',
        onAdd: canLead
            ? () => _add(
                (_) => _FollowUpSheet(
                  repository: widget.repository,
                  leadId: lead.id,
                  doneInspections: [
                    for (final item
                        in _inspections?.items ?? const <CrmInspection>[])
                      if (item.status == 'DONE') item,
                  ],
                ),
                'تم تسجيل المتابعة',
              )
            : null,
      ),
      _ => AppTableHeader(
        title: 'الاجتماعات',
        addLabel: 'حجز اجتماع',
        onAdd: canLead && widget.meetings != null
            ? () => _add(
                (_) => _MeetingSheet(repository: widget.meetings!, lead: lead),
                'تم حجز الاجتماع',
              )
            : null,
      ),
    };
  }

  Widget _sectionBody() {
    switch (_section) {
      case 0:
        final items = _inspections?.items ?? const <CrmInspection>[];
        if (items.isEmpty) {
          return const AppEmptyState(
            icon: LucideIcons.mapPinned,
            title: 'لا توجد معاينات',
          );
        }
        return Column(
          children: [
            for (final item in items) ...[
              _LeadInspectionRow(
                item: item,
                onOpen: () => _openInspection(item),
              ),
              const SizedBox(height: 8),
            ],
          ],
        );
      case 1:
        return AppDataTable<CrmFollowUp>(
          rows: _followUps ?? const [],
          empty: const AppEmptyState(
            icon: LucideIcons.phoneCall,
            title: 'لا توجد متابعات',
          ),
          columns: const [
            AppTableColumn('التاريخ', 130),
            AppTableColumn('القناة', 110),
            AppTableColumn('النتيجة', 130),
            AppTableColumn('بعد معاينة', 120),
            AppTableColumn('ملاحظة', 220),
            AppTableColumn('المتابعة القادمة', 140),
            AppTableColumn('بواسطة', 120),
          ],
          cells: (item) => [
            Text(
              crmEnglishDateTime(item.occurredAt),
              textDirection: TextDirection.ltr,
            ),
            Text(crmFollowUpChannelLabels[item.channel] ?? item.channel),
            Text(
              item.outcome == null
                  ? '—'
                  : crmFollowUpOutcomeLabels[item.outcome] ?? item.outcome!,
            ),
            Text(
              item.inspectionAt == null
                  ? '—'
                  : crmEnglishDateTime(item.inspectionAt!),
              textDirection: TextDirection.ltr,
            ),
            Text(item.note ?? '—', maxLines: 3),
            Text(
              item.nextFollowUpAt == null
                  ? '—'
                  : crmEnglishDateTime(item.nextFollowUpAt!),
              textDirection: TextDirection.ltr,
            ),
            Text(item.actor.name),
          ],
        );
      default:
        if (widget.meetings == null) {
          return const AppEmptyState(
            icon: LucideIcons.calendarX2,
            title: 'تعذر تحميل الاجتماعات',
          );
        }
        return MeetingsSection(
          key: ValueKey(_meetingRevision),
          repository: widget.meetings!,
          ownerType: 'CRM_LEAD',
          ownerId: widget.id,
          canManage: widget.permissions.contains('CRM_LEAD_MANAGE'),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final lead = _lead;
    final content = lead == null
        ? Center(
            child: _error == null
                ? const MonetizerLoader()
                : MessagePanel(message: _error!, onRetry: _load),
          )
        : RefreshIndicator(
            onRefresh: () => AppFeedback.refresh(() async {
              await _load();
              if (mounted && _section == 2) {
                setState(() => _meetingRevision++);
              }
            }),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
              children: [
                if (widget.onBack != null) ...[
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: widget.onBack,
                      icon: const Icon(LucideIcons.arrowRight, size: 17),
                      label: const Text('العملاء'),
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                PageHeader(
                  title: lead.name,
                  subtitle: crmLeadStatusLabels[lead.status] ?? lead.status,
                  action: _canWorkLead && widget.onEdit != null
                      ? AppEditButton(
                          tooltip: 'تعديل العميل',
                          onPressed: () => _edit(lead),
                        )
                      : null,
                ),
                const SizedBox(height: 12),
                _ClientDataSection(
                  lead: lead,
                  onShowSection: (section) =>
                      setState(() => _section = section),
                ),
                const SizedBox(height: 14),
                LedgerTabs<int>(
                  value: _section,
                  tabs: [
                    (0, 'المعاينات', lead.behaviour.inspections),
                    (1, 'المتابعة', _followUps?.length ?? 0),
                    (2, 'الاجتماعات', 0),
                  ],
                  onChanged: (value) => setState(() => _section = value),
                ),
                const SizedBox(height: 10),
                _sectionHeader(lead),
                _sectionBody(),
              ],
            ),
          );
    if (widget.embedded) return content;
    return AppDetailScaffold(title: 'ملف العميل', body: content);
  }
}

/// One inspection of the client: a compact row that opens its own screen.
class _LeadInspectionRow extends StatelessWidget {
  const _LeadInspectionRow({required this.item, required this.onOpen});
  final CrmInspection item;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final muted = TextStyle(
      color: tokens.muted,
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
    );
    Widget meta(IconData icon, Widget child) => Row(
      children: [
        Icon(icon, size: 14, color: tokens.muted),
        const SizedBox(width: 5),
        Expanded(child: child),
      ],
    );
    final money = [
      ('المتفق', item.agreedPrice),
      ('المحصل', item.collectedAmount),
      ('الصافي', item.net),
    ];
    return Material(
      color: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: tokens.line),
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.inspectionType?.name ?? 'معاينة',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        AppTag(
                          crmInspectionStatusLabels[item.status] ?? item.status,
                          tone: _inspectionTone(item.status),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    meta(
                      LucideIcons.calendarClock,
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: inspectionAppointment(item.scheduledAt),
                            ),
                            if (item.engineerNames.isNotEmpty)
                              TextSpan(text: '  ·  ${item.engineerNames}'),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: muted,
                      ),
                    ),
                    if (item.address case final address?
                        when address.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      meta(
                        LucideIcons.mapPin,
                        Text(
                          address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: muted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        for (final (label, value) in money)
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(text: '$label  ', style: muted),
                                  TextSpan(
                                    text: value == null
                                        ? '—'
                                        : custody.money(value),
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(LucideIcons.chevronLeft, size: 18, color: tokens.muted),
            ],
          ),
        ),
      ),
    );
  }
}

AppTone _inspectionTone(String status) => switch (status) {
  'DONE' => AppTone.success,
  'CANCELLED' || 'NO_SHOW' => AppTone.danger,
  'RESCHEDULED' => AppTone.warning,
  _ => AppTone.neutral,
};

class _FollowUpSheet extends StatefulWidget {
  const _FollowUpSheet({
    required this.repository,
    required this.leadId,
    required this.doneInspections,
  });
  final CrmRepository repository;
  final String leadId;
  final List<CrmInspection> doneInspections;
  @override
  State<_FollowUpSheet> createState() => _FollowUpSheetState();
}

class _FollowUpSheetState extends State<_FollowUpSheet> {
  String _channel = 'CALL', _outcome = '';
  late String _inspectionId = widget.doneInspections.isEmpty
      ? ''
      : widget.doneInspections.first.id;
  final _note = TextEditingController();
  DateTime? _date;
  TimeOfDay? _time;
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.addFollowUp(
        widget.leadId,
        channel: _channel,
        outcome: _outcome,
        note: _note.text,
        inspectionId: _inspectionId,
        nextFollowUpAt: _date == null
            ? null
            : crmOffsetIso(crmDateAtTime(_date!, _time ?? TimeOfDay.now())),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => CrmFormSheet(
    title: 'حجز متابعة',
    subtitle: 'سجل التواصل وموعد المتابعة القادمة',
    primaryLabel: 'حفظ المتابعة',
    busy: _busy,
    error: _error,
    onSave: _save,
    children: [
      AppSelect<String>(
        label: 'القناة',
        value: _channel,
        options: [
          for (final entry in crmFollowUpChannelLabels.entries)
            if (entry.key != 'SOURCE')
              AppSelectOption(value: entry.key, label: entry.value),
        ],
        onChanged: (value) => setState(() => _channel = value ?? 'CALL'),
      ),
      const SizedBox(height: 12),
      if (widget.doneInspections.isNotEmpty) ...[
        AppSelect<String>(
          label: 'بعد معاينة',
          value: _inspectionId,
          options: [
            const AppSelectOption(value: '', label: 'لا تخص معاينة (اختياري)'),
            for (final item in widget.doneInspections)
              AppSelectOption(
                value: item.id,
                label:
                    '${item.inspectionType?.name ?? 'معاينة'} · ${crmEnglishDateTime(item.scheduledAt)}',
              ),
          ],
          onChanged: (value) => setState(() => _inspectionId = value ?? ''),
        ),
        const SizedBox(height: 12),
      ],
      AppSelect<String>(
        label: 'النتيجة',
        value: _outcome,
        options: [
          const AppSelectOption(value: '', label: 'بدون نتيجة (اختياري)'),
          for (final entry in crmFollowUpOutcomeLabels.entries)
            AppSelectOption(value: entry.key, label: entry.value),
        ],
        onChanged: (value) => setState(() => _outcome = value ?? ''),
      ),
      const SizedBox(height: 12),
      CrmDateTimePickerFields(
        date: _date,
        time: _time,
        dateLabel: 'المتابعة القادمة (اختياري)',
        timeLabel: 'الوقت',
        onDate: (value) => setState(() => _date = value),
        onTime: (value) => setState(() => _time = value),
      ),
      const SizedBox(height: 12),
      AppTextField(
        label: 'ملاحظة',
        hint: 'اختياري — ما دار مع العميل وما الخطوة التالية',
        controller: _note,
        maxLines: 7,
      ),
    ],
  );
}

class _MeetingSheet extends StatefulWidget {
  const _MeetingSheet({required this.repository, required this.lead});
  final MeetingsRepository repository;
  final CrmLeadDetail lead;

  @override
  State<_MeetingSheet> createState() => _MeetingSheetState();
}

class _MeetingSheetState extends State<_MeetingSheet> {
  late final _title = TextEditingController(
    text: 'اجتماع مع ${widget.lead.name}',
  );
  late final _location = TextEditingController(text: widget.lead.address);
  final _link = TextEditingController();
  List<CrmRef>? _invitees;
  final _selected = <CrmRef>[];
  bool _loadingInvitees = true;
  String _type = 'IN_PERSON';
  DateTime? _date;
  TimeOfDay? _time;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadInvitees();
  }

  Future<void> _loadInvitees() async {
    try {
      final users = await widget.repository.leadInvitees(widget.lead.id);
      if (mounted) setState(() => _invitees = users);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loadingInvitees = false);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || _loadingInvitees || _invitees == null) return;
    if (_title.text.trim().isEmpty || _date == null || _time == null) {
      setState(() => _error = 'أكمل العنوان والتاريخ والوقت.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.createForLead(
        leadId: widget.lead.id,
        leadName: widget.lead.name,
        leadMobile: widget.lead.mobile,
        title: _title.text,
        meetingType: _type,
        startAt: crmOffsetIso(crmDateAtTime(_date!, _time!)),
        attendeeUserIds: _selected.map((user) => user.id).toList(),
        location: _location.text,
        link: _link.text,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => CrmFormSheet(
    title: 'حجز اجتماع',
    subtitle: widget.lead.name,
    primaryLabel: 'حجز الاجتماع',
    busy: _busy,
    error: _error,
    onSave: _invitees == null || _loadingInvitees ? null : _save,
    children: [
      AppTextField(label: 'العنوان', required: true, controller: _title),
      const SizedBox(height: 12),
      AppSelect<String>(
        label: 'النوع',
        value: _type,
        options: [
          for (final entry in meetingTypeLabels.entries)
            AppSelectOption(value: entry.key, label: entry.value),
        ],
        onChanged: (value) => setState(() => _type = value ?? 'IN_PERSON'),
      ),
      const SizedBox(height: 12),
      CrmDateTimePickerFields(
        date: _date,
        time: _time,
        dateLabel: 'تاريخ الاجتماع *',
        timeLabel: 'الوقت *',
        onDate: (value) => setState(() => _date = value),
        onTime: (value) => setState(() => _time = value),
      ),
      const SizedBox(height: 12),
      if (_type == 'ONLINE')
        AppTextField(
          label: 'رابط الاجتماع الأونلاين',
          hint: 'اختياري — رابط Zoom أو Google Meet أو Teams',
          controller: _link,
          textDirection: TextDirection.ltr,
          keyboardType: TextInputType.url,
        )
      else
        AppTextField(label: 'المكان', hint: 'اختياري', controller: _location),
      const SizedBox(height: 12),
      if (!_loadingInvitees && _invitees == null)
        TextButton(
          onPressed: () {
            setState(() {
              _error = null;
              _loadingInvitees = true;
            });
            _loadInvitees();
          },
          child: const Text('إعادة تحميل الحاضرين'),
        ),
      AppSelect<String>(
        label: 'الحاضرون',
        placeholder: _loadingInvitees ? 'تحميل الحاضرين…' : 'إضافة حاضر',
        enabled: !_busy && _invitees != null && _selected.length < 49,
        options: [
          for (final user in _invitees ?? const <CrmRef>[])
            if (!_selected.any((selected) => selected.id == user.id))
              AppSelectOption(value: user.id, label: user.name),
        ],
        onChanged: (id) {
          if (id == null) return;
          final user = _invitees!.firstWhere((candidate) => candidate.id == id);
          setState(() => _selected.add(user));
        },
      ),
      const SizedBox(height: 4),
      const Text('المنظّم والعميل مضافان تلقائيًا.'),
      if (_selected.isNotEmpty)
        Wrap(
          spacing: 8,
          children: [
            for (final user in _selected)
              InputChip(
                label: Text(user.name),
                onDeleted: _busy
                    ? null
                    : () => setState(() => _selected.remove(user)),
              ),
          ],
        ),
    ],
  );
}

/// The client's data, folded by default so the tabs stay on screen.
class _ClientDataSection extends StatefulWidget {
  const _ClientDataSection({required this.lead, required this.onShowSection});
  final CrmLeadDetail lead;

  /// The counters are read-only; a tap opens the tab they are counted from.
  final ValueChanged<int> onShowSection;

  @override
  State<_ClientDataSection> createState() => _ClientDataSectionState();
}

/// The client's fields, always shown, then the dealing counters as the same
/// kind of fields inside a section that is folded by default.
class _ClientDataSectionState extends State<_ClientDataSection> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final lead = widget.lead;
    final b = lead.behaviour;
    return Card(
      color: Colors.white,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final full = constraints.maxWidth;
            final half = (full - 8) / 2;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _Field('الاسم', lead.name, width: half),
                    _Field('الموبايل', lead.mobile, width: half, ltr: true),
                    _Field(
                      'موبايل آخر',
                      lead.altMobile ?? '—',
                      width: half,
                      ltr: true,
                    ),
                    _Field(
                      'نوع المشروع',
                      lead.projectType?.name ?? '—',
                      width: half,
                    ),
                    _Field('العنوان', lead.address ?? '—', width: full),
                    _Field('المصدر', lead.source?.name ?? '—', width: half),
                    _Field('المسؤول', lead.owner?.name ?? '—', width: half),
                    _Field('ملاحظات', lead.notes ?? '—', width: full),
                  ],
                ),
                const SizedBox(height: 10),
                Divider(height: 1, color: tokens.line),
                InkWell(
                  onTap: () => setState(() => _open = !_open),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'سجل تعامل العميل',
                            style: TextStyle(
                              color: tokens.brand,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        AnimatedRotation(
                          turns: _open ? .5 : 0,
                          duration: const Duration(milliseconds: 180),
                          child: Icon(
                            LucideIcons.chevronDown,
                            size: 19,
                            color: tokens.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 180),
                  alignment: Alignment.topCenter,
                  child: !_open
                      ? const SizedBox(width: double.infinity)
                      : Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final (label, value, section) in [
                              ('المعاينات', b.inspections, 0),
                              ('إلغاء من العميل', b.clientCancellations, 0),
                              ('تأجيل من العميل', b.clientReschedules, 0),
                              ('إلغاء من الشركة', b.companyCancellations, 0),
                              ('لم يحضر', b.noShows, 0),
                              ('لم يرد', b.noAnswers, 1),
                            ])
                              GestureDetector(
                                onTap: () => widget.onShowSection(section),
                                child: _Field(
                                  label,
                                  '$value',
                                  width: half,
                                  ltr: true,
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value, {required this.width, this.ltr = false});
  final String label;
  final String value;
  final double width;
  final bool ltr;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: TextStyle(
            color: context.tokens.brand,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          constraints: const BoxConstraints(minHeight: 40),
          alignment: AlignmentDirectional.centerStart,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
          decoration: BoxDecoration(
            color: context.tokens.canvas,
            border: Border.all(color: context.tokens.line),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textDirection: ltr ? TextDirection.ltr : null,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
