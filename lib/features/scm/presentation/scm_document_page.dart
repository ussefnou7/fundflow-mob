import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/currency/company_currencies.dart';
import '../../../core/format/app_value.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_document.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_toast.dart';
import '../../custody/domain/custody_models.dart' show shortDate;
import '../../workflow/data/workflow_repository.dart';
import '../../workflow/domain/workflow_models.dart';
import '../../workflow/presentation/document_approval.dart';
import '../../workflow/presentation/workflow_panel.dart';
import '../data/scm_repository.dart';
import '../domain/scm_models.dart';
import 'scm_document_labels.dart';

/// The one page of every purchasing document: summary, items, notes, where the
/// approval stands, and the reader's possible actions fixed at the bottom.
class ScmDocumentPage extends StatefulWidget {
  const ScmDocumentPage({
    super.key,
    required this.repository,
    required this.kind,
    required this.id,
    required this.documentNo,
    required this.permissions,
    required this.openEditor,
    required this.onChanged,
    this.currentUserId,
    this.workflow,
  });

  final ScmRepository repository;
  final ScmDocumentKind kind;

  /// [documentNo] titles the page until the document itself arrives.
  final String id, documentNo;
  final Set<String> permissions;

  /// Opens the draft's form and answers true once it is saved.
  final Future<bool?> Function(BuildContext context, ScmDocumentDetail document)
  openEditor;

  /// Tells the opener that its list is out of date.
  final VoidCallback onChanged;
  final String? currentUserId;
  final WorkflowRepository? workflow;

  /// Creates the page's state.
  @override
  State<ScmDocumentPage> createState() => _ScmDocumentPageState();
}

class _ScmDocumentPageState extends State<ScmDocumentPage> {
  ScmDocumentDetail? _document;
  WorkflowState? _approval;
  Object? _error, _approvalError;
  bool _busy = false;

