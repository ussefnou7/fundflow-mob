import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_date_picker.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/app_toast.dart';
import '../data/work_orders_repository.dart';
import '../domain/work_order_models.dart';
import 'phase_parts.dart';

/// The bottom sheets of «أوامر العمل»: the order form, the phase form and the manager's
/// accept and return decisions. Each returns once the server has saved, or null on cancel.

// The latest day a work-order date picker offers.
final _lastPlannedDay = DateTime(DateTime.now().year + 5, 12, 31);

/// Opens the new-order form, or the edit form of [order]. [canChangeManager] is
/// WORK_ORDER_MANAGE; a manager editing their own order sees the manager fixed.
Future<WorkOrder?> showWorkOrderForm(
  BuildContext context, {
  required WorkOrdersRepository repository,
  required bool canChangeManager,
  WorkOrder? order,
}) => showAppSheet<WorkOrder>(
  context,
  tall: true,
  dismissible: false,
  builder: (_) => _WorkOrderForm(
    repository: repository,
    order: order,
    canChangeManager: canChangeManager,
  ),
);

class _WorkOrderForm extends StatefulWidget {
  // Holds what the order form needs.
  const _WorkOrderForm({
    required this.repository,
    required this.order,
    required this.canChangeManager,
  });

  final WorkOrdersRepository repository;
  final WorkOrder? order;
  final bool canChangeManager;

  // Creates the form state.
  @override
  State<_WorkOrderForm> createState() => _WorkOrderFormState();
}

