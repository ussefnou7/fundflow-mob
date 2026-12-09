import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_pagination.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/format/app_value.dart';
import '../../../core/widgets/app_stat_card.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../extracts/domain/extract_models.dart';
import '../../extracts/presentation/contractor_extract_screen.dart';
import '../data/settings_repository.dart';
import '../domain/contractor_financial_detail.dart';

class ContractorDetailScreen extends StatefulWidget {
  const ContractorDetailScreen({
    super.key,
    required this.repository,
    required this.contractorId,
    required this.onBack,
  });

  final SettingsRepository repository;
  final String contractorId;
  final VoidCallback onBack;

  @override
  State<ContractorDetailScreen> createState() => _ContractorDetailScreenState();
}

class _ContractorDetailScreenState extends State<ContractorDetailScreen> {
  static const _pageSize = 10;
  ContractorFinancialDetail? _detail;
  String? _expandedId;
  Object? _error;
  int _page = 0;
  bool _loading = true;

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
      final detail = await widget.repository.contractorFinancialDetail(
        widget.contractorId,
      );
      if (mounted) setState(() => _detail = detail);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final detail = _detail;
    if (detail == null) {
      return AppScreen(
        title: 'حساب المقاول',
        onBack: widget.onBack,
        backTooltip: 'العودة للمقاولين',
        onRefresh: _load,
        error: _error,
        onRetry: _load,
        body: [if (_error == null) const AppSkeletonList(rows: 2)],
      );
    }
    final extracts = detail.extracts;
    final visible = extracts
        .skip(_page * _pageSize)
        .take(_pageSize)
        .toList(growable: false);
    return AppScreen(
      title: detail.contractor.name,
      subtitle: '${detail.contractor.code} · ${detail.projectCount} مشروع',
      onBack: widget.onBack,
      backTooltip: 'العودة للمقاولين',
      onRefresh: _load,
      error: _error,
      onRetry: _load,
      body: [
        // An account, not a headline: the three figures side by side.
        AppStatGrid(
          key: const ValueKey('contractor-account'),
          stretchLast: true,
          children: [
            AppStatCard(
              label: 'المستحق',
              value: AppValue.money(detail.due, currency: ''),
              icon: LucideIcons.fileSpreadsheet,
              tone: AppTone.neutral,
            ),
            AppStatCard(
              label: 'المسدّد',
              value: AppValue.money(detail.settled, currency: ''),
              icon: LucideIcons.circleCheck,
              tone: AppTone.success,
              tintValue: true,
            ),
            AppStatCard(
              label: 'المتبقي للمقاول',
              value: AppValue.money(detail.debt, currency: ''),
              icon: LucideIcons.wallet,
              tone: AppTone.warning,
              tintValue: true,
            ),
          ],
        ),
        const SizedBox(height: AppSpace.md),
        if (_loading)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: LinearProgressIndicator(minHeight: 2),
          ),
        if (visible.isEmpty)
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: tokens.line),
            ),
            child: const AppEmptyState(
              icon: LucideIcons.fileSpreadsheet,
              title: 'لا توجد مستخلصات لهذا المقاول',
            ),
          )
        else
          for (final ContractorExtract extract in visible) ...[
            RepaintBoundary(
              child: ContractorExtractCard(
                extract: extract,
                expanded: _expandedId == extract.id,
                showFinancials: true,
                onToggle: () => setState(() {
                  _expandedId = _expandedId == extract.id ? null : extract.id;
                }),
                onPrice: () {},
                onReject: () {},
              ),
            ),
            const SizedBox(height: 10),
          ],
        AppPagination(
          page: _page,
          size: _pageSize,
          total: extracts.length,
          disabled: _loading,
          onChanged: (page) => setState(() => _page = page),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}
