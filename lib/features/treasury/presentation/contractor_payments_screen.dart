import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_pagination.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_toast.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../custody/domain/custody_models.dart' show money, shortDate;
import '../../../core/widgets/app_sheet.dart';
import '../../workflow/data/workflow_repository.dart';
import '../data/treasury_repository.dart';
import '../domain/treasury_models.dart';
import 'treasury_screen.dart';

/// «دفعات المقاولين»: every treasury payment to a contractor, from every
/// treasury. A new one is the treasury's direct expense with a contractor as
/// its evidence; its approval runs in the generic workflow panel of its
/// details (CONTRACTOR_PAYMENT).
class ContractorPaymentsScreen extends StatefulWidget {
  const ContractorPaymentsScreen({
    super.key,
    required this.repository,
    required this.permissions,
    this.workflow,
  });

  final TreasuryRepository repository;
  final Set<String> permissions;
  final WorkflowRepository? workflow;

  @override
  State<ContractorPaymentsScreen> createState() =>
      _ContractorPaymentsScreenState();
}

class _ContractorPaymentsScreenState extends State<ContractorPaymentsScreen> {
  TreasuryMovementPage? _payments;
  String _status = '';
  int _page = 0;
  final int _pageSize = 20;
  bool _loading = true;
  Object? _error;

  bool get _canAdd => widget.permissions.contains('TREASURY_OPERATE');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.repository.contractorPayments(
        status: _status,
        page: _page,
        size: _pageSize,
      );
      if (mounted) setState(() => _payments = page);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add() async {
    try {
      final results = await Future.wait([
        widget.repository.list(),
        widget.repository.expenseOptions(),
      ]);
      if (!mounted) return;
      final treasuries = (results[0] as List<TreasuryAccount>)
          .where((t) => t.active)
          .toList(growable: false);
      if (treasuries.isEmpty) {
        showAppToast(context, 'لا توجد خزنة متاحة', tone: AppTone.warning);
        return;
      }
      final saved = await showContractorPaymentSheet(
        context,
        repository: widget.repository,
        treasuries: treasuries,
        expenseOptions: results[1] as DirectExpenseOptions,
      );
      if (saved == true && mounted) {
        showAppToast(context, 'تم إرسال دفعة المقاول', tone: AppTone.success);
        setState(() => _page = 0);
        await _load();
      }
    } catch (error) {
      if (mounted) {
        showAppToast(context, error.toString(), tone: AppTone.danger);
      }
    }
  }

  Future<void> _open(TreasuryMovement payment) async {
    final changed = await showTreasuryMovementDetail(
      context,
      movement: payment,
      workflow: widget.workflow,
    );
    if (changed == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final payments = _payments;
    return AppScreen(
      title: 'دفعات المقاولين',
      subtitle: payments == null ? null : '${payments.total} دفعة',
      actions: [
        if (_canAdd) AppAddButton(label: 'دفعة جديدة', onPressed: _add),
      ],
      onRefresh: _load,
      error: _error,
      onRetry: _load,
      body: [
        AppSegmented<String>(
          value: _status,
          options: const [
            ('', 'الكل', null),
            ('PENDING', 'بانتظار', null),
            ('EXECUTED', 'منفذة', null),
            ('REJECTED', 'مرفوضة', null),
          ],
          onChanged: (value) {
            setState(() {
              _status = value;
              _page = 0;
            });
            _load();
          },
        ),
        const SizedBox(height: 12),
        AppDataTable<TreasuryMovement>(
          columns: const [
            AppTableColumn('المقاول', 160),
            AppTableColumn('المبلغ', 110, numeric: true),
            AppTableColumn('التاريخ', 96),
            AppTableColumn('الحالة', 120),
            AppTableColumn('الخزنة', 130),
            AppTableColumn('مركز التكلفة', 150),
            AppTableColumn('البيان', 200),
          ],
          rows: payments?.items ?? const [],
          loading: _loading && payments == null,
          empty: const AppEmptyState(
            icon: LucideIcons.inbox,
            title: 'لا توجد دفعات مقاولين',
          ),
          onTap: _open,
          cells: (item) => [
            AppTableTitle(
              title: item.contractorName ?? '—',
              subtitle: item.creatorName,
            ),
            AppMoney(money(item.amount)),
            Text(
              shortDate(item.entryDate),
              style: TextStyle(color: tokens.muted),
            ),
            _statusTag(item.status),
            Text(item.treasuryName, maxLines: 2),
            Text(item.centerName ?? '—', maxLines: 2),
            Text(
              item.description?.isNotEmpty == true ? item.description! : '—',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        if (payments != null && payments.total > payments.size) ...[
          const SizedBox(height: 12),
          AppPagination(
            page: _page,
            size: _pageSize,
            total: payments.total,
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

Widget _statusTag(String status) => switch (status) {
  'PENDING' => const AppTag('بانتظار الموافقة', tone: AppTone.warning),
  'EXECUTED' => const AppTag('منفذة', tone: AppTone.success),
  'REJECTED' => const AppTag('مرفوضة', tone: AppTone.danger),
  _ => AppTag(status),
};