class _WorkOrderFormState extends State<_WorkOrderForm> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.order?.title);
  late final _notes = TextEditingController(text: widget.order?.notes);
  late String _managerId = widget.order?.manager.id ?? '';
  late String _centerId = widget.order?.centerId ?? '';
  late bool _linkContract = widget.order?.contractId != null;
  late String _startDate = widget.order?.startDate ?? '';
  late String _dueDate = widget.order?.dueDate ?? '';
  String _templateId = '';

  List<WorkOrderPerson>? _people;
  WorkOrderLinkOptions? _links;
  List<PhaseTemplate> _templates = const [];
  Object? _loadError;
  String? _problem;
  bool _busy = false;

  bool get _creating => widget.order == null;

  // Loads the people, the centres and, on create, the templates.
  @override
  void initState() {
    super.initState();
    _loadChoices();
  }

  // Frees the text controllers.
  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  // Reads the form's choices in parallel; a failure shows in place of the form.
  Future<void> _loadChoices() async {
    try {
      final people = widget.repository.people();
      final links = widget.repository.linkOptions();
      final templates = _creating && widget.canChangeManager
          ? widget.repository.templates()
          : Future.value(const <PhaseTemplate>[]);
      final loadedPeople = await people;
      final loadedLinks = await links;
      final loadedTemplates = await templates;
      if (!mounted) return;
      setState(() {
        _people = loadedPeople;
        _links = loadedLinks;
        _templates = loadedTemplates.where((t) => t.active).toList();
      });
    } catch (error) {
      if (mounted) setState(() => _loadError = error);
    }
  }

  WorkOrderCenterOption? get _centre =>
      _links?.centers.where((c) => c.id == _centerId).firstOrNull;

  /// The centre's contract, when it is free for this order.
  WorkOrderContractOption? get _linkableContract {
    final contract = _centre?.contract;
    if (_links?.contractsShown != true || contract == null) return null;
    final takenByAnother =
        contract.workOrderId != null &&
        contract.workOrderId != widget.order?.id;
    return takenByAnother ? null : contract;
  }

  /// A manager without contract access keeps the contract someone else linked.
  bool get _keepsHiddenContract =>
      widget.order?.contractId != null && _links?.contractsShown != true;

  // Validates, sends the order and closes the sheet with the saved order.
  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final linkedContract = _linkContract ? _linkableContract : null;
    final contractId = _keepsHiddenContract
        ? widget.order!.contractId
        : linkedContract?.id;
    final dueComesFromContract = contractId != null;
    if (_startDate.isEmpty) {
      setState(() => _problem = 'حدّد تاريخ البدء.');
      return;
    }
    if (_dueDate.isEmpty && !dueComesFromContract) {
      setState(
        () => _problem = 'حدّد تاريخ التسليم، أو اربط الأمر بعقد يؤخذ منه.',
      );
      return;
    }
    final input = WorkOrderInput(
      title: _title.text,
      centerId: contractId == null && _centerId.isNotEmpty ? _centerId : null,
      contractId: contractId,
      managerId: _managerId,
      startDate: _startDate,
      dueDate: _dueDate.isEmpty ? null : _dueDate,
      notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      templateId: _templateId.isEmpty ? null : _templateId,
    );
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final saved = _creating
          ? await widget.repository.create(input)
          : await widget.repository.update(widget.order!, input);
      if (mounted) Navigator.pop(context, saved);
    } catch (error) {
      if (mounted) setState(() => _problem = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // Lays out the form, or a skeleton while its choices load.
  @override
  Widget build(BuildContext context) {
    return AppSheetScaffold(
      title: _creating ? 'أمر عمل جديد' : 'تعديل أمر العمل',
      subtitle: widget.order?.documentNo,
      closeEnabled: !_busy,
      footer: AppSheetActions(
        primaryLabel: 'حفظ',
        busy: _busy,
        busyLabel: 'جارٍ الحفظ',
        onPrimary: _people == null || _busy ? null : _save,
        secondaryLabel: 'إلغاء',
        onSecondary: _busy ? null : () => Navigator.pop(context),
      ),
      child: _loadError != null
          ? AppErrorPanel(
              error: _loadError,
              onRetry: () {
                setState(() => _loadError = null);
                _loadChoices();
              },
            )
          : _people == null
          ? const AppSkeletonList(rows: 5)
          : Form(key: _formKey, child: _fields(context)),
    );
  }

  // The form's fields in the prototype's order.
  Widget _fields(BuildContext context) {
    final contract = _linkableContract;
    final takenContract = _centre?.contract != null && contract == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          label: 'العنوان',
          hint: 'مثال: تصميم فيلا التجمع',
          controller: _title,
          required: true,
          maxLength: 200,
          validator: (value) =>
              (value ?? '').trim().isEmpty ? 'العنوان مطلوب' : null,
        ),
        const SizedBox(height: 10),
        if (!_keepsHiddenContract) ...[
          AppSelect<String>(
            label: 'المركز',
            value: _centerId,
            placeholder: 'اختياري — بدون مركز',
            options: [
              const AppSelectOption(value: '', label: '(اختياري) بدون مركز'),
              for (final centre in _links!.centers)
                AppSelectOption(
                  value: centre.id,
                  label: centre.name,
                  subtitle: centre.code,
                ),
            ],
            onChanged: (value) => setState(() {
              _centerId = value ?? '';
              _linkContract = false;
            }),
          ),
          if (contract != null) ...[
            const SizedBox(height: 8),
            AppCheckTile(
              label: 'ربط عقد المركز ${contract.contractNo}',
              hint:
                  'يظهر تحصيله في صفحة الأمر، ويؤخذ التسليم من نهايته إن تُرك فارغًا',
              value: _linkContract,
              onChanged: (value) => setState(() => _linkContract = value),
            ),
          ] else if (takenContract && _links!.contractsShown) ...[
            const SizedBox(height: 6),
            const PhaseHint(
              'عقد هذا المركز مربوط بأمر عمل آخر.',
              icon: LucideIcons.info,
            ),
          ],
          const SizedBox(height: 10),
        ],
        AppSelect<String>(
          label: 'مدير الأمر',
          value: _managerId.isEmpty ? null : _managerId,
          enabled: widget.canChangeManager,
          options: [
            for (final person in _people!)
              AppSelectOption(
                value: person.id,
                label: person.display,
                subtitle: person.code,
              ),
          ],
          validator: (value) =>
              (value ?? '').isEmpty ? 'اختر مدير الأمر' : null,
          onChanged: (value) => setState(() => _managerId = value ?? ''),
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppDateField(
                label: 'البدء',
                required: true,
                value: _startDate,
                firstDate: DateTime(2020),
                lastDate: _lastPlannedDay,
                onChanged: (value) => setState(() => _startDate = value),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: AppDateField(
                label: _linkContract ? 'التسليم — اختياري' : 'التسليم',
                required: !_linkContract,
                value: _dueDate,
                firstDate: DateTime(2020),
                lastDate: _lastPlannedDay,
                onClear: () => setState(() => _dueDate = ''),
                onChanged: (value) => setState(() => _dueDate = value),
              ),
            ),
          ],
        ),
        if (_creating && _templates.isNotEmpty) ...[
          const SizedBox(height: 10),
          AppSelect<String>(
            label: 'قالب المراحل',
            value: _templateId,
            options: [
              const AppSelectOption(value: '', label: '(اختياري) بدون قالب'),
              for (final template in _templates)
                AppSelectOption(
                  value: template.id,
                  label: template.name,
                  subtitle: '${template.phaseCount} مراحل',
                ),
            ],
            onChanged: (value) => setState(() => _templateId = value ?? ''),
          ),
        ],
        const SizedBox(height: 10),
        AppTextField(
          label: 'ملاحظات',
          hint: 'اختياري',
          controller: _notes,
          minLines: 3,
          maxLines: 5,
          maxLength: 2000,
        ),
        if (_problem != null) ...[
          const SizedBox(height: 10),
          AppNotice(
            message: _problem!,
            icon: LucideIcons.circleAlert,
            tone: AppTone.danger,
          ),
        ],
      ],
    );
  }
}

