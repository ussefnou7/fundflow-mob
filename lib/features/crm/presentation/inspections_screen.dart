import 'package:flutter/material.dart';
import '../../../core/navigation/app_page_route.dart';
import '../../../core/time/server_clock.dart';
import '../../../core/widgets/app_pagination.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_screen.dart';
import '../data/crm_repository.dart';
import '../domain/crm_models.dart';
import 'inspection_detail_screen.dart';

class InspectionsScreen extends StatefulWidget {
  const InspectionsScreen({
    super.key,
    required this.repository,
    required this.permissions,
  });
  final CrmRepository repository;
  final Set<String> permissions;
  @override
  State<InspectionsScreen> createState() => _InspectionsScreenState();
}

class _InspectionsScreenState extends State<InspectionsScreen> {
  CrmPage<CrmInspection>? _result;
  int _page = 0;
  bool _loading = true;
  Object? _error;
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
      final result = await widget.repository.inspections(page: _page);
      if (mounted) setState(() => _result = result);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(CrmInspection item) async {
    await Navigator.of(context).push(
      AppPageRoute(
        builder: (_) => InspectionDetailScreen(
          repository: widget.repository,
          id: item.id,
          permissions: widget.permissions,
          initialLeadName: item.lead.name,
        ),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _result?.items ?? const <CrmInspection>[];
    return AppScreen(
      title: 'المعاينات',
      subtitle: '${_result?.total ?? 0} معاينة',
      onRefresh: _load,
      body: [
        if (_error != null)
          AppErrorPanel(error: _error, onRetry: _load)
        else
          AppDataTable<CrmInspection>(
            loading: _loading,
            rows: rows,
            onTap: _open,
            columns: const [
              AppTableColumn('الوقت', 120),
              AppTableColumn('العميل', 150),
              AppTableColumn('العنوان', 190),
              AppTableColumn('الحالة', 110),
              AppTableColumn('المحصل', 100, numeric: true),
            ],
            cells: (row) => [
              Text(_dateTime(row.scheduledAt)),
              Hero(
                tag: 'inspection-lead-${row.id}',
                child: Material(
                  color: Colors.transparent,
                  child: AppTableTitle(
                    title: row.lead.name,
                    subtitle: row.lead.mobile,
                  ),
                ),
              ),
              Text(row.address ?? row.lead.address ?? '—'),
              Text(crmInspectionStatusLabels[row.status] ?? row.status),
              Text(row.collectedAmount ?? '—'),
            ],
          ),
        if (_result != null) ...[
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

String _dateTime(String value) {
  final date = serverWallTime(value);
  if (date == null) return '—';
  return '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}  '
      '${date.hour.toString().padLeft(2, '0')}:'
      '${date.minute.toString().padLeft(2, '0')}';
}
