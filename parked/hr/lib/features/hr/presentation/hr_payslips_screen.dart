import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_pagination.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_table.dart';
import '../data/hr_repository.dart';
import '../domain/hr_models.dart';
import 'hr_widgets.dart';

/// «قسائم المرتب»: the employee's approved payslips.
class HrPayslipsScreen extends StatefulWidget {
  const HrPayslipsScreen({super.key, required this.repository});
  final HrRepository repository;

  @override
  State<HrPayslipsScreen> createState() => _HrPayslipsScreenState();
}

class _HrPayslipsScreenState extends State<HrPayslipsScreen> {
  static const _pageSize = 10;

  List<HrMyPayslip> _rows = const [];
  bool _loading = true;
  Object? _error;
  int _page = 0;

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
      final rows = await widget.repository.payslips();
      if (mounted) setState(() => _rows = rows);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _rows
        .skip(_page * _pageSize)
        .take(_pageSize)
        .toList(growable: false);
    return AppScreen(
      title: 'قسائم المرتب',
      subtitle: 'القسائم المعتمدة وصافي المستحق',
      onRefresh: _load,
      error: _error,
      onRetry: _load,
      body: [
        AppTableHeader(title: 'القسائم', count: _loading ? null : _rows.length),
        AppDataTable<HrMyPayslip>(
          columns: const [
            AppTableColumn('الفترة', 150),
            AppTableColumn('الصافي', 104, numeric: true),
            AppTableColumn('الإجمالي', 104, numeric: true),
            AppTableColumn('تاريخ الصرف', 110),
          ],
          rows: visible,
          loading: _loading,
          cells: (row) => [
            Text(hrRange(hrDate(row.fromDate), hrDate(row.toDate))),
            AppMoney(row.net),
            AppMoney(row.gross),
            Text(row.payDate == null ? '—' : hrDate(row.payDate!)),
          ],
          empty: const AppEmptyState(
            icon: LucideIcons.receiptText,
            title: 'لا توجد قسائم معتمدة',
            message: 'تظهر القسيمة بعد اعتماد فترة المرتب.',
          ),
        ),
        if (_rows.length > _pageSize) ...[
          const SizedBox(height: AppSpace.sm),
          AppPagination(
            page: _page,
            size: _pageSize,
            total: _rows.length,
            onChanged: (page) => setState(() => _page = page),
          ),
        ],
        const SizedBox(height: AppSpace.xl),
      ],
    );
  }
}
