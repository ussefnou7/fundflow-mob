import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_filter.dart';
import '../../../core/widgets/app_pagination.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_toast.dart';
import '../data/work_orders_repository.dart';
import '../domain/work_order_models.dart';
import 'phase_parts.dart';
import 'work_order_detail_page.dart';
import 'work_order_sheets.dart';

final _orderRequests = ValueNotifier<String?>(null);

/// Opens an order inside «أوامر العمل» (from a notification, after the shell has switched
/// to the page).
void focusWorkOrder(String id) => _orderRequests.value = id;

/// «أوامر العمل»: the company's orders the viewer may see, as on the web: search, a status
/// filter, a paged table, and the order's page in place on a tap.
class WorkOrdersScreen extends StatefulWidget {
  // [canCreate] is WORK_ORDER_MANAGE: new orders and changing an order's manager.
  const WorkOrdersScreen({
    super.key,
    required this.repository,
    required this.canCreate,
    this.viewerId,
  });

  final WorkOrdersRepository repository;
  final bool canCreate;

  /// The signed-in user, who may work on the phases they are responsible for.
  final String? viewerId;

  // Creates the list state.
  @override
  State<WorkOrdersScreen> createState() => _WorkOrdersScreenState();
}

class _WorkOrdersScreenState extends State<WorkOrdersScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  WorkOrderPage? _result;
  String _status = '';
  int _page = 0;
  bool _loading = true;
  Object? _error;
  String? _openedId;

  // Loads the first page and listens for orders a notification asks to open.
  @override
  void initState() {
    super.initState();
    _load();
    _orderRequests.addListener(_takeRequest);
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeRequest());
  }

  // Stops listening and frees the search box.
  @override
  void dispose() {
    _orderRequests.removeListener(_takeRequest);
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  // Opens the order a notification is about.
  void _takeRequest() {
    final id = _orderRequests.value;
    if (id == null || !mounted) return;
    _orderRequests.value = null;
    setState(() => _openedId = id);
  }

  // Reads the current page with the search and the status filter.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.repository.list(
        search: _search.text,
        status: _status,
        page: _page,
      );
      if (mounted) setState(() => _result = result);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // Waits for the typing to pause, then searches from the first page.
  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _page = 0;
      _load();
    });
  }

  // Opens the status filter sheet and reloads when it changes.
  Future<void> _openFilters() async {
    final chosen = await showAppFilterSheet<String>(
      context: context,
      subtitle: 'أوامر العمل',
      initial: _status,
      empty: '',
      isActive: (status) => status.isNotEmpty,
      fields: (context, draft, update) => AppSelect<String>(
        label: 'الحالة',
        value: draft,
        options: [
          const AppSelectOption(value: '', label: 'كل الحالات'),
          for (final status in WorkOrderStatus.values)
            AppSelectOption(value: status.code, label: status.label),
        ],
        onChanged: (value) => update(value ?? ''),
      ),
    );
    if (chosen == null || chosen == _status || !mounted) return;
    setState(() {
      _status = chosen;
      _page = 0;
    });
    _load();
  }

  // Clears the status filter.
  void _clearFilters() {
    setState(() {
      _status = '';
      _page = 0;
    });
    _load();
  }

  // Opens the new-order sheet, then the saved order's page.
  Future<void> _create() async {
    final saved = await showWorkOrderForm(
      context,
      repository: widget.repository,
      canChangeManager: true,
    );
    if (saved == null || !mounted) return;
    showAppToast(context, 'حُفظ أمر العمل');
    setState(() => _openedId = saved.id);
  }

  // The list, or the opened order's page in its place.
  @override
  Widget build(BuildContext context) {
    final openedId = _openedId;
    if (openedId != null) {
      return WorkOrderDetailPage(
        key: ValueKey(openedId),
        repository: widget.repository,
        orderId: openedId,
        canChangeManager: widget.canCreate,
        viewerId: widget.viewerId,
        onBack: () {
          setState(() => _openedId = null);
          _load();
        },
      );
    }
    final rows = _result?.items ?? const <WorkOrderRow>[];
    final statusLabel = _status.isEmpty
        ? ''
        : 'الحالة: ${WorkOrderStatus.of(_status).label}';
    return AppScreen(
      title: 'أوامر العمل',
      subtitle: _result == null ? null : '${_result!.total} أوامر',
      actions: [
        if (widget.canCreate)
          AppAddButton(label: 'أمر عمل', onPressed: _create),
      ],
      onRefresh: _load,
      body: [
        AppSearchFilterBar(
          controller: _search,
          hint: 'ابحث بعنوان الأمر أو رقمه',
          onChanged: _onSearch,
          onOpenFilters: _openFilters,
          summary: statusLabel,
          onClear: _status.isEmpty ? null : _clearFilters,
        ),
        const SizedBox(height: 10),
        if (_error != null)
          AppErrorPanel(error: _error, onRetry: _load)
        else
          AppDataTable<WorkOrderRow>(
            loading: _loading,
            rows: rows,
            onTap: (order) => setState(() => _openedId = order.id),
            empty: const AppEmptyState(
              icon: LucideIcons.clipboardList,
              title: 'لا توجد أوامر عمل',
            ),
            columns: const [
              AppTableColumn('الأمر', 160),
              AppTableColumn('الحالة', 104),
              AppTableColumn('التقدم', 92),
            ],
            cells: (order) => [
              _OrderCell(order: order),
              _StatusCell(order: order),
              _ProgressCell(order: order),
            ],
          ),
        if (_result != null && _result!.total > 0) ...[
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

/// The order's title, number and the «متأخر» warning, in the table's first column.
class _OrderCell extends StatelessWidget {
  // Shows [order]'s title cell.
  const _OrderCell({required this.order});

  final WorkOrderRow order;

  // Stacks the title over the number with «متأخر».
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final flag = TextStyle(
      fontSize: 10.5,
      fontWeight: FontWeight.w700,
      color: AppTokens.danger,
    );
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          order.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: tokens.ink,
          ),
        ),
        Row(
          children: [
            Text(
              order.documentNo,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: tokens.muted,
              ),
            ),
            if (order.overdue) ...[
              const SizedBox(width: 6),
              Text('متأخر', style: flag),
            ],
          ],
        ),
      ],
    );
  }
}

/// The order's status and, under it, «لم يُحصَّل المقدم» for readers of contracts.
class _StatusCell extends StatelessWidget {
  // Shows [order]'s status cell.
  const _StatusCell({required this.order});

  final WorkOrderRow order;

  // Stacks the status tag over the advance warning.
  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AppTag(order.status.label, tone: order.status.tone),
      if (order.advanceOutstanding == true)
        const Text(
          'لم يُحصَّل المقدم',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: AppTokens.warning,
          ),
        ),
    ],
  );
}

/// «1 من 5» with a thin bar and the due day, in the table's last column.
class _ProgressCell extends StatelessWidget {
  // Shows [order]'s progress cell.
  const _ProgressCell({required this.order});

  final WorkOrderRow order;

  // Stacks the count, the bar and the due day.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final share = order.phaseCount == 0
        ? 0.0
        : order.acceptedCount / order.phaseCount;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${order.acceptedCount} من ${order.phaseCount}',
          style: TextStyle(fontSize: 12, color: tokens.ink),
        ),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: LinearProgressIndicator(
            value: share,
            minHeight: 5,
            backgroundColor: tokens.line,
            color: tokens.brand,
          ),
        ),
        Text(
          workOrderDay(order.dueDate, year: false),
          style: TextStyle(fontSize: 10.5, color: tokens.muted),
        ),
      ],
    );
  }
}
