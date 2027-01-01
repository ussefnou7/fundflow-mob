import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/app_value.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_pagination.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_document.dart';
import '../../../core/widgets/app_freshness.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_swipe_action.dart';
import '../../custody/domain/custody_models.dart' show shortDate;
import '../../extracts/data/extract_repository.dart';
import '../../extracts/presentation/extract_access.dart';
import '../../extracts/presentation/extract_page.dart';
import '../../extracts/presentation/measurement_review_page.dart';
import '../../scm/data/scm_repository.dart';
import '../../scm/domain/scm_models.dart';
import '../../scm/presentation/scm_quotations_screen.dart';
import '../../scm/presentation/scm_screens.dart';
import '../../scm/domain/quotation_models.dart';
import '../../../core/navigation/app_page_route.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/app_decision.dart';
import '../data/workflow_repository.dart';
import '../domain/approval_document.dart';
import '../domain/workflow_models.dart';
import 'approval_document_page.dart';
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
    this.extracts,
    this.onCountChanged,
    this.onOpenPage,
    this.clock = DateTime.now,
  });

  final WorkflowRepository repository;
  final Set<String> permissions;
  final String? currentUserId;
  final ScmRepository? scm;

  /// Reads the extracts and measurements waiting here.
  final ExtractRepository? extracts;
  final ValueChanged<WorkflowInboxCount>? onCountChanged;

  /// Switches the workspace to a page by its label; false when the user has
  /// no such page.
  final bool Function(String label)? onOpenPage;

  /// The current time for «منذ يومين»; tests pass a fixed one.
  final DateTime Function() clock;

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
  /// document's page loads the rest from the server.
  Future<void> _takeRequest() async {
    final target = _approvalRequests.value;
    if (target == null || !mounted) return;
    _approvalRequests.value = null;
    final found = await _inboxRow(target);
    if (!mounted) return;
    final row =
        found ??
        WorkflowInboxRow(
          docType: target.docType,
          docTypeName: 'طلب موافقة',
          docId: target.docId,
          title: target.title,
          submittedBy: const WorkflowPerson(id: '', name: '—'),
          submittedAt: '',
          waitingSince: '',
        );
    await _open(row);
  }

  /// The waiting row a notification is about. A measurement names its extract
  /// only there, so the inbox is asked again when the row is not on screen.
  Future<WorkflowInboxRow?> _inboxRow(_ApprovalTarget target) async {
    // The row of the asked document on one page of the inbox.
    WorkflowInboxRow? find(WorkflowInbox? inbox) =>
        inbox?.items.where((row) => row.docId == target.docId).firstOrNull;
    final shown = find(_inbox);
    if (shown != null || target.docType != 'MEASUREMENT_BATCH') return shown;
    try {
      return find(await widget.repository.inbox());
    } catch (_) {
      // The summary sheet still decides it, and says why loading fails.
      return null;
    }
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

  /// A purchasing document, a quotation, an extract, a measurement or any
  /// [ApprovalDocumentType] opens in full and is decided there.
  /// Reading it needs its view permission like everywhere else: without it
  /// nothing opens and no decision is offered. Other types still use the
  /// summary sheet until their own pages take the decision.
  Future<void> _open(WorkflowInboxRow row) async {
    final opener = _documentOpener(row);
    if (_hasOwnPage(row)) {
      if (opener == null) {
        showAppToast(
          context,
          'لا تملك صلاحية عرض هذا المستند. راجع مسؤول الصلاحيات في شركتك.',
          tone: AppTone.warning,
        );
        return;
      }
      opener();
      return;
    }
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

  /// Whether the document has a page of its own that takes the decision.
  bool _hasOwnPage(WorkflowInboxRow row) =>
      _scmKind(row.docType) != null ||
      _quotationType(row.docType) != null ||
      ApprovalDocumentType.fromCode(row.docType) != null ||
      _extractIdOf(row) != null;

  /// The extract to open for this row: itself, or the one a measurement is
  /// on. Null for other types, and for a measurement whose extract the server
  /// did not name.
  String? _extractIdOf(WorkflowInboxRow row) => switch (row.docType) {
    'CONTRACTOR_EXTRACT' => row.docId,
    'MEASUREMENT_BATCH' => row.parentDocId,
    _ => null,
  };

  /// Opens the extract, or the review of the measurement on it; null when the
  /// user cannot read extracts.
  VoidCallback? _extractOpener(WorkflowInboxRow row, String extractId) {
    final extracts = widget.extracts;
    final access = ExtractAccess(widget.permissions);
    if (extracts == null || !access.view) return null;
    return () async {
      final opened = row.docType == 'MEASUREMENT_BATCH'
          ? openMeasurementReview(
              context,
              repository: extracts,
              extractId: extractId,
              batchId: row.docId,
              access: access,
              workflow: widget.repository,
            )
          : openExtractPage(
              context,
              repository: extracts,
              extractId: extractId,
              permissions: widget.permissions,
              workflow: widget.repository,
            );
      if (await opened && mounted) await _load();
    };
  }

  /// How to reach the full document, or null when this user cannot open it.
  VoidCallback? _documentOpener(WorkflowInboxRow row) {
    final quotationType = _quotationType(row.docType);
    if (quotationType != null) return _quotationOpener(row, quotationType);
    final documentType = ApprovalDocumentType.fromCode(row.docType);
    if (documentType != null) return _approvalDocumentOpener(row, documentType);
    final extractId = _extractIdOf(row);
    if (extractId != null) return _extractOpener(row, extractId);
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
        if (changed && mounted) await _load();
      };
    }
    final page = _pageFor(row.docType);
    final openPage = widget.onOpenPage;
    if (page == null || openPage == null) return null;
    return () => openPage(page);
  }

  /// Opens a document that has no screen of its own outside approvals; null
  /// when this user cannot read it.
  VoidCallback? _approvalDocumentOpener(
    WorkflowInboxRow row,
    ApprovalDocumentType type,
  ) {
    if (!type.canBeReadWith(widget.permissions)) return null;
    return () async {
      final decided = await Navigator.of(context).push<bool>(
        AppPageRoute(
          builder: (_) => ApprovalDocumentPage(
            repository: widget.repository,
            type: type,
            id: row.docId,
            permissions: widget.permissions,
            number: row.number,
            subject: row.title,
          ),
        ),
      );
      if (decided == true && mounted) await _load();
    };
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
          AppRecordList(
            children: [
              for (final row in rows)
                AppSwipeAction(
                  dismissKey: ValueKey('approval-swipe-${row.docId}'),
                  onAction: () => _open(row),
                  child: _ApprovalRow(
                    row: row,
                    now: widget.clock(),
                    onTap: () => _open(row),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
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

/// One waiting document: its type and amount, what it is about, then its
/// number, sender and how long it has waited.
class _ApprovalRow extends StatelessWidget {
  const _ApprovalRow({
    required this.row,
    required this.now,
    required this.onTap,
  });

  /// From this many days a waiting document is highlighted.
  static const _overdueAfterDays = 2;

  final WorkflowInboxRow row;
  final DateTime now;
  final VoidCallback onTap;

  /// Keeps a white ground so the swipe hint shows only beside the row.
  @override
  Widget build(BuildContext context) {
    final waitingDays = _waitingDays;
    return Material(
      color: Colors.white,
      child: AppRecordRow(
        title: row.docTypeName,
        figure: row.amount == null ? null : formatMoney(row.amount!),
        detail: row.title,
        caption: [
          if (row.number?.isNotEmpty == true) row.number!,
          row.submittedBy.name,
        ].join(' · '),
        tag: waitingDays == null
            ? null
            : AppTag(
                approvalWaitingLabel(waitingDays),
                tone: waitingDays >= _overdueAfterDays
                    ? AppTone.warning
                    : AppTone.neutral,
              ),
        onTap: onTap,
      ),
    );
  }

  /// Calendar days since the step reached the user, or null when unknown.
  int? get _waitingDays {
    final since = DateTime.tryParse(row.waitingSince)?.toLocal();
    if (since == null) return null;
    final sinceDay = DateTime.utc(since.year, since.month, since.day);
    final today = DateTime.utc(now.year, now.month, now.day);
    final days = today.difference(sinceDay).inDays;
    return days < 0 ? 0 : days;
  }
}

/// «اليوم», «منذ يومين», «منذ 5 أيام», «منذ 12 يومًا».
String approvalWaitingLabel(int days) => switch (days) {
  <= 0 => 'اليوم',
  1 => 'منذ يوم',
  2 => 'منذ يومين',
  <= 10 => 'منذ $days أيام',
  _ => 'منذ $days يومًا',
};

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