  /// Loads the document as soon as the page opens.
  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Loads the document first, then its approval, so a decision can never be
  /// offered before the reader sees what it is about.
  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final document = await widget.repository.document(widget.kind, widget.id);
      if (!mounted) return;
      setState(() => _document = document);
      await _loadApproval(document);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  /// Reads where the approval stands; a draft or cancelled document has none.
  Future<void> _loadApproval(ScmDocumentDetail document) async {
    final workflow = widget.workflow;
    if (workflow == null || !_hasApproval(document)) {
      setState(() => _approval = null);
      return;
    }
    setState(() => _approvalError = null);
    try {
      final approval = await workflow.state(
        widget.kind.workflowDocType,
        document.id,
      );
      if (mounted) setState(() => _approval = approval);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _approval = null;
        _approvalError = error;
      });
    }
  }

  /// Whether the document has entered an approval chain.
  bool _hasApproval(ScmDocumentDetail document) =>
      document.status != 'DRAFT' && document.status != 'CANCELLED';

  /// Runs one write, then closes the page with a message, or stays open and
  /// says why it was refused.
  Future<void> _runAndClose(
    Future<void> Function() write,
    String successMessage,
  ) async {
    setState(() => _busy = true);
    try {
      await write();
      widget.onChanged();
      if (!mounted) return;
      showAppToast(context, successMessage, tone: AppTone.success);
      Navigator.pop(context);
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Confirms the decision with its comment, then sends it to the engine.
  Future<void> _decide(WorkflowAction action) async {
    final document = _document!;
    final comment = await askWorkflowComment(
      context,
      action,
      subject: _decisionSubject(document),
    );
    if (comment == null || !mounted) return;
    await _runAndClose(
      () => widget.workflow!.act(
        docType: widget.kind.workflowDocType,
        docId: document.id,
        action: action.code,
        comment: comment,
      ),
      switch (action.code) {
        'APPROVE' => 'تمت الموافقة',
        'REJECT' => 'تم الرفض',
        'WITHDRAW' => 'تم سحب المستند',
        _ => 'تم تنفيذ الإجراء',
      },
    );
  }

  /// Names the document, and its value when the reader may see it.
  String _decisionSubject(ScmDocumentDetail document) {
    final name = '${widget.kind.documentTitle} ${document.documentNo}';
    final total = document.total;
    return total == null
        ? name
        : '$name بقيمة '
              '${amountWithCurrency(formatMoney(total), _currency(document))}';
  }

  /// Sends the draft for approval, or confirms a receipt.
  Future<void> _submit() {
    final document = _document!;
    return _runAndClose(
      () => switch (widget.kind) {
        ScmDocumentKind.orders => widget.repository.submitOrder(
          document.id,
          document.version,
        ),
        ScmDocumentKind.receipts => widget.repository.confirmReceipt(
          document.id,
          document.version,
        ),
        _ => widget.repository.submitRequest(document.id, document.version),
      },
      widget.kind == ScmDocumentKind.receipts
          ? 'تم تأكيد الاستلام'
          : 'أُرسل المستند للموافقة',
    );
  }

  /// Opens the draft's form and shows the saved values on return.
  Future<void> _edit() async {
    final saved = await widget.openEditor(context, _document!);
    if (saved != true || !mounted) return;
    widget.onChanged();
    await _load();
  }

  /// Rejects a posted cash invoice together with its custody line.
  Future<void> _rejectCashInvoice() async {
    final reason = await showAppReasonSheet(
      context,
      title: 'رفض الفاتورة النقدية',
      confirmLabel: 'رفض الفاتورة',
      label: 'سبب الرفض',
      message: 'يُرفض بند العهدة معها وتخرج خاماتها من المخزن.',
    );
    if (reason == null || !mounted) return;
    await _runAndClose(
      () => widget.repository.rejectCashPurchase(_document!.id, reason),
      'تم رفض الفاتورة',
    );
  }

  /// Whether the reader owns this draft and may edit it or send it on.
  bool get _canSubmitDraft {
    final document = _document;
    if (document == null || document.status != 'DRAFT') return false;
    bool isOwn(ScmRef? owner) =>
        widget.currentUserId == null || owner?.id == widget.currentUserId;
    return switch (widget.kind) {
      ScmDocumentKind.requests =>
        widget.permissions.contains('SCM_REQUESTS_CREATE') &&
            isOwn(document.requestedBy),
      ScmDocumentKind.orders => widget.permissions.contains(
        'SCM_ORDERS_MANAGE',
      ),
      ScmDocumentKind.receipts =>
        widget.permissions.contains('SCM_RECEIPTS_RECEIVE') &&
            isOwn(document.receivedBy),
      ScmDocumentKind.cashPurchases => false,
    };
  }

  /// A posted cash invoice is rejected under the custody rejection permission,
  /// as its custody line would be: both go, and its goods leave the warehouse.
  bool get _canRejectCashInvoice =>
      widget.kind == ScmDocumentKind.cashPurchases &&
      _document?.status == 'POSTED' &&
      widget.permissions.contains('CUSTODY_EXPENSE_REJECT');

  /// The fixed buttons for what this reader can do now, or null for none.
  Widget? _footer() {
    if (_document == null) return null;
    if (_canSubmitDraft) {
      return AppSheetActions(
        primaryLabel: widget.kind == ScmDocumentKind.receipts
            ? 'تأكيد الاستلام'
            : 'إرسال للموافقة',
        busy: _busy,
        busyLabel: 'جارٍ الإرسال…',
        onPrimary: _submit,
        secondaryLabel: 'تعديل',
        onSecondary: _edit,
      );
    }
    final actions = _approval?.actions ?? const <WorkflowAction>[];
    if (actions.isNotEmpty) {
      return DocumentApprovalActions(
        actions: actions,
        busy: _busy,
        onAction: _decide,
      );
    }
    if (_canRejectCashInvoice) {
      return AppSheetActions(
        primaryLabel: 'رفض الفاتورة',
        primaryIcon: LucideIcons.x,
        destructive: true,
        busy: _busy,
        busyLabel: 'جارٍ التنفيذ…',
        onPrimary: _rejectCashInvoice,
      );
    }
    return null;
  }

  /// Actions the footer has no room for, such as withdrawing one's own
  /// document while also being its approver.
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

  /// Lays the document out in reading order over its fixed actions.
  @override
  Widget build(BuildContext context) {
    final document = _document;
    return AppDetailScaffold(
      title: widget.kind.documentTitle,
      subtitle: document?.documentNo ?? widget.documentNo,
      actions: [
        if (document != null) ScmStatusTag(document.status),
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
            else if (document == null)
              const AppSkeletonList(rows: 3)
            else
              ..._content(document),
          ],
        ),
      ),
    );
  }

  /// The loaded document: rejection reason, summary, items, notes, approval.
  List<Widget> _content(ScmDocumentDetail document) => [
    if (document.status == 'REJECTED' &&
        document.rejectionReason?.isNotEmpty == true) ...[
      AppNotice(
        title: 'سبب الرفض',
        message: document.rejectionReason!,
        icon: LucideIcons.circleX,
        tone: AppTone.danger,
      ),
      const SizedBox(height: 12),
    ],
    _summary(document),
    const SizedBox(height: 14),
    Text('البنود (${document.lines.length})', style: context.text.section),
    const SizedBox(height: 8),
    AppRecordList(
      footer: _totals(document),
      children: [
        for (final line in document.lines)
          _ScmLineRow(line: line, kind: widget.kind),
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
    if (widget.workflow != null && _hasApproval(document)) ...[
      const SizedBox(height: 12),
      DocumentApprovalTile(
        state: _approval,
        error: _approvalError,
        onRetry: () => _loadApproval(document),
      ),
    ],
  ];

  /// Leads with the supplier on purchases and the warehouse elsewhere, then
  /// the facts that belong to the document's type.
  Widget _summary(ScmDocumentDetail document) {
    final date = shortDate(document.date);
    final warehouse = document.warehouse.name;
    final total = document.total;
    String dateOf(String? value) => value == null ? '' : shortDate(value);
    AppDocumentSummary summary(
      String partyLabel,
      String? party,
      List<AppDocumentFact> facts,
    ) => AppDocumentSummary(
      partyLabel: partyLabel,
      party: party ?? '—',
      total: total == null ? null : formatMoney(total),
      currency: total == null ? '' : _currency(document),
      facts: facts,
    );
    return switch (widget.kind) {
      ScmDocumentKind.requests => summary('المخزن', warehouse, [
        (
          label: 'مقدم الطلب',
          value: document.requestedBy?.name ?? document.party ?? '',
        ),
        (label: 'تاريخ الطلب', value: date),
        (label: 'مطلوب قبل', value: dateOf(document.needDate)),
      ]),
      ScmDocumentKind.orders => summary('المورد', document.supplierName, [
        (label: 'المخزن', value: warehouse),
        (label: 'تاريخ الأمر', value: date),
        (label: 'تاريخ التوريد', value: dateOf(document.deliveryDate)),
        (label: 'المشتري', value: document.buyer?.name ?? ''),
        (label: 'المستلم', value: document.receiver?.name ?? ''),
      ]),
      ScmDocumentKind.receipts => summary('المخزن', warehouse, [
        (label: 'أمر الشراء', value: document.orderNo ?? ''),
        (label: 'إذن المورد', value: document.supplierDeliveryNo ?? ''),
        (label: 'المستلم', value: document.receivedBy?.name ?? ''),
        (label: 'التاريخ', value: date),
      ]),
      ScmDocumentKind.cashPurchases =>
        summary('المورد', document.supplierName, [
          (label: 'المخزن', value: warehouse),
          (label: 'مركز التكلفة', value: document.costCenter?.name ?? ''),
          (label: 'المشتري', value: document.purchasedBy?.name ?? ''),
          (label: 'تاريخ الفاتورة', value: date),
          (label: 'رقم الفاتورة', value: document.invoiceNo ?? ''),
          (label: 'بند الصرف', value: document.category?.name ?? ''),
        ]),
    };
  }

  /// The server's transport cost and total; null when prices are hidden.
  Widget? _totals(ScmDocumentDetail document) {
    final total = document.total;
    if (total == null) return null;
    final transportCost = document.transportCost;
    final hasTransport =
        transportCost != null && (num.tryParse(transportCost) ?? 0) != 0;
    return AppDocumentTotals(
      amounts: [
        if (hasTransport)
          (label: 'تكلفة النقل', value: formatMoney(transportCost)),
        (label: 'الإجمالي', value: formatMoney(total)),
      ],
    );
  }

  /// The document's own currency; a cash invoice without one is in the
  /// company's.
  String _currency(ScmDocumentDetail document) => CompanyCurrencyScope.labelOf(
    context,
    currencyId: document.currencyId,
    currencyCode: document.currency,
  );
}

/// One item in two lines: its name beside the figure that matters for the
/// document's type, then how that figure came about.
class _ScmLineRow extends StatelessWidget {
  const _ScmLineRow({required this.line, required this.kind});

  final ScmDocumentLine line;
  final ScmDocumentKind kind;

  /// Priced items lead with their total, receipts with what arrived, and
  /// requests with the quantity in force.
  @override
  Widget build(BuildContext context) {
    if (kind == ScmDocumentKind.receipts) return _receiptRow();
    if (line.total != null) return _pricedRow();
    return _quantityRow();
  }

  /// Total first, with «quantity unit × price» and any receipt so far.
  Widget _pricedRow() {
    final received = _partlyReceived;
    return AppRecordRow(
      title: line.description,
      figure: formatMoney(line.total!),
      caption: [
        '${_quantity(line.quantity)} ${line.unit}'
            '${line.unitPrice == null ? '' : ' × ${formatUnitPrice(line.unitPrice!)}'}',
        ?received,
        ?_notes,
      ].join(' · '),
    );
  }

  /// Quantity first, and what was asked for when the approval changed it.
  Widget _quantityRow() {
    final approved = line.approvedQuantity;
    final changed =
        approved != null && num.tryParse(approved) != _number(line.quantity);
    return AppRecordRow(
      title: line.description,
      figure: _quantity(changed ? approved : line.quantity),
      figureUnit: line.unit,
      caption: [
        if (changed) 'المطلوب ${_quantity(line.quantity)}',
        ?_partlyReceived,
        ?_notes,
      ].join(' · '),
    );
  }

  /// «75 من 120» with a bar; a missing ordered quantity hides the bar.
  Widget _receiptRow() {
    final ordered = _number(line.quantity);
    final received = _number(line.receivedQuantity) ?? 0;
    final share = ordered == null || ordered <= 0 ? null : received / ordered;
    return AppRecordRow(
      title: line.description,
      figure: _quantity(line.receivedQuantity),
      figureUnit: ordered == null
          ? line.unit
          : 'من ${_quantity(line.quantity)} ${line.unit}',
      caption: _notes,
      progress: share,
      progressTone: share != null && share >= 1
          ? AppTone.success
          : AppTone.warning,
    );
  }

  /// What an order line has received so far, once anything arrived.
  String? get _partlyReceived {
    final received = _number(line.receivedQuantity) ?? 0;
    return received == 0 ? null : 'المستلم ${_quantity(line.receivedQuantity)}';
  }

  /// The line's note, or null when it has none.
  String? get _notes => line.notes?.isNotEmpty == true ? line.notes : null;

  /// A quantity for reading, with a dash when the server sent none.
  String _quantity(String? value) =>
      value == null ? '—' : formatQuantity(value);

  /// A quantity for comparing only, never for display or saving.
  num? _number(String? value) => value == null ? null : num.tryParse(value);
}
