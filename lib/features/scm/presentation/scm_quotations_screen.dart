import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/app_value.dart';
import '../../../core/format/exact_decimal.dart';
import '../../../core/navigation/app_page_route.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_date_picker.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_refresh_page.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_stat_card.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/monetizer_loader.dart';
import '../../custody/domain/custody_models.dart' show shortDate;
import '../../custody/presentation/custody_widgets.dart';
import '../../workflow/data/workflow_repository.dart';
import '../../workflow/presentation/workflow_panel.dart';
import '../data/quotation_repository.dart';
import '../data/scm_repository.dart';
import '../domain/quotation_models.dart';
import '../domain/scm_models.dart';
import 'scm_document_form_widgets.dart';
import 'scm_screens.dart' show showScmDocumentDetail;

/// Formats a server amount to two places, or a dash when it is unknown.
String _money(String? value) {
  final amount = value == null ? null : ExactDecimal.tryParse(value);
  return amount == null ? '—' : amount.money();
}

/// Shows a quantity without the zeros the server's number carries: 25.0 reads 25.
String _quantity(String? value) => value == null ? '—' : formatQuantity(value);

/// Shows a unit price with at least two decimals and no padding zeros after them.
String _unitPrice(String? value) =>
    value == null ? '—' : formatUnitPrice(value);

/// Who may do what on the quotation screens, read once from the company permissions.
class QuotationAccess {
  const QuotationAccess(this.permissions);

  final Set<String> permissions;

  /// Records, edits, cancels and submits quotations.
  bool get manage => permissions.contains('SCM_QUOTATIONS_MANAGE');

  /// Drafts a purchase order from an approved material quotation.
  bool get draftOrders => manage && permissions.contains('SCM_ORDERS_MANAGE');

  /// May open the quotation screens at all.
  bool get read => manage || permissions.contains('SCM_QUOTATIONS_APPROVE');
}

/// «عروض الأسعار»: the approved estimates with a cost centre; one opens its items.
class ScmQuotationEstimatesScreen extends StatefulWidget {
  const ScmQuotationEstimatesScreen({
    super.key,
    required this.scm,
    required this.permissions,
    this.currentUserId,
    this.workflow,
  });

  final ScmRepository scm;
  final Set<String> permissions;
  final String? currentUserId;
  final WorkflowRepository? workflow;

  @override
  State<ScmQuotationEstimatesScreen> createState() =>
      _ScmQuotationEstimatesScreenState();
}

