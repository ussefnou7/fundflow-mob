import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/app_value.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_pagination.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_freshness.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_swipe_action.dart';
import '../../custody/domain/custody_models.dart' show shortDate;
import '../../scm/data/scm_repository.dart';
import '../../scm/domain/scm_models.dart';
import '../../scm/presentation/scm_quotations_screen.dart';
import '../../scm/presentation/scm_screens.dart';
import '../../scm/domain/quotation_models.dart';
import '../../../core/navigation/app_page_route.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/app_decision.dart';
import '../data/workflow_repository.dart';
import '../domain/workflow_models.dart';
import 'workflow_panel.dart';

typedef _ApprovalTarget = ({String docType, String docId, String? title});

final _approvalRequests = ValueNotifier<_ApprovalTarget?>(null);

/// Opens one approval's sheet in the approvals page (from a notification,
/// after the workspace has switched to that page).
void openApproval(String docType, String docId, {String? title}) =>
    _approvalRequests.value = (docType: docType, docId: docId, title: title);

class ApprovalsScreen extends StatefulWidget {
  const ApprovalsScreen({
    super.key,
    required this.repository,
    required this.permissions,
    this.currentUserId,
    this.scm,
    this.onCountChanged,
    this.onOpenPage,
  });

  final WorkflowRepository repository;
  final Set<String> permissions;
  final String? currentUserId;
  final ScmRepository? scm;
  final ValueChanged<WorkflowInboxCount>? onCountChanged;

  /// Switches the workspace to a page by its label; false when the user has
  /// no such page.
  final bool Function(String label)? onOpenPage;

  @override
  State<ApprovalsScreen> createState() => _ApprovalsScreenState();
}

