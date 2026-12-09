import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/navigation/app_page_route.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_screen.dart';
import '../data/crm_repository.dart';
import '../domain/crm_models.dart';
import 'lead_file_screen.dart';

class FollowUpsTodayScreen extends StatefulWidget {
  const FollowUpsTodayScreen({
    super.key,
    required this.repository,
    required this.permissions,
  });
  final CrmRepository repository;
  final Set<String> permissions;
  @override
  State<FollowUpsTodayScreen> createState() => _FollowUpsTodayScreenState();
}

class _FollowUpsTodayScreenState extends State<FollowUpsTodayScreen> {
  List<CrmLeadSummary>? _rows;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await widget.repository.dueFollowUps();
      if (mounted) {
        setState(() {
          _rows = rows;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows ?? const <CrmLeadSummary>[];
    return AppScreen(
      title: 'متابعات اليوم',
      subtitle: '${rows.length} متابعة',
      onRefresh: _load,
      body: [
        if (_error != null)
          AppErrorPanel(error: _error, onRetry: _load)
        else
          AppDataTable<CrmLeadSummary>(
            loading: _rows == null,
            rows: rows,
            onTap: (lead) async {
              await Navigator.of(context).push(
                AppPageRoute(
                  builder: (_) => LeadFileScreen(
                    repository: widget.repository,
                    id: lead.id,
                    permissions: widget.permissions,
                    initialSection: 1,
                  ),
                ),
              );
              if (mounted) await _load();
            },
            columns: const [
              AppTableColumn('الاسم', 170),
              AppTableColumn('الموبايل', 150),
              AppTableColumn('الحالة', 130),
              AppTableColumn('المتابعة القادمة', 180),
            ],
            cells: (lead) => [
              Text(lead.name),
              TextButton(
                onPressed: () => launchUrl(Uri.parse('tel:${lead.mobile}')),
                child: Text(lead.mobile),
              ),
              Text(crmLeadStatusLabels[lead.status] ?? lead.status),
              Text(crmEnglishDateTime(lead.nextFollowUpAt)),
            ],
          ),
        const SizedBox(height: 24),
      ],
    );
  }
}