class _ScmQuotationEstimatesScreenState
    extends State<ScmQuotationEstimatesScreen> {
  List<QuotableEstimate>? _estimates;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Loads the estimates that quotations can be recorded on.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final estimates = await widget.scm.quotations.estimates();
      if (mounted) setState(() => _estimates = estimates);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Opens one estimate's items on their own page.
  void _openEstimate(QuotableEstimate estimate) {
    Navigator.of(context).push(
      AppPageRoute(
        builder: (_) => _EstimateBoardScreen(
          scm: widget.scm,
          estimateId: estimate.id,
          title: estimate.projectName,
          permissions: widget.permissions,
          currentUserId: widget.currentUserId,
          workflow: widget.workflow,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return AppScreen(
      title: 'عروض الأسعار',
      subtitle: 'المقايسات التي طُلبت لها عروض أسعار',
      onRefresh: _load,
      body: [
        if (_error != null)
          AppErrorPanel(error: _error, onRetry: _load)
        else
          AppDataTable<QuotableEstimate>(
            columns: const [
              AppTableColumn('المشروع', 190),
              AppTableColumn('مركز التكلفة', 170),
              AppTableColumn('المسؤول', 150),
              AppTableColumn('العملة', 70),
            ],
            rows: _estimates ?? const [],
            loading: _loading && _estimates == null,
            empty: const AppEmptyState(
              icon: LucideIcons.fileSpreadsheet,
              title: 'لا توجد مقايسات طُلبت لها عروض أسعار',
            ),
            onTap: _openEstimate,
            cells: (estimate) => [
              AppTableTitle(title: estimate.projectName),
              Text(
                estimate.costCenter.name,
                style: TextStyle(color: tokens.muted),
              ),
              Text(estimate.assignee.name),
              Text(estimate.currencyCode),
            ],
          ),
        const SizedBox(height: 24),
      ],
    );
  }
}

/// One estimate's items with their actual cost and where their quotations stand.
class _EstimateBoardScreen extends StatefulWidget {
  const _EstimateBoardScreen({
    required this.scm,
    required this.estimateId,
    required this.title,
    required this.permissions,
    this.currentUserId,
    this.workflow,
  });

  final ScmRepository scm;
  final String estimateId, title;
  final Set<String> permissions;
  final String? currentUserId;
  final WorkflowRepository? workflow;

  @override
  State<_EstimateBoardScreen> createState() => _EstimateBoardScreenState();
}

class _EstimateBoardScreenState extends State<_EstimateBoardScreen> {
  QuotationBoard? _board;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Loads the estimate's items and their quotation counts.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final board = await widget.scm.quotations.board(widget.estimateId);
      if (mounted) setState(() => _board = board);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Opens the item's quotations and reloads the counts when the person comes back.
  Future<void> _openItem(QuotationBoardItem item) async {
    await Navigator.of(context).push(
      AppPageRoute(
        builder: (_) => QuotationItemScreen(
          scm: widget.scm,
          itemId: item.id,
          title: item.description,
          permissions: widget.permissions,
          currentUserId: widget.currentUserId,
          workflow: widget.workflow,
        ),
      ),
    );
    if (mounted) await _load();
  }

  // Pushed over the workspace, so it brings its own page background and bar.
  @override
  Widget build(BuildContext context) {
    final board = _board;
    final currency = board?.estimate.currencyCode ?? '';
    return AppDetailScaffold(
      title: board?.estimate.projectName ?? widget.title,
      subtitle: board == null
          ? null
          : 'التكلفة الفعلية ${_money(board.totalCost)} $currency',
      body: AppRefreshPage(
        onRefresh: _load,
        children: [
          if (_error != null)
            AppErrorPanel(error: _error, onRetry: _load)
          else
            AppDataTable<QuotationBoardItem>(
              columns: const [
                AppTableColumn('البند', 170),
                AppTableColumn('الكمية', 80, numeric: true),
                AppTableColumn('التكلفة الفعلية', 110, numeric: true),
                AppTableColumn('الخامات', 120),
                AppTableColumn('المقاولون', 120),
              ],
              rows: board?.items ?? const [],
              loading: _loading && board == null,
              empty: const AppEmptyState(
                icon: LucideIcons.listTodo,
                title: 'المقايسة بلا بنود',
              ),
              onTap: _openItem,
              cells: (item) => [
                AppTableTitle(
                  title: item.description,
                  subtitle: item.unit.name,
                ),
                Text(_quantity(item.quantity)),
                AppMoney(_money(item.totalCost)),
                _QuotationStanding(
                  count: item.materialQuotationCount,
                  approved: item.approvedMaterialQuotation,
                ),
                _QuotationStanding(
                  count: item.contractorQuotationCount,
                  approved: item.approvedContractorQuotation,
                ),
              ],
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

/// How many quotations of one type an item has, or which one was approved.
class _QuotationStanding extends StatelessWidget {
  const _QuotationStanding({required this.count, required this.approved});

  final int count;
  final ApprovedQuotation? approved;

  @override
  Widget build(BuildContext context) {
    final approvedQuotation = approved;
    if (approvedQuotation != null) {
      return AppTableTitle(
        title: approvedQuotation.party.name,
        subtitle: 'معتمد · ${_money(approvedQuotation.totalAmount)}',
        dot: context.tokens.brand,
      );
    }
    if (count == 0) {
      return Text('—', style: TextStyle(color: context.tokens.muted));
    }
    return Text('$count عرض');
  }
}

/// One item and its quotations side by side, with the actions each permission allows.
/// Approvers reach it from «طلبات الموافقة» too, so they decide while seeing the other offers.
class QuotationItemScreen extends StatefulWidget {
  const QuotationItemScreen({
    super.key,
    required this.scm,
    required this.itemId,
    required this.permissions,
    this.title = 'البند',
    this.initialType = QuotationType.material,
    this.currentUserId,
    this.workflow,
  });

  final ScmRepository scm;
  final String itemId, title;

  /// The tab the page opens on, such as contractors when an approval opens a contractor quotation.
  final QuotationType initialType;
  final Set<String> permissions;
  final String? currentUserId;
  final WorkflowRepository? workflow;

  @override
  State<QuotationItemScreen> createState() => _QuotationItemScreenState();
}

class _QuotationItemScreenState extends State<QuotationItemScreen> {
  ItemQuotations? _details;
  late QuotationType _tab = widget.initialType;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  QuotationRepository get _quotations => widget.scm.quotations;
  QuotationAccess get _access => QuotationAccess(widget.permissions);

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Loads the item with every quotation on it.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final details = await _quotations.item(widget.itemId);
      if (mounted) setState(() => _details = details);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Runs one write, shows its outcome and reloads the item.
  Future<void> _runAction(
    Future<void> Function() action,
    String successMessage,
  ) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      showAppToast(context, successMessage, tone: AppTone.success);
      await _load();
    } catch (error) {
      if (mounted) {
        showAppToast(context, error.toString(), tone: AppTone.danger);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Opens the form of a new or edited quotation of [type] and reloads after a save.
  Future<void> _openForm(QuotationType type, {Quotation? quotation}) async {
    final details = _details;
    if (details == null) return;
    // A draft keeps its own currency; a new offer takes the estimate's.
    final currencyId = quotation == null
        ? details.estimate.currencyId
        : quotation.currencyId;
    final currencyCode =
        quotation?.currencyCode ?? details.estimate.currencyCode;
    if (currencyId == null) {
      showAppToast(
        context,
        'تعذر تحديد عملة العرض. حدّث الصفحة وحاول مرة أخرى.',
        tone: AppTone.danger,
      );
      return;
    }
    final saved = await showAppSheet<bool>(
      context,
      tall: true,
      dismissible: false,
      builder: (_) => type == QuotationType.material
          ? _MaterialQuotationSheet(
              scm: widget.scm,
              item: details.item,
              currencyId: currencyId,
              currencyCode: currencyCode,
              quotation: quotation,
            )
          : _ContractorQuotationSheet(
              quotations: _quotations,
              item: details.item,
              currencyId: currencyId,
              currencyCode: currencyCode,
              quotation: quotation,
            ),
    );
    if (saved == true && mounted) {
      showAppToast(context, 'تم حفظ العرض مسودةً', tone: AppTone.success);
      await _load();
    }
  }

  /// Sends a draft into its approval chain.
  Future<void> _submit(Quotation quotation) =>
      _runAction(() => _quotations.submit(quotation), 'أُرسل العرض للاعتماد');

  /// Asks for a reason, then cancels the draft.
  Future<void> _cancel(Quotation quotation) async {
    final reason = await showAppReasonSheet(
      context,
      title: 'إلغاء العرض ${quotation.documentNo}',
      message: 'العرض الملغى يبقى في السجل بسببه ولا يعود مسودة.',
      confirmLabel: 'إلغاء العرض',
    );
    if (reason == null || !mounted) return;
    await _runAction(
      () => _quotations.cancel(quotation, reason),
      'أُلغي العرض',
    );
  }

  /// Asks for the warehouse, drafts the purchase order and opens it.
  Future<void> _draftPurchaseOrder(Quotation quotation) async {
    final options = await widget.scm.options();
    if (!mounted) return;
    const centreWarehouse = '';
    final warehouseId = await showAppChoiceSheet<String>(
      context,
      title: 'مخزن أمر الشراء',
      choices: [
        const AppChoice(
          centreWarehouse,
          'مخزن مركز التكلفة',
          icon: LucideIcons.warehouse,
          caption: 'يُنشأ الأمر مسودة بالمورد والبنود والأسعار',
        ),
        for (final warehouse in options.warehouses)
          AppChoice(warehouse.id, warehouse.name),
      ],
    );
    if (warehouseId == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final order = await _quotations.draftPurchaseOrder(
        quotation,
        warehouseId: warehouseId == centreWarehouse ? null : warehouseId,
      );
      if (!mounted) return;
      showAppToast(
        context,
        'تم إنشاء أمر الشراء ${order.documentNo} مسودةً',
        tone: AppTone.success,
      );
      await _load();
      if (!mounted) return;
      await showScmDocumentDetail(
        context,
        repository: widget.scm,
        kind: ScmDocumentKind.orders,
        id: order.id,
        documentNo: order.documentNo,
        permissions: widget.permissions,
        currentUserId: widget.currentUserId,
        workflow: widget.workflow,
      );
    } catch (error) {
      if (mounted) {
        showAppToast(context, error.toString(), tone: AppTone.danger);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // Pushed over the workspace, so it brings its own page background and bar.
  @override
  Widget build(BuildContext context) {
    final details = _details;
    return AppDetailScaffold(
      title: details?.item.description ?? widget.title,
      subtitle: details == null
          ? null
          : '${details.estimate.projectName} · ${details.estimate.costCenter.name}',
      body: AppRefreshPage(
        onRefresh: _load,
        children: [
          if (_error != null)
            AppErrorPanel(error: _error, onRetry: _load)
          else if (_loading && details == null)
            const AppSkeletonList(rows: 3)
          else if (details != null) ...[
            _ItemFacts(
              item: details.item,
              currencyCode: details.estimate.currencyCode,
            ),
            const SizedBox(height: AppSpace.lg),
            AppTabs<QuotationType>(
              value: _tab,
              tabs: [
                AppTab(
                  QuotationType.material,
                  'خامات',
                  count: details.materialQuotations.length,
                ),
                AppTab(
                  QuotationType.contractor,
                  'مقاولون',
                  count: details.contractorQuotations.length,
                ),
              ],
              onChanged: (type) => setState(() => _tab = type),
            ),
            const SizedBox(height: 10),
            if (_busy) ...[
              const LinearProgressIndicator(minHeight: 2),
              const SizedBox(height: 10),
            ],
            _tab == QuotationType.material
                ? _QuotationGroup(
                    addLabel: 'عرض خامات',
                    emptyText: 'لا توجد عروض خامات على هذا البند',
                    approvedNote: details.item.approvedMaterialQuotation == null
                        ? null
                        : 'اعتُمد عرض خامات لهذا البند',
                    canAdd:
                        _access.manage &&
                        details.item.approvedMaterialQuotation == null,
                    onAdd: () => _openForm(QuotationType.material),
                    cards: [
                      for (final quotation in details.materialQuotations)
                        _cardFor(quotation, details.item),
                    ],
                  )
                : _QuotationGroup(
                    addLabel: 'عرض مقاول',
                    emptyText: 'لا توجد عروض مقاولين على هذا البند',
                    approvedNote:
                        details.item.approvedContractorQuotation == null
                        ? null
                        : 'اعتُمد عرض مقاول لهذا البند',
                    canAdd:
                        _access.manage &&
                        details.item.approvedContractorQuotation == null,
                    onAdd: () => _openForm(QuotationType.contractor),
                    cards: [
                      for (final quotation in details.contractorQuotations)
                        _cardFor(quotation, details.item),
                    ],
                  ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  /// One quotation's card with the actions this person may take on it.
  Widget _cardFor(Quotation quotation, QuotationBoardItem item) {
    final editableDraft = _access.manage && quotation.isDraft && !_busy;
    final canDraftOrder =
        _access.draftOrders &&
        quotation.type == QuotationType.material &&
        quotation.isApproved &&
        !quotation.hasPurchaseOrder &&
        !_busy;
    return _QuotationCard(
      quotation: quotation,
      actualCost: item.totalCost,
      workflow: widget.workflow,
      onWorkflowChanged: _load,
      tools: [
        if (editableDraft) ...[
          AppEditButton(
            tooltip: 'تعديل العرض',
            onPressed: () => _openForm(quotation.type, quotation: quotation),
          ),
          AppEditButton(
            tooltip: 'إلغاء العرض',
            icon: LucideIcons.ban,
            onPressed: () => _cancel(quotation),
          ),
        ],
      ],
      primary: editableDraft
          ? AppPrimaryButton(
              label: 'إرسال للاعتماد',
              icon: LucideIcons.send,
              onPressed: () => _submit(quotation),
            )
          : canDraftOrder
          ? AppPrimaryButton(
              label: 'إنشاء أمر شراء',
              icon: LucideIcons.fileCheck2,
              onPressed: () => _draftPurchaseOrder(quotation),
            )
          : null,
    );
  }
}

/// The item as the estimate states it, in the shared stat cards: quantity, unit cost and actual cost.
class _ItemFacts extends StatelessWidget {
  const _ItemFacts({required this.item, required this.currencyCode});

  final QuotationBoardItem item;
  final String currencyCode;

  @override
  Widget build(BuildContext context) => AppStatGrid(
    stretchLast: true,
    children: [
      AppStatCard(
        label: 'الكمية',
        value: AppValue.text('${_quantity(item.quantity)} ${item.unit.name}'),
        icon: LucideIcons.ruler,
        tone: AppTone.neutral,
      ),
      AppStatCard(
        label: 'تكلفة الوحدة',
        value: AppValue.text(_unitPrice(item.unitCost)),
        icon: LucideIcons.tag,
        tone: AppTone.neutral,
      ),
      AppStatCard(
        label: 'التكلفة الفعلية',
        value: AppValue.text('${_money(item.totalCost)} $currencyCode'),
        icon: LucideIcons.wallet,
      ),
    ],
  );
}

/// One quotation type's tab: approval note, add button and cards that scroll sideways for comparison.
class _QuotationGroup extends StatelessWidget {
  const _QuotationGroup({
    required this.addLabel,
    required this.emptyText,
    required this.canAdd,
    required this.onAdd,
    required this.cards,
    this.approvedNote,
  });

  final String addLabel, emptyText;
  final String? approvedNote;
  final bool canAdd;
  final VoidCallback onAdd;
  final List<Widget> cards;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (approvedNote != null || canAdd) ...[
        Row(
          children: [
            Expanded(
              child: approvedNote == null
                  ? const SizedBox.shrink()
                  : Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: AppTag(approvedNote!, tone: AppTone.success),
                    ),
            ),
            if (canAdd) AppAddButton(label: addLabel, onPressed: onAdd),
          ],
        ),
        const SizedBox(height: 10),
      ],
      if (cards.isEmpty)
        AppEmptyState(icon: LucideIcons.fileText, title: emptyText)
      else
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final card in cards) ...[
                SizedBox(width: 300, child: card),
                const SizedBox(width: 10),
              ],
            ],
          ),
        ),
    ],
  );
}

/// A quotation as a comparison card: party, status, total against the actual cost, lines and approval.
class _QuotationCard extends StatelessWidget {
  const _QuotationCard({
    required this.quotation,
    required this.actualCost,
    required this.tools,
    required this.onWorkflowChanged,
    this.primary,
    this.workflow,
  });

  final Quotation quotation;
  final String? actualCost;

  /// Small icon actions beside the status, such as edit and cancel.
  final List<Widget> tools;

  /// The one main action at the foot of the card, when there is one.
  final Widget? primary;
  final WorkflowRepository? workflow;
  final VoidCallback onWorkflowChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final difference = differenceFromActualCost(
      quotation.totalAmount,
      actualCost,
    );
    final above =
        difference != null && difference.compareTo(ExactDecimal.zero) > 0;
    final workflowRepository = workflow;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
          color: quotation.isApproved ? tokens.brand : tokens.line,
          width: quotation.isApproved ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppTableTitle(
                  title: quotation.party.name,
                  subtitle: [
                    quotation.documentNo,
                    shortDate(quotation.date),
                    if (quotation.validUntil != null)
                      'سارٍ حتى ${shortDate(quotation.validUntil!)}',
                  ].join(' · '),
                ),
              ),
              ...tools,
              const SizedBox(width: 4),
              _QuotationStatusTag(quotation.status),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${_money(quotation.totalAmount)} ${quotation.currencyCode}',
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.start,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
          ),
          if (difference != null)
            Text(
              '${above ? 'أعلى' : 'أقل'} من التكلفة الفعلية بـ ${(above ? difference : -difference).money()}',
              style: TextStyle(
                fontSize: 12,
                color: above ? AppTokens.danger : tokens.brand,
              ),
            ),
          const SizedBox(height: 10),
          for (final line in quotation.lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: AppTableTitle(
                      title: line.title,
                      subtitle:
                          '${_quantity(line.quantity)} ${line.unit.name} × ${_unitPrice(line.price)}',
                    ),
                  ),
                  AppMoney(_money(line.amount)),
                ],
              ),
            ),
          if (quotation.notes != null)
            Text(quotation.notes!, style: TextStyle(color: tokens.muted)),
          if (quotation.reason != null && !quotation.isApproved)
            Text(
              'السبب: ${quotation.reason}',
              style: TextStyle(color: tokens.muted),
            ),
          if (workflowRepository != null && quotation.awaitingApproval) ...[
            const SizedBox(height: 10),
            WorkflowPanel(
              repository: workflowRepository,
              docType: quotation.type.docType,
              docId: quotation.id,
              onChanged: onWorkflowChanged,
            ),
          ],
          if (quotation.hasPurchaseOrder) ...[
            const SizedBox(height: 10),
            const Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppTag('عليه أمر شراء', tone: AppTone.info),
            ),
          ],
          if (primary != null) ...[const SizedBox(height: 12), primary!],
        ],
      ),
    );
  }
}

/// The quotation's status in the app's tag colours.
class _QuotationStatusTag extends StatelessWidget {
  const _QuotationStatusTag(this.status);

  final String status;

  @override
  Widget build(BuildContext context) => AppTag(
    switch (status) {
      'DRAFT' => 'مسودة',
      'SUBMITTED' => 'بانتظار الاعتماد',
      'APPROVED' => 'معتمد',
      'REJECTED' => 'مرفوض',
      'CANCELLED' => 'ملغى',
      _ => status,
    },
    tone: switch (status) {
      'APPROVED' => AppTone.success,
      'REJECTED' || 'CANCELLED' => AppTone.danger,
      'SUBMITTED' => AppTone.warning,
      _ => AppTone.neutral,
    },
  );
}

/// Today as yyyy-MM-dd, the date a new quotation starts with.
String _today() => DateTime.now().toIso8601String().substring(0, 10);

// ------------------------------------------------------------------ material form

/// Records a supplier's prices for system materials on the item, or edits a draft.
class _MaterialQuotationSheet extends StatefulWidget {
  /// Saves in [currencyId], shown as [currencyCode]; no [quotation] adds one.
  const _MaterialQuotationSheet({
    required this.scm,
    required this.item,
    required this.currencyId,
    required this.currencyCode,
    this.quotation,
  });

  final ScmRepository scm;
  final QuotationBoardItem item;
  final String currencyId;
  final String currencyCode;
  final Quotation? quotation;

  @override
  State<_MaterialQuotationSheet> createState() =>
      _MaterialQuotationSheetState();
}

class _MaterialQuotationSheetState extends State<_MaterialQuotationSheet> {
  final _form = GlobalKey<FormState>();
  final _linesKey = GlobalKey<ScmDocumentLinesCardState>();
  final _notes = TextEditingController();
  final List<ScmLineDraft> _lines = [];
  ScmOptions? _options;
  String _supplierId = '';
  String _date = _today();
  String _validUntil = '';
  bool _saving = false;
  String? _error;

  /// The total the lines add up to so far, before the server confirms it.
  ExactDecimal get _previewTotal {
    var total = ExactDecimal.zero;
    for (final line in _lines) {
      total = total + line.lineTotal;
    }
    return total;
  }

  @override
  void initState() {
    super.initState();
    final quotation = widget.quotation;
    if (quotation != null) {
      _supplierId = quotation.party.id;
      _date = quotation.date;
      _validUntil = quotation.validUntil ?? '';
      _notes.text = quotation.notes ?? '';
      _lines.addAll(
        quotation.lines.map(
          (line) => ScmLineDraft(
            id: line.id,
            materialId: line.materialId ?? '',
            unitId: line.unit.id,
            quantity: line.quantity,
            unitPrice: line.price,
            notes: line.notes ?? '',
          ),
        ),
      );
    }
    _loadOptions();
  }

  /// Loads the materials and suppliers the form offers.
  Future<void> _loadOptions() async {
    try {
      final options = await widget.scm.options();
      if (mounted) setState(() => _options = options);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  void dispose() {
    _notes.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  /// Checks the form, then creates or updates the quotation with its lines.
  Future<void> _save() async {
    if (_linesKey.currentState?.hasOpenDraft == true) {
      setState(() => _error = 'احفظ أو ألغِ البند المفتوح أولًا');
      return;
    }
    if (_lines.isEmpty) {
      setState(() => _error = 'أضف بندًا واحدًا على الأقل');
      return;
    }
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final lines = [
      for (final line in _lines)
        {
          'materialId': line.materialId,
          'unitId': line.unitId,
          'quantity': ExactDecimal.parse(line.quantity.text).toString(),
          'unitPrice': ExactDecimal.parse(line.unitPrice.text).toString(),
          if (line.notes.text.trim().isNotEmpty)
            'notes': line.notes.text.trim(),
        },
    ];
    try {
      await widget.scm.quotations.save(
        type: QuotationType.material,
        id: widget.quotation?.id,
        version: widget.quotation?.version,
        estimateItemId: widget.item.id,
        date: _date,
        partyId: _supplierId,
        validUntil: _validUntil.isEmpty ? null : _validUntil,
        currencyId: widget.currencyId,
        notes: _notes.text,
        lines: lines,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppSheetScaffold(
    title: widget.quotation == null
        ? 'عرض سعر خامات جديد'
        : 'تعديل العرض ${widget.quotation!.documentNo}',
    closeEnabled: !_saving,
    footer: AppSheetActions(
      primaryLabel: 'حفظ مسودة',
      busy: _saving,
      onPrimary: _options == null ? null : _save,
      secondaryLabel: 'إلغاء',
      onSecondary: () => Navigator.pop(context),
    ),
    child: _options == null && _error == null
        ? const Center(child: MonetizerLoader())
        : Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null)
                  MessagePanel(message: _error!, onRetry: _loadOptions),
                ScmDocumentMasterCard(
                  title: widget.item.description,
                  total: _previewTotal.money(),
                  currency: widget.currencyCode,
                  children: [
                    AppSelect<String>(
                      label: 'المورد *',
                      value: _supplierId.isEmpty ? null : _supplierId,
                      options: [
                        for (final supplier in _options?.suppliers ?? const [])
                          AppSelectOption(
                            value: supplier.id,
                            label: supplier.name,
                          ),
                      ],
                      validator: (value) =>
                          value == null ? 'اختر المورد' : null,
                      onChanged: (value) =>
                          setState(() => _supplierId = value ?? ''),
                    ),
                    const SizedBox(height: 12),
                    _QuotationDates(
                      date: _date,
                      validUntil: _validUntil,
                      onDate: (value) => setState(() => _date = value),
                      onValidUntil: (value) =>
                          setState(() => _validUntil = value),
                    ),
                    const SizedBox(height: 12),
                    AppTextField(
                      label: 'ملاحظات',
                      controller: _notes,
                      minLines: 2,
                      maxLines: 4,
                      maxLength: 1000,
                      showCounter: false,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ScmDocumentLinesCard(
                  key: _linesKey,
                  lines: _lines,
                  materials: _options?.materials ?? const [],
                  priced: true,
                  currency: widget.currencyCode,
                  onChanged: () => setState(() => _error = null),
                ),
              ],
            ),
          ),
  );
}

/// The quotation date and its optional validity, side by side.
class _QuotationDates extends StatelessWidget {
  const _QuotationDates({
    required this.date,
    required this.validUntil,
    required this.onDate,
    required this.onValidUntil,
  });

  final String date, validUntil;
  final ValueChanged<String> onDate, onValidUntil;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: AppDateField(
          label: 'التاريخ',
          required: true,
          value: date,
          firstDate: DateTime(2020),
          lastDate: DateTime(2100),
          onChanged: onDate,
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: AppDateField(
          label: 'سارٍ حتى',
          value: validUntil,
          firstDate: DateTime(2020),
          lastDate: DateTime(2100),
          onChanged: onValidUntil,
          onClear: () => onValidUntil(''),
        ),
      ),
    ],
  );
}

// ------------------------------------------------------------------ contractor form

/// A contractor quotation line while it is typed; numbers stay text until saved.
class _ContractorLineDraft {
  _ContractorLineDraft({
    String description = '',
    this.unitId = '',
    String quantity = '',
    String rate = '',
  }) : description = TextEditingController(text: description),
       quantity = TextEditingController(text: quantity),
       rate = TextEditingController(text: rate);

  /// A new line prefilled from the estimate item, so the usual case needs only a rate.
  factory _ContractorLineDraft.fromItem(QuotationBoardItem item) =>
      _ContractorLineDraft(
        description: item.description,
        unitId: item.unit.id,
        quantity: item.quantity ?? '',
      );

  final TextEditingController description, quantity, rate;
  String unitId;

  /// Quantity × rate as typed, for the preview only; the server computes the saved amount.
  ExactDecimal get previewAmount {
    final quantityValue = ExactDecimal.tryParse(quantity.text);
    final rateValue = ExactDecimal.tryParse(rate.text);
    if (quantityValue == null || rateValue == null) return ExactDecimal.zero;
    return quantityValue * rateValue;
  }

  /// Releases the text controllers.
  void dispose() {
    description.dispose();
    quantity.dispose();
    rate.dispose();
  }
}

/// Records a registered contractor's rates for the item's work, or edits a draft.
class _ContractorQuotationSheet extends StatefulWidget {
  /// Saves in [currencyId], shown as [currencyCode]; no [quotation] adds one.
  const _ContractorQuotationSheet({
    required this.quotations,
    required this.item,
    required this.currencyId,
    required this.currencyCode,
    this.quotation,
  });

  final QuotationRepository quotations;
  final QuotationBoardItem item;
  final String currencyId;
  final String currencyCode;
  final Quotation? quotation;

  @override
  State<_ContractorQuotationSheet> createState() =>
      _ContractorQuotationSheetState();
}

class _ContractorQuotationSheetState extends State<_ContractorQuotationSheet> {
  final _form = GlobalKey<FormState>();
  final _notes = TextEditingController();
  final List<_ContractorLineDraft> _lines = [];
  QuotationOptions? _options;
  String _contractorId = '';
  String _date = _today();
  String _validUntil = '';
  bool _saving = false;
  String? _error;

  /// The total the lines add up to so far, before the server confirms it.
  ExactDecimal get _previewTotal {
    var total = ExactDecimal.zero;
    for (final line in _lines) {
      total = total + line.previewAmount;
    }
    return total;
  }

  @override
  void initState() {
    super.initState();
    final quotation = widget.quotation;
    if (quotation == null) {
      _lines.add(_ContractorLineDraft.fromItem(widget.item));
    } else {
      _contractorId = quotation.party.id;
      _date = quotation.date;
      _validUntil = quotation.validUntil ?? '';
      _notes.text = quotation.notes ?? '';
      _lines.addAll(
        quotation.lines.map(
          (line) => _ContractorLineDraft(
            description: line.title,
            unitId: line.unit.id,
            quantity: line.quantity,
            rate: line.price,
          ),
        ),
      );
    }
    _loadOptions();
  }

  /// Loads the contractors and units the form offers.
  Future<void> _loadOptions() async {
    try {
      final options = await widget.quotations.options();
      if (mounted) setState(() => _options = options);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  void dispose() {
    _notes.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  /// Checks the form, then creates or updates the quotation with its lines.
  Future<void> _save() async {
    if (_lines.isEmpty) {
      setState(() => _error = 'أضف بندًا واحدًا على الأقل');
      return;
    }
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final lines = [
      for (final line in _lines)
        {
          'description': line.description.text.trim(),
          'unitId': line.unitId,
          'quantity': ExactDecimal.parse(line.quantity.text).toString(),
          'rate': ExactDecimal.parse(line.rate.text).toString(),
        },
    ];
    try {
      await widget.quotations.save(
        type: QuotationType.contractor,
        id: widget.quotation?.id,
        version: widget.quotation?.version,
        estimateItemId: widget.item.id,
        date: _date,
        partyId: _contractorId,
        validUntil: _validUntil.isEmpty ? null : _validUntil,
        currencyId: widget.currencyId,
        notes: _notes.text,
        lines: lines,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Rejects an empty or negative number, or more decimal places than [places].
  String? _decimalProblem(String? value, int places, {bool positive = true}) {
    final amount = ExactDecimal.tryParse(value ?? '');
    if (amount == null) return 'قيمة غير صحيحة';
    final tooLow = positive
        ? amount.compareTo(ExactDecimal.zero) <= 0
        : amount.compareTo(ExactDecimal.zero) < 0;
    if (tooLow) return positive ? 'أكبر من صفر' : 'لا تقل عن صفر';
    if (amount.scale > places) return 'حتى $places أرقام عشرية';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final options = _options;
    return AppSheetScaffold(
      title: widget.quotation == null
          ? 'عرض سعر مقاول جديد'
          : 'تعديل العرض ${widget.quotation!.documentNo}',
      closeEnabled: !_saving,
      footer: AppSheetActions(
        primaryLabel: 'حفظ مسودة',
        busy: _saving,
        onPrimary: options == null ? null : _save,
        secondaryLabel: 'إلغاء',
        onSecondary: () => Navigator.pop(context),
      ),
      child: options == null && _error == null
          ? const Center(child: MonetizerLoader())
          : Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null)
                    MessagePanel(message: _error!, onRetry: _loadOptions),
                  ScmDocumentMasterCard(
                    title: widget.item.description,
                    total: _previewTotal.money(),
                    currency: widget.currencyCode,
                    children: [
                      AppSelect<String>(
                        label: 'المقاول *',
                        value: _contractorId.isEmpty ? null : _contractorId,
                        options: [
                          for (final contractor
                              in options?.contractors ?? const <ScmRef>[])
                            AppSelectOption(
                              value: contractor.id,
                              label: contractor.name,
                            ),
                        ],
                        validator: (value) =>
                            value == null ? 'اختر المقاول' : null,
                        onChanged: (value) =>
                            setState(() => _contractorId = value ?? ''),
                      ),
                      const SizedBox(height: 12),
                      _QuotationDates(
                        date: _date,
                        validUntil: _validUntil,
                        onDate: (value) => setState(() => _date = value),
                        onValidUntil: (value) =>
                            setState(() => _validUntil = value),
                      ),
                      const SizedBox(height: 12),
                      AppTextField(
                        label: 'ملاحظات',
                        controller: _notes,
                        minLines: 2,
                        maxLines: 4,
                        maxLength: 1000,
                        showCounter: false,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  for (final (index, line) in _lines.indexed) ...[
                    _ContractorLineFields(
                      key: ObjectKey(line),
                      position: index + 1,
                      line: line,
                      units: options?.units ?? const [],
                      currencyCode: widget.currencyCode,
                      decimalProblem: _decimalProblem,
                      onChanged: () => setState(() => _error = null),
                      onRemove: _lines.length == 1
                          ? null
                          : () => setState(() {
                              _lines.remove(line);
                              line.dispose();
                            }),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: AppAddButton(
                      label: 'بند آخر',
                      onPressed: () =>
                          setState(() => _lines.add(_ContractorLineDraft())),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// The fields of one contractor line: description, unit, quantity and rate, with its preview amount.
class _ContractorLineFields extends StatelessWidget {
  const _ContractorLineFields({
    super.key,
    required this.position,
    required this.line,
    required this.units,
    required this.currencyCode,
    required this.decimalProblem,
    required this.onChanged,
    this.onRemove,
  });

  final int position;
  final _ContractorLineDraft line;
  final List<ScmRef> units;
  final String currencyCode;
  final String? Function(String? value, int places, {bool positive})
  decimalProblem;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: tokens.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'البند $position',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                '${line.previewAmount.money()} $currencyCode',
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              if (onRemove != null)
                AppEditButton(
                  tooltip: 'حذف البند',
                  icon: LucideIcons.trash2,
                  onPressed: onRemove,
                ),
            ],
          ),
          const SizedBox(height: 8),
          AppTextField(
            label: 'البيان',
            required: true,
            controller: line.description,
            maxLength: 2000,
            showCounter: false,
            validator: (value) =>
                value == null || value.trim().isEmpty ? 'اكتب البيان' : null,
          ),
          const SizedBox(height: 10),
          AppSelect<String>(
            label: 'الوحدة *',
            value: line.unitId.isEmpty ? null : line.unitId,
            options: [
              for (final unit in units)
                AppSelectOption(value: unit.id, label: unit.name),
            ],
            validator: (value) => value == null ? 'اختر الوحدة' : null,
            onChanged: (value) {
              line.unitId = value ?? '';
              onChanged();
            },
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppTextField(
                  label: 'الكمية',
                  required: true,
                  controller: line.quantity,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => onChanged(),
                  validator: (value) => decimalProblem(value, 3),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppTextField(
                  label: 'الفئة',
                  required: true,
                  controller: line.rate,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => onChanged(),
                  validator: (value) =>
                      decimalProblem(value, 2, positive: false),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
