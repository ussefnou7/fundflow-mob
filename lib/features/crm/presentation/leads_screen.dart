import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_pagination.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../meetings/data/meetings_repository.dart';
import '../data/crm_repository.dart';
import '../domain/crm_models.dart';
import 'lead_file_screen.dart';

class LeadsScreen extends StatefulWidget {
  const LeadsScreen({
    super.key,
    required this.repository,
    required this.permissions,
    this.meetings,
  });
  final CrmRepository repository;
  final Set<String> permissions;
  final MeetingsRepository? meetings;
  @override
  State<LeadsScreen> createState() => _LeadsScreenState();
}

class _LeadsScreenState extends State<LeadsScreen> {
  final _search = TextEditingController();
  CrmPage<CrmLeadSummary>? _result;
  int _page = 0;
  bool _loading = true;
  String? _error;
  String? _selectedId;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.repository.leads(
        q: _search.text.trim(),
        page: _page,
      );
      if (mounted) setState(() => _result = result);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _open(CrmLeadSummary lead) => setState(() => _selectedId = lead.id);

  /// New and edit share one sheet; a new lead opens its file once saved.
  Future<CrmLeadDetail?> _leadSheet([CrmLeadDetail? lead]) =>
      showAppSheet<CrmLeadDetail>(
        context,
        tall: true,
        dismissible: false,
        builder: (_) => _LeadSheet(
          repository: widget.repository,
          lead: lead,
          canAssign: widget.permissions.contains('CRM_LEAD_MANAGE'),
        ),
      );

  Future<void> _create() async {
    final saved = await _leadSheet();
    if (saved == null || !mounted) return;
    showAppToast(context, 'تمت إضافة العميل');
    await _load();
    if (mounted) setState(() => _selectedId = saved.id);
  }

  @override
  Widget build(BuildContext context) {
    if (_selectedId != null) {
      return LeadFileScreen(
        key: ValueKey(_selectedId),
        repository: widget.repository,
        meetings: widget.meetings,
        id: _selectedId!,
        permissions: widget.permissions,
        embedded: true,
        onBack: () => setState(() => _selectedId = null),
        onEdit: (lead) async {
          final saved = await _leadSheet(lead);
          if (saved == null) return false;
          _load();
          return true;
        },
      );
    }
    final rows = _result?.items ?? const <CrmLeadSummary>[];
    return AppScreen(
      title: 'العملاء',
      subtitle: '${_result?.total ?? 0} عميل',
      actions: [
        if (widget.permissions.contains('CRM_LEAD_MANAGE') ||
            widget.permissions.contains('CRM_LEAD_OWN'))
          AppAddButton(label: 'عميل جديد', onPressed: _create),
      ],
      onRefresh: _load,
      body: [
        AppTextField(
          label: 'بحث',
          hint: 'الاسم أو الموبايل أو العنوان',
          controller: _search,
          prefixIcon: LucideIcons.search,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) {
            _page = 0;
            _load();
          },
          suffix: IconButton(
            tooltip: 'بحث',
            onPressed: _load,
            icon: const Icon(LucideIcons.arrowLeft, size: 18),
          ),
        ),
        const SizedBox(height: 12),
        if (_error != null)
          AppErrorPanel(error: _error, onRetry: _load)
        else
          AppDataTable<CrmLeadSummary>(
            loading: _loading,
            rows: rows,
            onTap: _open,
            columns: const [
              AppTableColumn('الاسم', 170),
              AppTableColumn('الموبايل', 130),
              AppTableColumn('نوع المشروع', 130),
              AppTableColumn('الحالة', 130),
              AppTableColumn('المسؤول', 140),
            ],
            cells: (row) => [
              AppTableTitle(title: row.name, subtitle: row.altMobile),
              Text(row.mobile, textDirection: TextDirection.ltr),
              Text(row.projectType?.name ?? '—'),
              Text(crmLeadStatusLabels[row.status] ?? row.status),
              Text(row.owner?.name ?? '—'),
            ],
          ),
        if (_result != null) ...[
          const SizedBox(height: 12),
          AppPagination(
            page: _page,
            size: _result!.size,
            total: _result!.total,
            disabled: _loading,
            onChanged: (page) {
              setState(() => _page = page);
              _load();
            },
          ),
        ],
        const SizedBox(height: 24),
      ],
    );
  }
}

class _LeadSheet extends StatefulWidget {
  const _LeadSheet({
    required this.repository,
    required this.canAssign,
    this.lead,
  });
  final CrmRepository repository;
  final CrmLeadDetail? lead;

  /// A sales manager gives the lead to a salesperson; a salesperson's lead is theirs.
  final bool canAssign;
  @override
  State<_LeadSheet> createState() => _LeadSheetState();
}