class _ApprovalsScreenState extends State<ApprovalsScreen> {
  WorkflowInbox? _inbox;
  int _page = 0;
  bool _loading = true;
  DateTime? _cachedAt;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _approvalRequests.addListener(_takeRequest);
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeRequest());
  }

  @override
  void dispose() {
    _approvalRequests.removeListener(_takeRequest);
    super.dispose();
  }

  /// The row from the inbox when it is there, else enough to decide: the
  /// approval panel loads the rest from the server.
  void _takeRequest() {
    final target = _approvalRequests.value;
    if (target == null || !mounted) return;
    _approvalRequests.value = null;
    final row =
        _inbox?.items.where((row) => row.docId == target.docId).firstOrNull ??
        WorkflowInboxRow(
          docType: target.docType,
          docTypeName: 'طلب موافقة',
          docId: target.docId,
          title: target.title,
          submittedBy: const WorkflowPerson(id: '', name: '—'),
          submittedAt: '',
          waitingSince: '',
        );
    _open(row);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final fresh = Future.wait([
        widget.repository.inbox(page: _page),
        widget.repository.count(),
      ]);
      if (_inbox == null) {
        final cached = await widget.repository.cachedInbox(page: _page);
        if (cached != null && mounted) {
          setState(() {
            _inbox = cached.$1;
            _cachedAt = cached.$2;
          });
        }
      }
      final values = await fresh;
      if (!mounted) return;
      setState(() {
        _inbox = values[0] as WorkflowInbox;
        _cachedAt = null;
      });
      widget.onCountChanged?.call(values[1] as WorkflowInboxCount);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// The decision happens here, as on the web: the row's facts and the
  /// approval panel, for every document type. «فتح المستند» goes to the
  /// full document for anyone who may open it.
  Future<void> _open(WorkflowInboxRow row) async {
    final opener = _documentOpener(row);
    final changed = await showAppSheet<bool>(
      context,
      tall: true,
      builder: (sheetContext) => _ApprovalDetailSheet(
        repository: widget.repository,
        row: row,
        onOpenDocument: opener == null
            ? null
            : () {
                Navigator.pop(sheetContext);
                opener();
              },
      ),
    );
    if (changed == true && mounted) await _load();
  }

  /// How to reach the full document, or null when this user cannot open it.
  VoidCallback? _documentOpener(WorkflowInboxRow row) {
    final quotationType = _quotationType(row.docType);
    if (quotationType != null) return _quotationOpener(row, quotationType);
    final scmKind = _scmKind(row.docType);
    if (scmKind != null) {
      final scm = widget.scm;
      if (scm == null || !_canReadScm(scmKind)) return null;
      return () async {
        final changed = await showScmDocumentDetail(
          context,
          repository: scm,
          kind: scmKind,
          id: row.docId,
          documentNo: row.number ?? '',
          permissions: widget.permissions,
          currentUserId: widget.currentUserId,
          workflow: widget.repository,
        );
        if (changed == true && mounted) await _load();
      };
    }
    final page = _pageFor(row.docType);
    final openPage = widget.onOpenPage;
    if (page == null || openPage == null) return null;
    return () => openPage(page);
  }

  /// Opens the quotation's item with its other quotations beside it, so the
  /// approver compares before deciding; null when this user cannot read quotations.
  VoidCallback? _quotationOpener(WorkflowInboxRow row, QuotationType type) {
    final scm = widget.scm;
    if (scm == null || !QuotationAccess(widget.permissions).read) return null;
    return () async {
      try {
        final quotation = await scm.quotations.quotation(type, row.docId);
        if (!mounted) return;
        await Navigator.of(context).push(
          AppPageRoute(
            builder: (_) => QuotationItemScreen(
              scm: scm,
              itemId: quotation.estimateItemId,
              initialType: type,
              permissions: widget.permissions,
              currentUserId: widget.currentUserId,
              workflow: widget.repository,
            ),
          ),
        );
        if (mounted) await _load();
      } catch (error) {
        if (mounted) {
          showAppToast(context, error.toString(), tone: AppTone.danger);
        }
      }
    };
  }

  /// Mirrors who may read each purchasing document on the server.
  bool _canReadScm(ScmDocumentKind kind) {
    bool any(List<String> codes) => codes.any(widget.permissions.contains);
    return switch (kind) {
      ScmDocumentKind.requests => any([
        'SCM_REQUESTS_VIEW',
        'SCM_REQUESTS_APPROVE',
      ]),
      ScmDocumentKind.orders => any([
        'SCM_ORDERS_VIEW',
        'SCM_ORDERS_MANAGE',
        'SCM_ORDERS_APPROVE',
      ]),
      ScmDocumentKind.receipts => any(['SCM_RECEIPTS_VIEW']),
      ScmDocumentKind.cashPurchases => any(['SCM_CASH_PURCHASES_VIEW']),
    };
  }

  @override
  Widget build(BuildContext context) {
    final rows = _inbox?.items ?? const <WorkflowInboxRow>[];
    return AppScreen(
      title: 'طلبات الموافقة',
      subtitle: 'كل المستندات التي تنتظر موافقتك',
      onRefresh: _load,
      body: [
        if (_cachedAt != null) ...[
          AppFreshnessNotice(savedAt: _cachedAt!),
          const SizedBox(height: 10),
        ],
        if (_loading && _inbox != null) ...[
          const SizedBox(height: 10),
          const LinearProgressIndicator(minHeight: 2),
        ],
        const SizedBox(height: 12),
        if (_error != null)
          AppErrorPanel(error: _error, onRetry: _load)
        else if (_loading && _inbox == null)
          const AppSkeletonList()
        else if (rows.isEmpty)
          AppEmptyState(
            icon: LucideIcons.inbox,
            title: 'لا شيء ينتظر موافقتك',
            message: 'أي طلب يصل إليك سيظهر هنا ويصلك إشعار به.',
          )
        else ...[
          for (final row in rows) ...[
            AppSwipeAction(
              dismissKey: ValueKey('approval-swipe-${row.docId}'),
              onAction: () => _open(row),
              child: _ApprovalCard(row: row, onTap: () => _open(row)),
            ),
            const SizedBox(height: 10),
          ],
          AppPagination(
            page: _page,
            size: _inbox!.size,
            total: _inbox!.total,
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

class _ApprovalCard extends StatelessWidget {
  const _ApprovalCard({required this.row, required this.onTap});
  final WorkflowInboxRow row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: context.tokens.line),
    ),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: context.tokens.wash,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    LucideIcons.fileCheck2,
                    color: context.tokens.brandStrong,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${row.docTypeName}${row.number?.isNotEmpty == true ? ' ${row.number}' : ''}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      if (row.title?.isNotEmpty == true)
                        Text(
                          row.title!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.tokens.muted,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                const Icon(LucideIcons.chevronLeft, size: 18),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (row.step?.isNotEmpty == true)
                  AppTag(row.step!, icon: LucideIcons.route),
                AppTag(row.submittedBy.name, icon: LucideIcons.user),
                AppTag(shortDate(row.submittedAt), icon: LucideIcons.calendar),
              ],
            ),
            if (row.amount != null) ...[
              const SizedBox(height: 10),
              AppMoney(formatMoney(row.amount!)),
            ],
          ],
        ),
      ),
    ),
  );
}

