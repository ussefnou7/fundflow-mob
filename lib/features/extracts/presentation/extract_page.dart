import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/currency/company_currencies.dart';
import '../../../core/format/app_value.dart';
import '../../../core/navigation/app_page_route.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_document.dart';
import '../../../core/widgets/app_hero.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_toast.dart';
import '../../custody/domain/custody_models.dart' show shortDate;
import '../../workflow/data/workflow_repository.dart';
import '../../workflow/domain/workflow_models.dart';
import '../../workflow/presentation/document_approval.dart';
import '../../workflow/presentation/workflow_panel.dart';
import '../data/extract_repository.dart';
import '../domain/extract_models.dart';
import 'extract_access.dart';
import 'extract_form_page.dart';
import 'extract_format.dart';
import 'extract_item_sheets.dart';
import 'extract_rows.dart';
import 'measurement_entry_page.dart';
import 'measurement_review_page.dart';

/// Opens one extract; answers whether anything on it changed, so the opener
/// knows to reload. Without [permissions] the page only reads.
Future<bool> openExtractPage(
  BuildContext context, {
  required ExtractRepository repository,
  required String extractId,
  Set<String> permissions = const {},
  WorkflowRepository? workflow,
  ExtractOptions? options,
}) async {
  var changed = false;
  await Navigator.of(context).push(
    AppPageRoute<void>(
      builder: (_) => ExtractPage(
        repository: repository,
        extractId: extractId,
        access: ExtractAccess(permissions),
        workflow: workflow,
        options: options,
        onChanged: () => changed = true,
      ),
    ),
  );
  return changed;
}

/// One extract in full: what is due, what waits for a decision, its items,
/// and the reader's next step fixed at the bottom.
class ExtractPage extends StatefulWidget {
  // Loads the extract itself, since lists carry its summary only.
  const ExtractPage({
    super.key,
    required this.repository,
    required this.extractId,
    required this.access,
    required this.onChanged,
    this.workflow,
    this.options,
  });

  final ExtractRepository repository;
  final String extractId;
  final ExtractAccess access;

  /// Tells the opener that its list is out of date.
  final VoidCallback onChanged;

  /// Decides through the approval engine; without it the extract's own review
  /// is used.
  final WorkflowRepository? workflow;

  /// The form choices when the opener has them; loaded on first need if not.
  final ExtractOptions? options;

  /// Creates the page's state.
  @override
  State<ExtractPage> createState() => _ExtractPageState();
}

class _ExtractPageState extends State<ExtractPage> {
  ContractorExtract? _extract;
  WorkflowState? _approval;

  /// Where each waiting measurement stands, by its batch.
  Map<String, WorkflowState> _measurementApprovals = const {};
  Object? _error, _approvalError;
  bool _busy = false;
  late ExtractOptions? _options = widget.options;

  ExtractAccess get _access => widget.access;

  /// Loads the extract as soon as the page opens.
  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Loads the extract first, then its approvals, so a decision is never
  /// offered before what it is about.
  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final extract = await widget.repository.get(widget.extractId);
      if (!mounted) return;
      setState(() => _extract = extract);
      await _loadApprovals(extract);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  /// Reads the extract's own approval while it waits, and that of each
  /// measurement waiting on it once approved.
  Future<void> _loadApprovals(ContractorExtract extract) async {
    final workflow = widget.workflow;
    if (workflow == null) return;
    setState(() => _approvalError = null);
    try {
      final approval = extract.status == 'PENDING'
          ? await workflow.state('CONTRACTOR_EXTRACT', extract.id)
          : null;
      final batchIds = [
        for (final waiting in extract.pendingMeasurements) ?waiting.batchId,
      ];
      final states = await Future.wait([
        for (final batchId in batchIds)
          workflow.state('MEASUREMENT_BATCH', batchId),
      ]);
      if (!mounted) return;
      setState(() {
        _approval = approval;
        _measurementApprovals = Map.fromIterables(batchIds, states);
      });
    } catch (error) {
      if (mounted) setState(() => _approvalError = error);
    }
  }

