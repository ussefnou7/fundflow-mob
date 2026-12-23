import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/app_toast.dart';
import '../../custody/presentation/custody_widgets.dart';
import '../data/extract_repository.dart';
import '../domain/extract_models.dart';

const _behaviourLabels = {
  'WORK': 'أعمال (تُضاف وتُحصر)',
  'DEDUCTION': 'خصم (يُطرح كاملًا)',
  'SETTLEMENT': 'تسوية على المدفوع',
};

/// «إعدادات المستخلصات» of the active company, as on the web: the operation
/// switches and the line types. Every save carries the version that was read,
/// so a screen left open after someone else's save is refused, never
/// overwritten. Changes apply to new work; recorded extracts keep their copy.
class ExtractSettingsScreen extends StatefulWidget {
  const ExtractSettingsScreen({
    super.key,
    required this.repository,
    required this.canManage,
  });

  final ExtractRepository repository;
  final bool canManage;

  @override
  State<ExtractSettingsScreen> createState() => _ExtractSettingsScreenState();
}

class _ExtractSettingsScreenState extends State<ExtractSettingsScreen> {
  ExtractOperationSettings? _operations;
  List<ExtractLineType>? _types;
  Object? _error;
  String? _saveError;
  bool _saving = false;

  // Loads the switches and the types of the selected company.
  @override
  void initState() {
    super.initState();
    _load();
  }

