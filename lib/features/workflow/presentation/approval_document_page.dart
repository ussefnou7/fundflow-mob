import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_document.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_toast.dart';
import '../../scm/presentation/scm_document_labels.dart';
import '../data/workflow_repository.dart';
import '../domain/approval_document.dart';
import '../domain/workflow_models.dart';
import 'document_approval.dart';
import 'workflow_panel.dart';

/// One document read in full, then decided: its summary, every item, notes
/// and where the approval stands, over the actions the server allows.
/// Pops true once a decision is taken.
class ApprovalDocumentPage extends StatefulWidget {
  const ApprovalDocumentPage({
    super.key,
    required this.repository,
    required this.type,
    required this.id,
    required this.permissions,
    this.number,
    this.subject,
  });

  final WorkflowRepository repository;
  final ApprovalDocumentType type;
  final String id;
  final Set<String> permissions;

  /// The inbox's number, shown until the document arrives, and description.
  final String? number, subject;

  /// Creates the page's state.
  @override
  State<ApprovalDocumentPage> createState() => _ApprovalDocumentPageState();
}

class _ApprovalDocumentPageState extends State<ApprovalDocumentPage> {
  ApprovalDocument? _document;
  WorkflowState? _approval;
  Object? _error, _approvalError;
  bool _busy = false;

  /// Loads the document as soon as the page opens.
  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Loads the document first, then its approval: until every item is on
  /// screen there is no decision to take. A failed refresh takes it away too.
  Future<void> _load() async {
    setState(() {
      _error = null;
      _approval = null;
    });
    try {
      final document = await widget.repository.documents.document(
        widget.type,
        widget.id,
        subject: widget.subject,
        readsTreasuries: widget.permissions.contains('TREASURY_VIEW'),
      );
      if (!mounted) return;
      setState(() => _document = document);
      await _loadApproval();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  /// Reads where the approval stands and what this reader may do about it.
  Future<void> _loadApproval() async {
    setState(() => _approvalError = null);
    try {
      final approval = await widget.repository.state(
        widget.type.code,
        widget.id,
      );
      if (mounted) setState(() => _approval = approval);
    } catch (error) {
      if (mounted) setState(() => _approvalError = error);
    }
  }

  /// Confirms the decision with its comment and sends it. A refusal keeps the
  /// document open with the server's reason.
  Future<void> _decide(WorkflowAction action) async {
    final comment = await askWorkflowComment(
      context,
      action,
      subject: _decisionSubject(_document!),
    );
    if (comment == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repository.act(
        docType: widget.type.code,
        docId: widget.id,
        action: action.code,
        comment: comment,
      );
      if (!mounted) return;
      showAppToast(context, _doneMessage(action), tone: AppTone.success);
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// What the approver reads once the server accepted the action.
  String _doneMessage(WorkflowAction action) => switch (action.code) {
    'APPROVE' => 'تمت الموافقة',
    'REJECT' => 'تم الرفض',
    'WITHDRAW' => 'تم سحب المستند',
    _ => 'تم تنفيذ الإجراء',
  };

  /// Names the document, and its value when the reader may see it.
  String _decisionSubject(ApprovalDocument document) {
    final name = '${widget.type.title} ${document.number}';
    final amount = document.amount;
    return amount == null ? name : '$name بقيمة $amount ${_currency(document)}';
  }

  /// Egyptian pounds read as «ج.م»; any other currency keeps its code.
  String _currency(ApprovalDocument document) {
    final code = document.currencyCode;
    return code == null || code == 'EGP' ? 'ج.م' : code;
  }

  /// What the reader may do now; empty until the document itself is shown.
  List<WorkflowAction> get _actions => _document == null || _error != null
      ? const []
      : _approval?.actions ?? const [];

  /// Actions the two fixed buttons have no room for, such as withdrawing.
  List<WorkflowAction> get _otherActions {
    final shown = {
      DocumentApprovalActions.primaryOf(_actions),
      DocumentApprovalActions.secondaryOf(_actions),
    };
    return [
      for (final action in _actions)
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

  /// Lays the document out in reading order over its fixed actions.
  @override
  Widget build(BuildContext context) {
    final document = _document;
    return AppDetailScaffold(
      title: widget.type.title,
      subtitle: document?.number ?? widget.number ?? '',
      actions: [
        if (document != null) ScmStatusTag(document.status),
        if (_otherActions.isNotEmpty && !_busy)
          AppEditButton(
            tooltip: 'إجراءات أخرى',
            icon: LucideIcons.ellipsisVertical,
            onPressed: _openOtherActions,
          ),
      ],
      footer: _actions.isEmpty
          ? null
          : DocumentApprovalActions(
              actions: _actions,
              busy: _busy,
              onAction: _decide,
            ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (_error != null)
              AppErrorPanel(error: _error, onRetry: _load)
            else if (document == null)
              const AppSkeletonList(rows: 3)
            else
              ..._content(document),
          ],
        ),
      ),
    );
  }

  /// The loaded document: summary, items, notes, approval.
  List<Widget> _content(ApprovalDocument document) => [
    AppDocumentSummary(
      partyLabel: document.partyLabel,
      party: document.party,
      totalLabel: document.amountLabel,
      total: document.amount,
      currency: _currency(document),
      facts: document.facts,
    ),
    if (document.amountsHidden) ...[
      const SizedBox(height: 12),
      const AppNotice(
        message: 'لا تتيح صلاحياتك عرض مبالغ هذا المستند.',
        icon: LucideIcons.eyeOff,
        tone: AppTone.warning,
      ),
    ],
    const SizedBox(height: 14),
    Text(
      '${document.linesTitle} (${document.lines.length})',
      style: context.text.section,
    ),
    const SizedBox(height: 8),
    AppRecordList(
      footer: document.totals.isEmpty
          ? null
          : AppDocumentTotals(amounts: document.totals),
      children: [
        for (final line in document.lines)
          AppRecordRow(
            title: line.title,
            figure: line.figure,
            figureUnit: line.figureUnit,
            figureColor: _signColor(line.sign),
            caption: line.caption,
          ),
      ],
    ),
    if (document.notes?.isNotEmpty == true) ...[
      const SizedBox(height: 12),
      AppNotice(
        title: 'ملاحظات',
        message: document.notes!,
        tone: AppTone.neutral,
        icon: LucideIcons.stickyNote,
      ),
    ],
    const SizedBox(height: 12),
    DocumentApprovalTile(
      state: _approval,
      error: _approvalError,
      onRetry: _loadApproval,
    ),
  ];

  /// A shortage reads as a loss and a surplus as a gain.
  Color? _signColor(ApprovalLineSign sign) => switch (sign) {
    ApprovalLineSign.none => null,
    ApprovalLineSign.surplus => AppTokens.success,
    ApprovalLineSign.shortage => AppTokens.danger,
  };
}