class _ApprovalDetailSheet extends StatelessWidget {
  const _ApprovalDetailSheet({
    required this.repository,
    required this.row,
    this.onOpenDocument,
  });
  final WorkflowRepository repository;
  final WorkflowInboxRow row;
  final VoidCallback? onOpenDocument;

  @override
  Widget build(BuildContext context) => AppSheetScaffold(
    title:
        '${row.docTypeName}${row.number?.isNotEmpty == true ? ' ${row.number}' : ''}',
    subtitle: row.title ?? 'تفاصيل دورة الموافقة',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (row.submittedBy.id.isNotEmpty)
          _Fact(label: 'مقدم الطلب', value: row.submittedBy.name),
        if (row.submittedAt.isNotEmpty)
          _Fact(label: 'تاريخ الإرسال', value: shortDate(row.submittedAt)),
        if (row.step?.isNotEmpty == true)
          _Fact(label: 'الخطوة', value: row.step!),
        if (row.amount != null)
          _Fact(label: 'القيمة', value: formatMoney(row.amount!)),
        if (onOpenDocument != null) ...[
          const SizedBox(height: AppSpace.xs),
          AppToolbar(
            tools: [
              AppTool(
                label: 'فتح المستند',
                icon: LucideIcons.fileSearch,
                onTap: onOpenDocument,
              ),
            ],
          ),
        ],
        const SizedBox(height: AppSpace.sm),
        WorkflowPanel(
          repository: repository,
          docType: row.docType,
          docId: row.docId,
          onChanged: () => Navigator.pop(context, true),
        ),
      ],
    ),
  );
}

/// The workspace page that holds each non-purchasing document type.
String? _pageFor(String docType) => switch (docType) {
  'CONTRACTOR_EXTRACT' || 'MEASUREMENT_BATCH' => 'المستخلصات',
  'CUSTODY_REQUEST' => 'طلبات العهدة',
  'CONTRACTOR_PAYMENT' => 'دفعات المقاولين',
  'CONTRACTOR_CLIENT_PAYMENT' => 'مراكز التكلفة',
  'TREASURY_OPERATION' ||
  'TREASURY_DISBURSEMENT' ||
  'INTERCOMPANY_LOAN_PAYOUT' ||
  'INTERCOMPANY_LOAN_REPAYMENT' => 'الخزن',
  _ => null,
};

/// The quotation type behind an approval row, or null for any other document.
QuotationType? _quotationType(String docType) => switch (docType) {
  'MATERIAL_QUOTATION' => QuotationType.material,
  'CONTRACTOR_QUOTATION' => QuotationType.contractor,
  _ => null,
};

ScmDocumentKind? _scmKind(String docType) => switch (docType) {
  'PURCHASE_REQUEST' => ScmDocumentKind.requests,
  'PURCHASE_ORDER' => ScmDocumentKind.orders,
  'RECEIPT' => ScmDocumentKind.receipts,
  'CASH_PURCHASE' => ScmDocumentKind.cashPurchases,
  _ => null,
};

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});
  final String label, value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        SizedBox(
          width: 110,
          child: Text(label, style: TextStyle(color: context.tokens.muted)),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}