  // Reads both parts together; a failure shows one retry panel.
  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final operations = await widget.repository.operationSettings();
      final types = await widget.repository.lineTypes();
      if (!mounted) return;
      setState(() {
        _operations = operations;
        _types = types;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  // Saves all three switches with the one changed, on the version that was read.
  Future<void> _saveOperations(ExtractOperationSettings changed) async {
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final saved = await widget.repository.saveOperationSettings(changed);
      if (!mounted) return;
      setState(() => _operations = saved);
      showAppToast(context, 'تم الحفظ');
    } catch (error) {
      if (mounted) setState(() => _saveError = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // Opens the type form; a saved type reloads the list.
  Future<void> _editType([ExtractLineType? type]) async {
    final saved = await showAppSheet<bool>(
      context,
      builder: (context) =>
          _LineTypeFormSheet(repository: widget.repository, lineType: type),
    );
    if (saved == true && mounted) {
      showAppToast(context, 'تم حفظ التغييرات بنجاح');
      await _load();
    }
  }

  // Lays out the switches, then the types table.
  @override
  Widget build(BuildContext context) {
    final operations = _operations;
    final types = _types;
    final tokens = context.tokens;
    return AppScreen(
      title: 'إعدادات المستخلصات',
      subtitle: 'إعدادات الشركة الحالية فقط، والتغيير بيأثر على الشغل الجديد',
      onRefresh: _load,
      error: _error,
      onRetry: _load,
      body: [
        if (operations == null || types == null)
          const Center(child: CircularProgressIndicator())
        else ...[
          Text(
            'العمليات',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: tokens.ink,
            ),
          ),
          const SizedBox(height: 8),
          if (_saveError != null) ...[
            MessagePanel(message: _saveError!),
            const SizedBox(height: 8),
          ],
          ..._switches(operations),
          const SizedBox(height: 18),
          AppTableHeader(
            title: 'أنواع البنود',
            count: types.length,
            addLabel: 'نوع جديد',
            onAdd: widget.canManage ? () => _editType() : null,
          ),
          AppDataTable<ExtractLineType>(
            columns: const [
              AppTableColumn('النوع', 170),
              AppTableColumn('السلوك', 150),
              AppTableColumn('يوصل للعميل', 100),
              AppTableColumn('الحالة', 100),
            ],
            rows: types,
            empty: const AppEmptyState(
              icon: LucideIcons.listChecks,
              title: 'لا توجد أنواع بنود',
            ),
            onTap: widget.canManage
                ? (type) {
                    if (!type.locked) _editType(type);
                  }
                : null,
            cells: (type) => [
              AppTableTitle(title: type.name, subtitle: type.code),
              Text(_behaviourLabels[type.behaviour] ?? type.behaviour),
              Text(_clientSide(type), style: TextStyle(color: tokens.muted)),
              type.locked
                  ? const AppTag('ثابت', icon: LucideIcons.lock)
                  : type.active
                  ? const AppTag('نشط', tone: AppTone.success)
                  : const AppTag('غير نشط'),
            ],
          ),
          const SizedBox(height: 24),
        ],
      ],
    );
  }

  // One boxed switch per operation, with what turning it off does.
  List<Widget> _switches(ExtractOperationSettings settings) {
    final enabled = widget.canManage && !_saving;
    ExtractOperationSettings with3({
      bool? settlement,
      bool? twoPrices,
      bool? marginCollected,
    }) => ExtractOperationSettings(
      settlementEnabled: settlement ?? settings.settlementEnabled,
      twoPricesEnabled: twoPrices ?? settings.twoPricesEnabled,
      marginCollectedEnabled:
          marginCollected ?? settings.marginCollectedEnabled,
      version: settings.version,
    );
    return [
      AppSwitchTile(
        boxed: true,
        label: 'التسوية على المدفوع',
        hint: 'لو اتقفلت، التسوية الجديدة بتترفض، والتسوية القديمة تقدر تتلغي.',
        value: settings.settlementEnabled,
        onChanged: enabled
            ? (value) => _saveOperations(with3(settlement: value))
            : null,
      ),
      const SizedBox(height: 8),
      AppSwitchTile(
        boxed: true,
        label: 'سعر عميل غير سعر المقاول',
        hint: 'لو اتقفلت، سعر العميل بيبقى زي سعر المقاول دايمًا.',
        value: settings.twoPricesEnabled,
        onChanged: enabled
            ? (value) => _saveOperations(with3(twoPrices: value))
            : null,
      ),
      const SizedBox(height: 8),
      AppSwitchTile(
        boxed: true,
        label: 'علامة «تم تحصيل الفرق»',
        hint: 'لو اتقفلت، العلامة بتختفي، والعلامة القديمة تقدر تترفع.',
        value: settings.marginCollectedEnabled,
        onChanged: enabled
            ? (value) => _saveOperations(with3(marginCollected: value))
            : null,
      ),
    ];
  }
}

// The client side only means something on a deduction.
String _clientSide(ExtractLineType type) {
  if (type.behaviour != 'DEDUCTION') return '—';
  return type.billsClient ? 'نعم' : 'لا';
}

/// Adds a type, or edits one: the code, the name, its client side (a deduction
/// only) and whether it is active. The behaviour is chosen once and stays.
class _LineTypeFormSheet extends StatefulWidget {
  const _LineTypeFormSheet({required this.repository, this.lineType});

  final ExtractRepository repository;
  final ExtractLineType? lineType;

  @override
  State<_LineTypeFormSheet> createState() => _LineTypeFormSheetState();
}

class _LineTypeFormSheetState extends State<_LineTypeFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _code;
  late final TextEditingController _name;
  late String _behaviour;
  late bool _billsClient;
  late bool _active;
  bool _saving = false;
  String? _error;

  // Starts from the type being edited, or a new deduction that reaches the client.
  @override
  void initState() {
    super.initState();
    final type = widget.lineType;
    _code = TextEditingController(text: type?.code ?? '');
    _name = TextEditingController(text: type?.name ?? '');
    _behaviour = type?.behaviour ?? 'DEDUCTION';
    _billsClient = type?.billsClient ?? true;
    _active = type?.active ?? true;
  }

  // Releases the text controllers.
  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  // Sends the new type or the edit; the server checks every rule.
  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final current = widget.lineType;
    final deduction = _behaviour == 'DEDUCTION';
    try {
      if (current == null) {
        await widget.repository.createLineType(
          code: _code.text,
          name: _name.text,
          behaviour: _behaviour,
          billsClient: deduction ? _billsClient : true,
        );
      } else {
        await widget.repository.updateLineType(
          current: current,
          code: _code.text,
          name: _name.text,
          billsClient: deduction ? _billsClient : current.billsClient,
          active: _active,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // Lays out the fields; the behaviour is locked once the type exists.
  @override
  Widget build(BuildContext context) {
    final editing = widget.lineType != null;
    return AppSheetScaffold(
      title: editing ? 'تعديل نوع بند' : 'نوع بند جديد',
      subtitle: 'التعديل بيأثر على السطور الجديدة بس',
      closeEnabled: !_saving,
      onClose: () => Navigator.pop(context, false),
      footer: AppSheetActions(
        primaryLabel: 'حفظ',
        busy: _saving,
        onPrimary: _save,
        secondaryLabel: 'إلغاء',
        onSecondary: () => Navigator.pop(context, false),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ...[
              MessagePanel(message: _error!),
              const SizedBox(height: AppSpace.sm),
            ],
            AppTextField(
              label: 'الكود',
              required: true,
              controller: _code,
              enabled: !_saving,
              autofocus: !editing,
              validator: _required,
            ),
            const SizedBox(height: 12),
            AppTextField(
              label: 'الاسم',
              required: true,
              controller: _name,
              enabled: !_saving,
              textInputAction: TextInputAction.done,
              validator: _required,
            ),
            const SizedBox(height: 12),
            AppSelect<String>(
              label: 'السلوك',
              value: _behaviour,
              enabled: !editing && !_saving,
              options: [
                for (final behaviour in const ['WORK', 'DEDUCTION'])
                  AppSelectOption(
                    value: behaviour,
                    label: _behaviourLabels[behaviour]!,
                  ),
              ],
              onChanged: (value) =>
                  setState(() => _behaviour = value ?? _behaviour),
            ),
            if (_behaviour == 'DEDUCTION') ...[
              const SizedBox(height: 12),
              AppSwitchTile(
                boxed: true,
                label: 'يوصل للعميل',
                hint: _billsClient
                    ? 'الخصم بيتخصم من المقاول والعميل'
                    : 'من المقاول بس، والفرق في الأرباح «خصومات على المقاول»',
                value: _billsClient,
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _billsClient = value),
              ),
            ],
            if (editing) ...[
              const SizedBox(height: 12),
              AppSwitchTile(
                boxed: true,
                label: 'نشط',
                hint: _active
                    ? 'يظهر في المستخلصات الجديدة'
                    : 'مخفي من الجديد، والسطور القديمة بتفضل باسمه',
                value: _active,
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _active = value),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // A required field refuses blank text.
  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'هذا الحقل مطلوب' : null;
}
