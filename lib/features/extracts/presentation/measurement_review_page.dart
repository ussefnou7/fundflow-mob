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
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_toast.dart';
import '../../workflow/data/workflow_repository.dart';
import '../../workflow/domain/workflow_models.dart';
import '../../workflow/presentation/document_approval.dart';
import '../../workflow/presentation/workflow_panel.dart';
import '../data/extract_repository.dart';
import '../domain/extract_models.dart';
import 'extract_access.dart';
import 'extract_format.dart';
import 'extract_rows.dart';

/// Opens one waiting measurement; answers whether it was decided.
Future<bool> openMeasurementReview(
  BuildContext context, {
  required ExtractRepository repository,
  required String extractId,
  required String? batchId,
  required ExtractAccess access,
  WorkflowRepository? workflow,
}) async =>
    await Navigator.of(context).push(
      AppPageRoute<bool>(
        builder: (_) => MeasurementReviewPage(
          repository: repository,
          extractId: extractId,
          batchId: batchId,
          access: access,
          workflow: workflow,
        ),
      ),
    ) ??
    false;

/// One waiting measurement on its own page: what becomes due, only the lines
/// it changes, and the decision fixed at the bottom. It is decided whole.
class MeasurementReviewPage extends StatefulWidget {
  // A null [batchId] means the measurements recorded before batches.
  const MeasurementReviewPage({
    super.key,
    required this.repository,
    required this.extractId,
    required this.batchId,
    required this.access,
    this.workflow,
  });

  final ExtractRepository repository;
  final String extractId;
  final String? batchId;
  final ExtractAccess access;
  final WorkflowRepository? workflow;

  /// Creates the page's state.
  @override
  State<MeasurementReviewPage> createState() => _MeasurementReviewPageState();
}

class _MeasurementReviewPageState extends State<MeasurementReviewPage> {
  ContractorExtract? _extract;
  WorkflowState? _approval;
  Object? _error, _approvalError;
  bool _busy = false;

  /// Only a batch goes through the approval engine.
  bool get _hasWorkflow => widget.workflow != null && widget.batchId != null;

  /// Loads the measurement as soon as the page opens.
  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Loads the extract with its waiting figures, then where the approval
  /// stands.
  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final extract = await widget.repository.get(widget.extractId);
      if (!mounted) return;
      setState(() => _extract = extract);
      await _loadApproval();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  /// Reads the batch's approval and the actions this reader has on it.
  Future<void> _loadApproval() async {
    if (!_hasWorkflow) return;
    setState(() => _approvalError = null);
    try {
      final approval = await widget.workflow!.state(
        'MEASUREMENT_BATCH',
        widget.batchId!,
      );
      if (mounted) setState(() => _approval = approval);
    } catch (error) {
      if (mounted) setState(() => _approvalError = error);
    }
  }

  /// The lines this measurement changes.
  List<ExtractItem> get _lines => [
    for (final item in _extract?.items ?? const <ExtractItem>[])
      if (item.pendingMeasurementId != null &&
          item.pendingBatchId == widget.batchId)
        item,
  ];

  /// The server's totals of this measurement; null once it is decided.
  PendingMeasurement? get _waiting => _extract?.pendingMeasurements
      .where((waiting) => waiting.batchId == widget.batchId)
      .firstOrNull;

  /// Runs the decision and closes with a message; a refusal keeps the page.
  Future<void> _decideAndClose(
    Future<void> Function() write,
    String message,
  ) async {
    setState(() => _busy = true);
    try {
      await write();
      if (!mounted) return;
      showAppToast(context, message, tone: AppTone.success);
      Navigator.pop(context, true);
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
      subject:
          'حصر مستخلص ${extract.extractNo} · ${extract.contractorName}، ${extractLineCount(_lines.length)}',
    );
    if (comment == null || !mounted) return;
    await _decideAndClose(
      () => widget.workflow!.act(
        docType: 'MEASUREMENT_BATCH',
        docId: widget.batchId!,
        action: action.code,
        comment: comment,
      ),
      switch (action.code) {
        'APPROVE' => 'تم اعتماد الحصر',
        'REJECT' => 'تم رفض الحصر',
        'WITHDRAW' => 'تم سحب الحصر',
        _ => 'تم تنفيذ الإجراء',
      },
    );
  }