  /// Runs one write, reloads the page and says what happened.
  Future<void> _run(Future<void> Function() write, String message) async {
    setState(() => _busy = true);
    try {
      await write();
      widget.onChanged();
      if (!mounted) return;
      showAppToast(context, message, tone: AppTone.success);
      await _load();
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Runs the decision on the extract, then closes the page as purchasing
  /// documents do; a refusal keeps it open.
  Future<void> _decideAndClose(
    Future<void> Function() write,
    String message,
  ) async {
    setState(() => _busy = true);
    try {
      await write();
      widget.onChanged();
      if (!mounted) return;
      showAppToast(context, message, tone: AppTone.success);
      Navigator.pop(context);
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Confirms the engine's action with its comment, then sends it.
  Future<void> _decide(WorkflowAction action) async {
    final extract = _extract!;
    final comment = await askWorkflowComment(
      context,
      action,
      subject: 'مستخلص ${extract.extractNo} · ${extract.contractorName}',
    );
    if (comment == null || !mounted) return;
    await _decideAndClose(
      () => widget.workflow!.act(
        docType: 'CONTRACTOR_EXTRACT',
        docId: extract.id,
        action: action.code,
        comment: comment,
      ),
      switch (action.code) {
        'APPROVE' => 'تم اعتماد المستخلص',
        'REJECT' => 'تم رفض المستخلص',
        'WITHDRAW' => 'تم سحب المستخلص',
        _ => 'تم تنفيذ الإجراء',
      },
    );
  }

  /// Decides without the engine; a rejection needs its reason.
  Future<void> _reviewDirectly({required bool approve}) async {
    String? reason;
    if (!approve) {
      reason = await showAppReasonSheet(
        context,
        title: 'رفض المستخلص',
        confirmLabel: 'تأكيد الرفض',
        label: 'سبب الرفض',
      );
      if (reason == null || !mounted) return;
    }
    await _decideAndClose(
      () => widget.repository.review(
        extract: _extract!,
        decision: approve ? 'APPROVED' : 'REJECTED',
        reason: reason,
      ),
      approve ? 'تم اعتماد المستخلص' : 'تم رفض المستخلص',
    );
  }

  /// The form choices, loaded once; null after telling why they failed.
  Future<ExtractOptions?> _loadOptions() async {
    if (_options != null) return _options;
    try {
      return _options = await widget.repository.options();
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
      return null;
    }
  }

  /// Opens the form on this extract and shows the saved values on return.
  Future<void> _edit() async {
    final options = await _loadOptions();
    if (options == null || !mounted) return;
    final saved = await Navigator.of(context).push(
      AppPageRoute<bool>(
        builder: (_) => ExtractFormPage(
          repository: widget.repository,
          options: options,
          canSetClientRate: _access.clientPrice,
          extract: _extract,
        ),
      ),
    );
    if (saved != true || !mounted) return;
    widget.onChanged();
    await _load();
  }

  /// Opens the measurement of the lines free to measure.
  Future<void> _measure() async {
    final sent = await Navigator.of(context).push(
      AppPageRoute<bool>(
        builder: (_) => MeasurementEntryPage(
          repository: widget.repository,
          extract: _extract!,
        ),
      ),
    );
    if (sent != true || !mounted) return;
    widget.onChanged();
    await _load();
  }

  /// Adds a priced line that waits for review, whoever adds it.
  Future<void> _addItem() async {
    final options = await _loadOptions();
    if (options == null || !mounted) return;
    final item = await showAppSheet<AddedExtractItemInput>(
      context,
      tall: true,
      builder: (_) => AddExtractItemSheet(units: options.units),
    );
    if (item == null || !mounted) return;
    await _run(
      () => widget.repository.addItem(extractId: widget.extractId, item: item),
      'تم إرسال البند للاعتماد',
    );
  }

  /// Decides one added item with its price; rejecting removes the line, so it
  /// is confirmed first.
  Future<void> _reviewItem(ExtractItem item) async {
    final options = await _loadOptions();
    if (options == null || !mounted) return;
    final decision = await showAppSheet<AddedItemDecision>(
      context,
      builder: (_) => ReviewExtractItemSheet(
        item: item,
        canSetClientRate:
            _access.clientPrice && options.operations.twoPricesEnabled,
      ),
    );
    if (decision == null || !mounted) return;
    if (!decision.approved) {
      final confirmed = await showAppConfirm(
        context,
        title: 'رفض البند المضاف',
        message: 'سيُحذف البند من المستخلص. هل تريد المتابعة؟',
        confirmLabel: 'تأكيد الرفض',
        danger: true,
      );
      if (!confirmed || !mounted) return;
    }
    await _run(
      () => widget.repository.reviewItem(
        extractId: widget.extractId,
        itemId: item.id,
        decision: decision.approved ? 'APPROVED' : 'REJECTED',
        rate: decision.rate,
        clientRate: decision.clientRate,
      ),
      decision.approved ? 'تم اعتماد البند' : 'تم رفض البند',
    );
  }

  /// Opens the changed lines of one waiting measurement.
  Future<void> _openMeasurement(PendingMeasurement waiting) async {
    final decided = await openMeasurementReview(
      context,
      repository: widget.repository,
      extractId: widget.extractId,
      batchId: waiting.batchId,
      access: _access,
      workflow: widget.workflow,
    );
    if (!decided || !mounted) return;
    widget.onChanged();
    await _load();
  }

  bool get _approved => _extract?.status == 'APPROVED';

  bool get _canMeasure =>
      _approved && _access.measure && measurableItems(_extract!).isNotEmpty;

  /// Engine actions the footer has no room for, such as withdrawing.
  List<WorkflowAction> get _otherActions {
    final actions = _approval?.actions ?? const <WorkflowAction>[];
    final shown = {
      DocumentApprovalActions.primaryOf(actions),
      DocumentApprovalActions.secondaryOf(actions),
    };
    return [
      for (final action in actions)
        if (!shown.contains(action)) action,
    ];
  }

  /// What the ⋮ menu offers this reader now.
  List<AppChoice<VoidCallback>> get _menu {
    final extract = _extract;
    if (extract == null) return const [];
    return [
      if (_access.create && extract.financialsVisible)
        AppChoice(_edit, 'تعديل المستخلص', icon: LucideIcons.pencil),
      if (_canMeasure)
        AppChoice(_measure, 'تسجيل حصر', icon: LucideIcons.ruler),
      if (_approved && _access.addItem)
        AppChoice(_addItem, 'إضافة بند', icon: LucideIcons.plus),
      for (final action in _otherActions)
        AppChoice(() => _decide(action), workflowActionLabel(action)),
    ];
  }

  /// Runs what the reader picks from the ⋮ menu.
  Future<void> _openMenu() async {
    final run = await showAppChoiceSheet<VoidCallback>(
      context,
      title: 'إجراءات المستخلص',
      choices: _menu,
    );
    if (run != null && mounted) run();
  }

  /// The decision when it is this reader's, or the engineer's measurement.
  Widget? _footer() {
    final extract = _extract;
    if (extract == null) return null;
    final actions = _approval?.actions ?? const <WorkflowAction>[];
    if (actions.isNotEmpty) {
      return DocumentApprovalActions(
        actions: actions,
        busy: _busy,
        onAction: _decide,
      );
    }
    final reviewsDirectly =
        widget.workflow == null &&
        extract.status == 'PENDING' &&
        _access.approve;
    if (reviewsDirectly) {
      return AppSheetActions(
        primaryLabel: 'اعتماد المستخلص',
        primaryIcon: LucideIcons.check,
        busy: _busy,
        busyLabel: 'جارٍ التنفيذ…',
        onPrimary: () => _reviewDirectly(approve: true),
        secondaryLabel: 'رفض',
        secondaryDestructive: true,
        onSecondary: () => _reviewDirectly(approve: false),
      );
    }
    // Measuring is why the engineer opens the page; an approver has it in the
    // menu, below the decisions.
    if (_canMeasure && !_access.approve) {
      return AppSheetActions(
        primaryLabel: 'تسجيل حصر',
        primaryIcon: LucideIcons.ruler,
        busy: _busy,
        onPrimary: _measure,
      );
    }
    return null;
  }

  /// Lays the extract out in reading order over its fixed action.
  @override
  Widget build(BuildContext context) {
    final extract = _extract;
    return AppDetailScaffold(
      title: extract?.contractorName ?? 'المستخلص',
      subtitle: extract == null
          ? null
          : '${extract.centerName} · مستخلص ${extract.extractNo}',
      actions: [
        if (extract != null) extractStatusTag(extract.status),
        if (_menu.isNotEmpty && !_busy)
          AppEditButton(
            tooltip: 'إجراءات المستخلص',
            icon: LucideIcons.ellipsisVertical,
            onPressed: _openMenu,
          ),
      ],
      footer: _footer(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (_error != null)
              AppErrorPanel(error: _error, onRetry: _load)
            else if (extract == null)
              const AppSkeletonList(rows: 3)
            else
              ..._content(extract),
          ],
        ),
      ),
    );
  }

  /// Rejection reason, amounts, what waits, items, note, then the approval.
  List<Widget> _content(ContractorExtract extract) => [
    if (extract.status == 'REJECTED' &&
        extract.rejectionReason?.isNotEmpty == true) ...[
      AppNotice(
        title: 'سبب الرفض',
        message: extract.rejectionReason!,
        icon: LucideIcons.circleX,
        tone: AppTone.danger,
      ),
      const SizedBox(height: 12),
    ],
    if (extract.financialsVisible) ...[
      _amounts(extract),
      const SizedBox(height: 12),
    ],
    for (final waiting in extract.pendingMeasurements) ...[
      _measurementTile(extract, waiting),
      const SizedBox(height: 12),
    ],
    if (_access.approve)
      for (final item in extract.items)
        if (item.status == 'PENDING') ...[
          AppAttentionTile(
            key: ValueKey('added-item-${item.id}'),
            title: 'بند مضاف بانتظار قرارك',
            note: item.description,
            icon: LucideIcons.listPlus,
            onTap: () => _reviewItem(item),
          ),
          const SizedBox(height: 12),
        ],
    Row(
      children: [
        Expanded(
          child: Text(
            'البنود (${extract.items.length})',
            style: context.text.section,
          ),
        ),
        Text(
          'بتاريخ ${shortDate(extract.extractDate)}',
          style: context.text.caption,
        ),
      ],
    ),
    const SizedBox(height: 8),
    AppRecordList(
      key: const ValueKey('extract-items-list'),
      children: [
        for (final item in extract.items)
          ExtractItemRow(item: item, showAmounts: extract.financialsVisible),
      ],
    ),
    if (extract.note?.isNotEmpty == true) ...[
      const SizedBox(height: 12),
      AppNotice(
        title: 'ملاحظات',
        message: extract.note!,
        tone: AppTone.neutral,
        icon: LucideIcons.stickyNote,
      ),
    ],
    if (widget.workflow != null &&
        (extract.status == 'PENDING' || _approvalError != null)) ...[
      const SizedBox(height: 12),
      DocumentApprovalTile(
        state: _approval,
        error: _approvalError,
        onRetry: () => _loadApprovals(extract),
      ),
    ],
  ];

  /// What is due once approved; before that, what the extract is worth when
  /// complete, since nothing is due yet.
  Widget _amounts(ContractorExtract extract) {
    final currency = CompanyCurrencyScope.labelOf(context);
    AppValue extractAmount(String? amount) =>
        AppValue.money(amount ?? '0', currency: currency);
    if (!_approved) {
      return AppHero(
        label: 'القيمة عند تمام الإنجاز',
        value: extractAmount(extract.valueAtCompletion),
      );
    }
    return AppHero(
      label: 'المستحق حتى الآن',
      value: extractAmount(extract.net),
      metrics: [
        AppMetric('المسدد', extractAmount(extract.settled)),
        AppMetric('المتبقي', extractAmount(extract.outstanding)),
      ],
    );
  }

  /// One waiting measurement: whose turn it is and what it changes.
  Widget _measurementTile(
    ContractorExtract extract,
    PendingMeasurement waiting,
  ) {
    final approval = _measurementApprovals[waiting.batchId];
    final decidesInEngine =
        approval?.actions.any((action) => action.code == 'APPROVE') ?? false;
    final decidesDirectly =
        _access.approve && (widget.workflow == null || waiting.batchId == null);
    final lines = extractLineCount(waiting.lineCount);
    final change = waiting.change;
    return AppAttentionTile(
      key: ValueKey('measurement-${waiting.batchId}'),
      title: decidesInEngine || decidesDirectly
          ? 'حصر بانتظار قرارك'
          : 'حصر بانتظار الاعتماد',
      note: change == null
          ? lines
          : extractDecreases(change)
          ? '$lines، ينقص المستحق ${extractMoney(change).replaceFirst('-', '')}'
          : '$lines، يزيد المستحق ${extractMoney(change)}',
      icon: LucideIcons.ruler,
      onTap: () => _openMeasurement(waiting),
    );
  }
}