/// Opens the new-phase form of [order], or the edit form of [phase]. Returns true once saved.
Future<bool> showPhaseForm(
  BuildContext context, {
  required WorkOrdersRepository repository,
  required WorkOrder order,
  WorkOrderPhase? phase,
}) async =>
    await showAppSheet<bool>(
      context,
      tall: true,
      dismissible: false,
      builder: (_) =>
          _PhaseForm(repository: repository, order: order, phase: phase),
    ) ==
    true;

class _PhaseForm extends StatefulWidget {
  // Holds what the phase form needs.
  const _PhaseForm({
    required this.repository,
    required this.order,
    required this.phase,
  });

  final WorkOrdersRepository repository;
  final WorkOrder order;
  final WorkOrderPhase? phase;

  // Creates the form state.
  @override
  State<_PhaseForm> createState() => _PhaseFormState();
}

class _PhaseFormState extends State<_PhaseForm> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.phase?.title);
  late String _responsibleId = widget.phase?.responsible?.id ?? '';
  late String _plannedStart =
      widget.phase?.plannedStart ?? _dayAfterLastPhase();
  late String _plannedDue = widget.phase?.plannedDue ?? '';
  List<WorkOrderPerson>? _people;
  Object? _loadError;
  String? _problem;
  bool _busy = false;

  // A new phase starts the day after the last phase is due, or on the order's start.
  String _dayAfterLastPhase() {
    final lastDue = DateTime.tryParse(
      widget.order.phases.lastOrNull?.plannedDue ?? '',
    );
    if (lastDue == null) return widget.order.startDate;
    final next = lastDue.add(const Duration(days: 1));
    String two(int part) => part.toString().padLeft(2, '0');
    return '${next.year}-${two(next.month)}-${two(next.day)}';
  }

  // Loads the people who may take a phase.
  @override
  void initState() {
    super.initState();
    _loadPeople();
  }

  // Frees the title controller.
  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  // Reads the candidates; a failure shows in place of the form.
  Future<void> _loadPeople() async {
    try {
      final people = await widget.repository.people();
      if (mounted) setState(() => _people = people);
    } catch (error) {
      if (mounted) setState(() => _loadError = error);
    }
  }

  // Validates, sends the phase and closes the sheet.
  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_plannedStart.isEmpty || _plannedDue.isEmpty) {
      setState(() => _problem = 'حدّد البداية المخططة والميعاد.');
      return;
    }
    final input = PhaseInput(
      title: _title.text,
      responsibleId: _responsibleId.isEmpty ? null : _responsibleId,
      plannedStart: _plannedStart,
      plannedDue: _plannedDue,
    );
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final phase = widget.phase;
      if (phase == null) {
        await widget.repository.addPhase(widget.order, input);
      } else {
        await widget.repository.updatePhase(phase, input);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _problem = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // Lays out the phase form.
  @override
  Widget build(BuildContext context) {
    final editing = widget.phase != null;
    return AppSheetScaffold(
      title: editing ? 'تعديل المرحلة' : 'مرحلة جديدة',
      subtitle: widget.order.title,
      closeEnabled: !_busy,
      footer: AppSheetActions(
        primaryLabel: 'حفظ',
        busy: _busy,
        busyLabel: 'جارٍ الحفظ',
        onPrimary: _people == null || _busy ? null : _save,
        secondaryLabel: 'إلغاء',
        onSecondary: _busy ? null : () => Navigator.pop(context),
      ),
      child: _loadError != null
          ? AppErrorPanel(
              error: _loadError,
              onRetry: () {
                setState(() => _loadError = null);
                _loadPeople();
              },
            )
          : _people == null
          ? const AppSkeletonList(rows: 3)
          : Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTextField(
                    label: 'اسم المرحلة',
                    hint: 'مثال: الإنشائي',
                    controller: _title,
                    required: true,
                    maxLength: 200,
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? 'اسم المرحلة مطلوب'
                        : null,
                  ),
                  const SizedBox(height: 10),
                  AppSelect<String>(
                    label: 'المسؤول',
                    value: _responsibleId,
                    options: [
                      const AppSelectOption(
                        value: '',
                        label: '(اختياري) بدون مسؤول',
                      ),
                      for (final person in _people!)
                        AppSelectOption(
                          value: person.id,
                          label: person.display,
                          subtitle: person.code,
                        ),
                    ],
                    onChanged: (value) =>
                        setState(() => _responsibleId = value ?? ''),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: AppDateField(
                          label: 'البداية المخططة',
                          required: true,
                          value: _plannedStart,
                          firstDate: DateTime(2020),
                          lastDate: _lastPlannedDay,
                          onChanged: (value) =>
                              setState(() => _plannedStart = value),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AppDateField(
                          label: 'الميعاد',
                          required: true,
                          value: _plannedDue,
                          firstDate: DateTime(2020),
                          lastDate: _lastPlannedDay,
                          onChanged: (value) =>
                              setState(() => _plannedDue = value),
                        ),
                      ),
                    ],
                  ),
                  if (!editing) ...[
                    const SizedBox(height: 10),
                    const PhaseHint(
                      'تُضاف في آخر المراحل. الترتيب والحذف من الويب.',
                      icon: LucideIcons.info,
                    ),
                  ],
                  if (_problem != null) ...[
                    const SizedBox(height: 10),
                    AppNotice(
                      message: _problem!,
                      icon: LucideIcons.circleAlert,
                      tone: AppTone.danger,
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

/// Asks the manager to accept [phase]; the next phase may then start. Returns true once accepted.
Future<bool> confirmAcceptPhase(
  BuildContext context, {
  required WorkOrdersRepository repository,
  required WorkOrderPhase phase,
  required WorkOrderPhase? nextPhase,
}) async {
  final next = nextPhase == null
      ? 'وبقبولها تكتمل مراحل الأمر.'
      : 'وتصبح المرحلة التالية «${nextPhase.title}» قابلة للبدء'
            '${nextPhase.responsible == null ? '' : '، ويصل إشعار لـ${nextPhase.responsible!.display}'}.';
  final confirmed = await showAppConfirm(
    context,
    title: 'قبول المرحلة',
    message:
        '«${phase.title}» سُلّمت ${workOrderMoment(phase.deliveredAt)}. '
        'بعد القبول تُغلق المرحلة، $next',
    confirmLabel: 'قبول',
    cancelLabel: 'تراجع',
    icon: LucideIcons.circleCheck,
  );
  if (!confirmed || !context.mounted) return false;
  try {
    await repository.accept(phase);
    return true;
  } catch (error) {
    if (context.mounted) showAppErrorToast(context, error);
    return false;
  }
}

/// Asks the manager for the reason and returns [phase] for rework. Returns true once returned.
Future<bool> showReturnPhaseSheet(
  BuildContext context, {
  required WorkOrdersRepository repository,
  required WorkOrderPhase phase,
}) async =>
    await showAppSheet<bool>(
      context,
      dismissible: false,
      builder: (_) => _ReturnSheet(repository: repository, phase: phase),
    ) ==
    true;

class _ReturnSheet extends StatefulWidget {
  // Holds the phase being returned.
  const _ReturnSheet({required this.repository, required this.phase});

  final WorkOrdersRepository repository;
  final WorkOrderPhase phase;

  // Creates the sheet state.
  @override
  State<_ReturnSheet> createState() => _ReturnSheetState();
}

class _ReturnSheetState extends State<_ReturnSheet> {
  final _reason = TextEditingController();
  String? _problem;
  bool _busy = false;

  // Frees the reason controller.
  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  // Sends the return with its reason and closes the sheet.
  Future<void> _send() async {
    if (_reason.text.trim().isEmpty) {
      setState(() => _problem = 'اكتب سبب الإعادة.');
      return;
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await widget.repository.returnForRework(widget.phase, _reason.text);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _problem = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // Lays out the reason field and its explanation.
  @override
  Widget build(BuildContext context) {
    return AppSheetScaffold(
      title: 'إعادة المرحلة للتعديل',
      subtitle: widget.phase.title,
      closeEnabled: !_busy,
      footer: AppSheetActions(
        primaryLabel: 'إعادة',
        primaryIcon: LucideIcons.undo2,
        busy: _busy,
        onPrimary: _busy ? null : _send,
        secondaryLabel: 'تراجع',
        onSecondary: _busy ? null : () => Navigator.pop(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            label: 'السبب',
            hint: 'ما الذي يحتاج تعديلًا؟',
            controller: _reason,
            required: true,
            autofocus: true,
            minLines: 4,
            maxLines: 6,
            maxLength: 1000,
          ),
          const SizedBox(height: AppSpace.xs),
          const PhaseHint(
            'ترجع المرحلة «قيد التنفيذ»، ويرى المسؤول السبب فوق زر التسليم. الملفات السابقة تبقى محفوظة.',
            icon: LucideIcons.info,
          ),
          if (_problem != null) ...[
            const SizedBox(height: 10),
            AppNotice(
              message: _problem!,
              icon: LucideIcons.circleAlert,
              tone: AppTone.danger,
            ),
          ],
        ],
      ),
    );
  }
}