class _LeadSheetState extends State<_LeadSheet> {
  late final _name = TextEditingController(text: widget.lead?.name);
  late final _mobile = TextEditingController(text: widget.lead?.mobile);
  late final _altMobile = TextEditingController(text: widget.lead?.altMobile);
  late final _address = TextEditingController(text: widget.lead?.address);
  late final _notes = TextEditingController(text: widget.lead?.notes);
  List<CrmRef> _sources = const [];
  List<CrmRef> _owners = const [];
  List<CrmRef> _types = const [];
  late String _typeId = widget.lead?.projectType?.id ?? '';
  late String _sourceId = widget.lead?.source?.id ?? '';
  late String _ownerId = widget.lead?.owner?.id ?? '';
  bool _busy = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _loadOptions();
  }

  Future<void> _loadOptions() async {
    try {
      final values = await Future.wait([
        widget.repository.projectTypes(includeId: _typeId),
        widget.repository.sources(),
        if (widget.canAssign) widget.repository.leadOwners(),
      ]);
      if (!mounted) return;
      setState(() {
        _types = values[0];
        _sources = values[1];
        if (widget.canAssign) _owners = values[2];
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  void dispose() {
    for (final controller in [_name, _mobile, _altMobile, _address, _notes]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty || _mobile.text.trim().isEmpty) {
      setState(() => _error = 'الاسم والموبايل مطلوبان.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = await widget.repository.saveLead(
        lead: widget.lead,
        name: _name.text,
        mobile: _mobile.text,
        altMobile: _altMobile.text,
        address: _address.text,
        projectTypeId: _typeId,
        notes: _notes.text,
        sourceId: _sourceId,
        ownerId: _ownerId,
      );
      if (mounted) Navigator.pop(context, saved);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppSheetScaffold(
    title: widget.lead == null ? 'عميل جديد' : 'تعديل العميل',
    subtitle: 'البيانات الأساسية',
    closeEnabled: !_busy,
    footer: AppSheetActions(
      primaryLabel: widget.lead == null ? 'إضافة العميل' : 'حفظ التعديلات',
      busy: _busy,
      onPrimary: _save,
      secondaryLabel: 'إلغاء',
      onSecondary: () => Navigator.pop(context),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _error!,
              style: const TextStyle(color: AppTokens.danger),
            ),
          ),
        AppTextField(label: 'الاسم', required: true, controller: _name),
        const SizedBox(height: 12),
        AppTextField(
          label: 'الموبايل',
          required: true,
          controller: _mobile,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
        ),
        const SizedBox(height: 12),
        AppSelect<String>(
          label: 'نوع المشروع',
          value: _typeId,
          placeholder: 'اختياري',
          options: [
            const AppSelectOption(value: '', label: 'غير محدد (اختياري)'),
            for (final type in _types)
              AppSelectOption(value: type.id, label: type.name),
          ],
          onChanged: (value) => setState(() => _typeId = value ?? ''),
        ),
        if (_types.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'لا توجد أنواع مشاريع بعد؛ يضيفها مدير المبيعات من الإعدادات.',
              style: TextStyle(fontSize: 12),
            ),
          ),
        const SizedBox(height: 12),
        AppTextField(
          label: 'موبايل آخر',
          hint: 'اختياري',
          controller: _altMobile,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
        ),
        const SizedBox(height: 12),
        AppTextField(
          label: 'العنوان',
          hint: 'اختياري — المنطقة والشارع في سطر واحد',
          controller: _address,
        ),
        const SizedBox(height: 12),
        AppSelect<String>(
          label: 'المصدر',
          value: _sourceId,
          options: [
            const AppSelectOption(value: '', label: 'بدون مصدر (اختياري)'),
            for (final source in _sources)
              AppSelectOption(
                value: source.id,
                label: source.code == null
                    ? source.name
                    : '${source.code} · ${source.name}',
              ),
          ],
          onChanged: (value) => setState(() => _sourceId = value ?? ''),
        ),
        if (widget.canAssign) ...[
          const SizedBox(height: 12),
          AppSelect<String>(
            label: 'المسؤول (موظف المبيعات)',
            value: _ownerId,
            options: [
              const AppSelectOption(value: '', label: 'بدون مسؤول'),
              for (final user in _owners)
                AppSelectOption(value: user.id, label: user.name),
              if (_ownerId.isNotEmpty &&
                  _owners.every((user) => user.id != _ownerId) &&
                  widget.lead?.owner != null)
                AppSelectOption(
                  value: _ownerId,
                  label: widget.lead!.owner!.name,
                ),
            ],
            onChanged: (value) => setState(() => _ownerId = value ?? ''),
          ),
        ],
        const SizedBox(height: 12),
        AppTextField(
          label: 'ملاحظات',
          hint: 'اختياري',
          controller: _notes,
          maxLines: 5,
        ),
      ],
    ),
  );
}