  /// Decides measurements that have no batch in the engine.
  Future<void> _reviewDirectly({required bool approve}) async {
    if (!approve) {
      final confirmed = await showAppConfirm(
        context,
        title: 'رفض الحصر',
        message: 'تبقى نسب الإنجاز والكميات كما هي. هل تريد المتابعة؟',
        confirmLabel: 'تأكيد الرفض',
        danger: true,
      );
      if (!confirmed || !mounted) return;
    }
    await _decideAndClose(
      () => widget.repository.reviewMeasurements(
        extractId: widget.extractId,
        ids: [for (final line in _lines) line.pendingMeasurementId!],
        decision: approve ? 'APPROVED' : 'REJECTED',
      ),
      approve ? 'تم اعتماد الحصر' : 'تم رفض الحصر',
    );
  }

  /// The actions the footer has no room for, such as withdrawing.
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

  /// Offers the remaining actions in a short list.
  Future<void> _openOtherActions() async {
    final action = await showAppChoiceSheet<WorkflowAction>(
      context,
      title: 'إجراءات أخرى',
      choices: [
        for (final action in _otherActions)
          AppChoice(action, workflowActionLabel(action)),
      ],
    );
    if (action != null && mounted) await _decide(action);
  }

  /// The decision, only when it is this reader's to take.
  Widget? _footer() {
    if (_lines.isEmpty) return null;
    if (_hasWorkflow) {
      final actions = _approval?.actions ?? const <WorkflowAction>[];
      return actions.isEmpty
          ? null
          : DocumentApprovalActions(
              actions: actions,
              busy: _busy,
              onAction: _decide,
            );
    }
    if (!widget.access.approve) return null;
    return AppSheetActions(
      primaryLabel: 'اعتماد الحصر',
      primaryIcon: LucideIcons.check,
      busy: _busy,
      busyLabel: 'جارٍ التنفيذ…',
      onPrimary: () => _reviewDirectly(approve: true),
      secondaryLabel: 'رفض',
      secondaryDestructive: true,
      onSecondary: () => _reviewDirectly(approve: false),
    );
  }

  /// Lays the measurement out over its decision.
  @override
  Widget build(BuildContext context) {
    final extract = _extract;
    return AppDetailScaffold(
      title: 'مراجعة الحصر',
      subtitle: extract == null
          ? null
          : '${extract.contractorName} · مستخلص ${extract.extractNo}',
      actions: [
        if (_otherActions.isNotEmpty && !_busy)
          AppEditButton(
            tooltip: 'إجراءات أخرى',
            icon: LucideIcons.ellipsisVertical,
            onPressed: _openOtherActions,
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
            else if (_lines.isEmpty)
              const AppEmptyState(
                icon: LucideIcons.ruler,
                title: 'لا يوجد حصر معلّق',
                message: 'تم البت في هذا الحصر من قبل.',
              )
            else
              ..._content(extract),
          ],
        ),
      ),
    );
  }

  /// The effect on the due amount, the changed lines, then the approval.
  List<Widget> _content(ContractorExtract extract) {
    final waiting = _waiting;
    final change = waiting?.change;
    final decreases = extractDecreases(change);
    final currency = CompanyCurrencyScope.labelOf(context);
    return [
      if (waiting?.netAfter != null && change != null) ...[
        AppHero(
          label: 'المستحق بعد الاعتماد',
          value: AppValue.money(waiting!.netAfter!, currency: currency),
          metrics: [
            AppMetric(
              'المستحق الآن',
              AppValue.money(extract.net ?? '0', currency: currency),
            ),
            AppMetric(
              decreases ? 'النقص' : 'الزيادة',
              AppValue.money(change.replaceFirst('-', ''), currency: currency),
              needsAttention: decreases,
            ),
          ],
        ),
        const SizedBox(height: 14),
      ],
      Row(
        children: [
          Expanded(
            child: Text(
              'البنود المتغيرة (${_lines.length})',
              style: context.text.section,
            ),
          ),
          Text('من أصل ${extract.items.length}', style: context.text.caption),
        ],
      ),
      const SizedBox(height: 8),
      AppRecordList(
        children: [
          for (final line in _lines)
            MeasurementChangeRow(
              item: line,
              showAmounts: extract.financialsVisible,
            ),
        ],
      ),
      if (_hasWorkflow) ...[
        const SizedBox(height: 12),
        DocumentApprovalTile(
          state: _approval,
          error: _approvalError,
          onRetry: _loadApproval,
        ),
      ],
    ];
  }
}
