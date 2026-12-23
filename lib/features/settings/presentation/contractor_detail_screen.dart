import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_page.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_pagination.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/format/app_value.dart';
import '../../../core/widgets/app_stat_card.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../extracts/data/extract_repository.dart';
import '../../extracts/domain/extract_models.dart';
import '../../extracts/presentation/contractor_extract_screen.dart';
import '../data/settings_repository.dart';
import '../domain/contractor_financial_detail.dart';

/// One contractor's account across the company's projects: the three figures
/// from the financials, and its extracts paged from the extracts list.
class ContractorDetailScreen extends StatefulWidget {
  const ContractorDetailScreen({
    super.key,
    required this.repository,
    this.extracts,
    required this.contractorId,
    required this.onBack,
  });

  final SettingsRepository repository;

  /// Null without CONTRACTOR_EXTRACT_VIEW: the figures show, the extracts do not.
  final ExtractRepository? extracts;
  final String contractorId;
  final VoidCallback onBack;

  @override
  State<ContractorDetailScreen> createState() => _ContractorDetailScreenState();
}

class _ContractorDetailScreenState extends State<ContractorDetailScreen> {
  static const _pageSize = 10;
  ContractorFinancialDetail? _detail;
  ApiPage<ContractorExtract> _extracts = ApiPage.empty(size: _pageSize);
  String? _expandedId;
  Object? _error;
  int _page = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Loads the contractor's figures and the current page of its extracts.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final (detail, extracts) = await (
        widget.repository.contractorFinancialDetail(widget.contractorId),
        _fetchExtracts(),
      ).wait;
      if (mounted) {
        setState(() {
          _detail = detail;
          _extracts = extracts;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // The current page of the contractor's extracts, or none without the extracts permission.
  Future<ApiPage<ContractorExtract>> _fetchExtracts() async {
    final repository = widget.extracts;
    if (repository == null) return ApiPage.empty(size: _pageSize);
    return repository.page(
      contractorId: widget.contractorId,
      page: _page,
      size: _pageSize,
    );
  }

  /// Moves to another page of extracts; the figures above stay as loaded.
  Future<void> _openPage(int page) async {
    setState(() {
      _page = page;
      _loading = true;
      _error = null;
    });
    try {
      final extracts = await _fetchExtracts();
      if (mounted && page == _page) setState(() => _extracts = extracts);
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
    final visible = _extracts.items;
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
          total: _extracts.total,
          disabled: _loading,
          onChanged: _openPage,
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}
