import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/exact_decimal.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/format/app_value.dart';
import '../../../core/network/api_page.dart';
import '../../../core/network/statement_page.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_filter.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_stat_card.dart';
import '../../../core/widgets/app_document.dart';
import '../../../core/widgets/app_pagination.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../custody/presentation/custody_widgets.dart';
import '../../extracts/domain/extract_models.dart';
import '../../extracts/data/extract_repository.dart';
import '../../extracts/presentation/client_payments_tab.dart';
import '../../extracts/presentation/extract_page.dart';
import '../../extracts/presentation/extract_rows.dart';
import '../../workflow/data/workflow_repository.dart';
import '../data/settings_repository.dart';
import '../domain/cost_center_financial_detail.dart';
import 'settings_widgets.dart';

/// The single cost centre file, as on the web: what the client owes, what the
/// contractors are owed, the cash and the profit, then a tab for each. Every
/// figure comes from the server. The phone only reads; the contract is edited
/// on the web.
class CostCenterDetailScreen extends StatefulWidget {
  const CostCenterDetailScreen({
    super.key,
    required this.repository,
    required this.centerId,
    required this.onBack,
    this.canViewContract = false,
    this.onEdit,
    this.extracts,
    this.workflow,
    this.canCreateClientPayment = false,
  });

  final SettingsRepository repository;
  final String centerId;
  final VoidCallback onBack;

  /// CLIENT_CONTRACT_VIEW: the contract tab and its card.
  final bool canViewContract;

  /// Opens the centre's edit sheet; true when it saved.
  final Future<bool> Function()? onEdit;

  /// «دفعات العميل» tab on a project: the client paying its contractors
  /// directly. Hidden without it.
  final ExtractRepository? extracts;
  final WorkflowRepository? workflow;

  /// CONTRACTOR_EXTRACT_CREATE: adds a client payment from the tab.
  final bool canCreateClientPayment;

  @override
  State<CostCenterDetailScreen> createState() => _CostCenterDetailScreenState();
}

enum _Tab {
  client,
  contract,
  contractors,
  extracts,
  clientPayments,
  snag,
  administrative,
}

class _CostCenterDetailScreenState extends State<CostCenterDetailScreen> {
  CostCenterFinancialDetail? _detail;
  _Tab? _tab;
  Object? _error;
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
      final detail = await widget.repository.costCenterFinancial(
        widget.centerId,
      );
      if (!mounted) return;
      setState(() => _detail = detail);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit() async {
    if (await widget.onEdit?.call() == true) await _load();
  }

  bool _showClientPayments(CostCenterFinancialDetail detail) =>
      widget.extracts != null && detail.center.type != 'OFFICE';

  bool _showContract(CostCenterFinancialDetail detail) =>
      widget.canViewContract && detail.center.type != 'OFFICE';

  List<AppTab<_Tab>> _tabs(CostCenterFinancialDetail detail) => [
    if (detail.client != null)
      AppTab(
        _Tab.client,
        'كشف حساب العميل',
        count: detail.client!.movementCount,
      ),
    if (_showContract(detail)) const AppTab(_Tab.contract, 'العقد'),
    AppTab(
      _Tab.contractors,
      'المقاولون',
      count: detail.contractors.items.length,
    ),
    // The extracts are read through the extracts list, so they need its permission.
    if (widget.extracts != null)
      AppTab(_Tab.extracts, 'مستخلصات المقاولين', count: detail.extractCount),
    if (_showClientPayments(detail))
      const AppTab(_Tab.clientPayments, 'دفعات العميل'),
    AppTab(_Tab.snag, 'الـ Snag', count: detail.snag.items.length),
    AppTab(
      _Tab.administrative,
      'المصروفات الإدارية',
      count: detail.administrative.items.length,
    ),
  ];

  // Pass the centre’s server-calculated collection to its read-only contract tab.
  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    final center = detail?.center;
    if (detail == null || center == null) {
      return AppScreen(
        title: 'مركز التكلفة',
        onBack: widget.onBack,
        onRefresh: _load,
        error: _error,
        onRetry: _load,
        body: [if (_error == null) const AppSkeletonList(rows: 3)],
      );
    }
    final tab =
        _tab ?? (detail.client != null ? _Tab.client : _Tab.contractors);
    return AppScreen(
      title: center.name,
      subtitle:
          '${center.code} · ${center.type == 'OFFICE' ? 'مكتب' : 'مشروع'}',
      onBack: widget.onBack,
      actions: [
        AppTag(
          center.active ? 'نشط' : 'غير نشط',
          tone: center.active ? AppTone.success : AppTone.neutral,
        ),
        if (widget.onEdit != null)
          AppEditButton(tooltip: 'تعديل مركز التكلفة', onPressed: _edit),
      ],
      onRefresh: _load,
      error: _error,
      onRetry: _load,
      tabs: AppTabs<_Tab>(
        value: tab,
        tabs: _tabs(detail),
        onChanged: (value) => setState(() => _tab = value),
      ),
      body: [
        if (_loading)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: LinearProgressIndicator(minHeight: 2),
          ),
        switch (tab) {
          _Tab.client => _ClientStatement(
            repository: widget.repository,
            centerId: detail.center.id,
            client: detail.client!,
          ),
          _Tab.contract => _ContractTab(
            key: ValueKey(center.id),
            summary: detail.contract,
            repository: widget.repository,
            centerId: center.id,
          ),
          _Tab.contractors => _ContractorsTable(detail: detail),
          _Tab.extracts => _CenterExtracts(
            repository: widget.extracts!,
            centerId: detail.center.id,
          ),
          _Tab.clientPayments => ClientPaymentsTab(
            repository: widget.extracts!,
            workflow: widget.workflow,
            centerId: center.id,
            canCreate: widget.canCreateClientPayment,
            onChanged: _load,
          ),
          _Tab.snag => _SnagTab(detail: detail),
          _Tab.administrative => _SpendingTable(
            lines: detail.administrative.items,
            empty: 'لا توجد مصروفات إدارية على هذا المركز',
          ),
        },
        const SizedBox(height: 24),
      ],
      hero: _SummaryCards(
        detail: detail,
        showContract: _showContract(detail),
        onOpen: (target) => setState(() => _tab = target),
      ),
    );
  }
}

String _money(String value) => accountMoney(value);
bool _negative(String value) =>
    (ExactDecimal.tryParse(value) ?? ExactDecimal.zero).compareTo(
      ExactDecimal.zero,
    ) <
    0;
bool _zero(String value) =>
    (ExactDecimal.tryParse(value) ?? ExactDecimal.zero).compareTo(
      ExactDecimal.zero,
    ) ==
    0;

String _date(String value) {
  final date = DateTime.tryParse(value);
  if (date == null) return value.isEmpty ? '—' : value;
  return '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';
}

Widget _amount(String value, {bool strong = false, Color? color}) => Text(
  _money(value),
  textDirection: TextDirection.ltr,
  style: TextStyle(
    fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
    color: color,
    fontFeatures: const [FontFeature.tabularFigures()],
  ),
);

/// A card per question, then the side figures; each opens the tab behind it.
class _SummaryCards extends StatelessWidget {
  const _SummaryCards({
    required this.detail,
    required this.showContract,
    required this.onOpen,
  });

  final CostCenterFinancialDetail detail;
  final bool showContract;
  final ValueChanged<_Tab> onOpen;

  // A negative fixed-price remainder is an overpayment.
  @override
  Widget build(BuildContext context) {
    final client = detail.client;
    final owed = detail.clientOwed;
    final cashShort = _negative(detail.actual.difference);
    final contract = detail.contract;
    final overContract = contract != null && _negative(contract.remaining);
    final profits = detail.profits;
    // Present only on a centre opened by accepting another company's assignments.
    final executed = detail.executedAssignments;
    AppValue amount(String value) =>
        AppValue.money(value.replaceFirst('-', ''), currency: '');
    AppValue signed(String value) => AppValue.money(value, currency: '');
    final cards = <Widget>[
      if (client != null && owed != null)
        AppStatCard(
          label: 'العميل',
          icon: LucideIcons.userRound,
          value: amount(owed),
          caption: _negative(owed) ? 'رصيد دائن للعميل' : 'مستحق على العميل',
          accent: const Color(0xff287f8d),
          tintValue: true,
          breakdown: [
            ('المحمَّل', signed(client.charged)),
            ('المحصَّل', signed(client.credited)),
          ],
          onTap: () => onOpen(_Tab.client),
        ),
      AppStatCard(
        label: 'المقاولون',
        icon: LucideIcons.hardHat,
        value: signed(detail.contractors.debt),
        caption: 'مستحق للمقاولين',
        tone: AppTone.warning,
        tintValue: true,
        breakdown: [
          ('المستحق', signed(detail.contractors.due)),
          ('المدفوع', signed(detail.contractors.paid)),
        ],
        onTap: () => onOpen(_Tab.contractors),
      ),
      AppStatCard(
        label: 'النقدية',
        icon: LucideIcons.banknote,
        value: amount(detail.actual.difference),
        caption: cashShort ? 'تمويل الشركة للمشروع' : 'صافي النقدية في المشروع',
        tone: cashShort ? AppTone.danger : AppTone.success,
        tintValue: true,
        breakdown: [
          ('الداخل', signed(detail.actual.deposits)),
          ('الخارج', signed(detail.actual.spent)),
        ],
      ),
      if (executed != null)
        AppStatCard(
          label: 'الإسناد الوارد',
          icon: LucideIcons.handshake,
          value: signed(executed.due),
          caption: 'مستحق لنا من الشركة المسندة',
          accent: const Color(0xff287f8d),
          tintValue: true,
          breakdown: [
            ('المستخلصات المعتمدة', signed(executed.claimed)),
            ('المقبوض', signed(executed.received)),
            ('تكلفة التنفيذ', signed(executed.cost)),
            ('الربح', signed(executed.profit)),
          ],
        ),
      if (profits != null)
        AppStatCard(
          label: 'الأرباح',
          icon: LucideIcons.trendingUp,
          value: signed(profits.total),
          caption: 'إجمالي الربح',
          accent: const Color(0xff5b4bb7),
          tintValue: true,
          breakdown: [
            ('الأتعاب', signed(profits.fees)),
            ('فرق الأسعار', signed(profits.priceDifference)),
            ('خصومات على المقاول', signed(profits.contractorDeductions)),
            ('التوفير من المقاولين', signed(profits.savings)),
          ],
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppStatGrid(children: cards),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _MiniCard(
              label: 'الـ Snag',
              icon: LucideIcons.triangleAlert,
              value: _zero(detail.snag.total) ? null : detail.snag.total,
              onTap: () => onOpen(_Tab.snag),
            ),
            _MiniCard(
              label: 'المصروفات الإدارية',
              icon: LucideIcons.building2,
              value: _zero(detail.administrative.total)
                  ? null
                  : detail.administrative.total,
              onTap: () => onOpen(_Tab.administrative),
            ),
            if (showContract)
              _MiniCard(
                label: contract == null
                    ? 'قيمة العقد'
                    : overContract
                    ? (contract.billingType == 'FIXED_PRICE'
                          ? 'تحصيل زائد'
                          : 'تجاوز قيمة العقد')
                    : 'المتبقي من العقد',
                icon: LucideIcons.fileText,
                value: contract?.remaining.replaceFirst('-', ''),
                emptyText: 'لا يوجد عقد',
                warning: overContract,
                onTap: () => onOpen(_Tab.contract),
              ),
          ],
        ),
      ],
    );
  }
}

class _MiniCard extends StatelessWidget {
  const _MiniCard({
    required this.label,
    required this.icon,
    required this.value,
    required this.onTap,
    this.emptyText = 'لا يوجد',
    this.warning = false,
  });

  final String label, emptyText;
  final IconData icon;
  final String? value;
  final bool warning;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final color = warning ? AppTokens.danger : tokens.ink;
    return Material(
      color: warning ? AppTokens.danger.withValues(alpha: .06) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: warning ? AppTokens.danger.withValues(alpha: .3) : tokens.line,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: warning ? color : tokens.muted),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: tokens.muted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                value == null ? emptyText : _money(value!),
                textDirection: value == null ? null : TextDirection.ltr,
                style: TextStyle(
                  color: value == null ? tokens.muted : color,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.note});
  final String text;
  final String? note;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8, top: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text, style: const TextStyle(fontWeight: FontWeight.w800)),
        if (note != null)
          Text(
            note!,
            style: TextStyle(color: context.tokens.muted, fontSize: 11.5),
          ),
      ],
    ),
  );
}

/// The client's statement: the months, then the lines one page at a time
/// from the server with the balance carried in from the pages before.
class _ClientStatement extends StatefulWidget {
  const _ClientStatement({
    required this.repository,
    required this.centerId,
    required this.client,
  });
  final SettingsRepository repository;
  final String centerId;
  final ClientAccount client;

  @override
  State<_ClientStatement> createState() => _ClientStatementState();
}

class _ClientStatementState extends State<_ClientStatement> {
  static const _pageSize = 50;
  int _page = 0;
  StatementPage<ClientMovement>? _lines;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Loads the current page of the statement; an older answer is dropped.
  Future<void> _load() async {
    final page = _page;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final lines = await widget.repository.clientStatement(
        widget.centerId,
        page: page,
        size: _pageSize,
      );
      if (mounted && page == _page) setState(() => _lines = lines);
    } catch (error) {
      if (mounted && page == _page) setState(() => _error = error);
    } finally {
      if (mounted && page == _page) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final client = widget.client;
    final lines = _lines;
    if (client.movementCount == 0) {
      return const AppDataTable<ClientMovement>(
        rows: [],
        columns: [],
        cells: _noCells,
        empty: AppEmptyState(
          icon: LucideIcons.receiptText,
          title: 'لا توجد حركات على حساب العميل',
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('الشهور'),
        AppDataTable(
          rows: client.months,
          columns: const [
            AppTableColumn('الشهر', 78),
            AppTableColumn('المحمَّل', 92, numeric: true),
            AppTableColumn('المغطّى', 92, numeric: true),
            AppTableColumn('الباقي', 92, numeric: true),
          ],
          cells: (month) => [
            Text(month.month, textDirection: TextDirection.ltr),
            _amount(month.charged),
            _amount(month.covered),
            _amount(month.remaining, strong: true),
          ],
        ),
        const SizedBox(height: 14),
        const _Heading('كشف الحركات'),
        if (_error != null) ...[
          MessagePanel(message: _error.toString(), onRetry: _load),
          const SizedBox(height: 12),
        ],
        if (lines != null && lines.lines.page > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                const Expanded(child: Text('رصيد ما قبل الصفحة')),
                _amount(lines.openingBalance, strong: true),
              ],
            ),
          ),
        AppDataTable<ClientMovement>(
          loading: _loading && lines == null,
          rows: lines?.lines.items ?? const [],
          columns: const [
            AppTableColumn('التاريخ', 100),
            AppTableColumn('النوع', 140),
            AppTableColumn('البيان', 190),
            AppTableColumn('المحمَّل', 110, numeric: true),
            AppTableColumn('المحصَّل', 110, numeric: true),
            AppTableColumn('الرصيد', 120, numeric: true),
          ],
          cells: (line) => [
            Text(_date(line.date), textDirection: TextDirection.ltr),
            AppTableTitle(
              title: clientMovementKindLabels[line.kind] ?? line.kind,
              subtitle: line.shownReference,
            ),
            AppTableTitle(
              title: line.description?.isNotEmpty == true
                  ? line.description!
                  : '—',
              subtitle: line.party,
            ),
            _zero(line.charge) ? const Text('—') : _amount(line.charge),
            _zero(line.credit) ? const Text('—') : _amount(line.credit),
            _amount(line.balance, strong: true),
          ],
        ),
        AppPagination(
          page: _page,
          size: _pageSize,
          total: lines?.lines.total ?? client.movementCount,
          disabled: _loading,
          onChanged: (page) {
            setState(() => _page = page);
            _load();
          },
        ),
      ],
    );
  }
}

List<Widget> _noCells(Object? _) => const [];

class _ContractorsTable extends StatefulWidget {
  const _ContractorsTable({required this.detail});
  final CostCenterFinancialDetail detail;

  @override
  State<_ContractorsTable> createState() => _ContractorsTableState();
}

class _ContractorsTableState extends State<_ContractorsTable> {
  static const _size = 20;
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final rows = widget.detail.contractors.items;
    final visible = rows
        .skip(_page * _size)
        .take(_size)
        .toList(growable: false);
    return Column(
      children: [
        AppDataTable<CenterContractorLine>(
          rows: visible,
          empty: const AppEmptyState(
            icon: LucideIcons.hardHat,
            title: 'لا يوجد مقاولون على هذا المركز',
          ),
          columns: const [
            AppTableColumn('المقاول', 160),
            AppTableColumn('المستحق', 110, numeric: true),
            AppTableColumn('المدفوع من الشركة', 120, numeric: true),
            AppTableColumn('المدفوع من العميل', 120, numeric: true),
            AppTableColumn('الرصيد المستحق', 120, numeric: true),
          ],
          cells: (line) => [
            Text(line.contractorName, maxLines: 2),
            _amount(line.due),
            _amount(line.paidByCompany),
            _amount(line.paidByClient),
            _amount(line.debt, strong: true),
          ],
        ),
        if (rows.length > _size) ...[
          const SizedBox(height: 10),
          AppPagination(
            page: _page,
            size: _size,
            total: rows.length,
            onChanged: (page) => setState(() => _page = page),
          ),
        ],
      ],
    );
  }
}

class _SpendingTable extends StatefulWidget {
  const _SpendingTable({required this.lines, required this.empty});
  final List<CenterSpendingLine> lines;
  final String empty;

  @override
  State<_SpendingTable> createState() => _SpendingTableState();
}

class _SpendingTableState extends State<_SpendingTable> {
  static const _size = 20;
  int _page = 0;

  @override
  void didUpdateWidget(covariant _SpendingTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.lines, widget.lines)) _page = 0;
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.lines
        .skip(_page * _size)
        .take(_size)
        .toList(growable: false);
    return Column(
      children: [
        AppDataTable<CenterSpendingLine>(
          rows: visible,
          empty: AppEmptyState(icon: LucideIcons.receipt, title: widget.empty),
          columns: const [
            AppTableColumn('التاريخ', 100),
            AppTableColumn('المصدر', 80),
            AppTableColumn('البيان', 190),
            AppTableColumn('بند الصرف', 140),
            AppTableColumn('المبلغ', 110, numeric: true),
          ],
          cells: (line) => [
            Text(_date(line.date), textDirection: TextDirection.ltr),
            Text(centerSpendingSourceLabels[line.type] ?? line.type),
            Text(
              line.description?.isNotEmpty == true ? line.description! : '—',
              maxLines: 2,
            ),
            Text(line.categoryName ?? '—'),
            _amount(line.amount, strong: true),
          ],
        ),
        if (widget.lines.length > _size) ...[
          const SizedBox(height: 10),
          AppPagination(
            page: _page,
            size: _size,
            total: widget.lines.length,
            onChanged: (page) => setState(() => _page = page),
          ),
        ],
      ],
    );
  }
}

class _SnagTab extends StatelessWidget {
  const _SnagTab({required this.detail});
  final CostCenterFinancialDetail detail;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _SpendingTable(
        lines: detail.snag.items,
        empty: 'لا توجد مصروفات Snag على هذا المركز',
      ),
      if (detail.snag.unmarked.isNotEmpty) ...[
        const SizedBox(height: 14),
        const _Heading(
          'اتجاهها Snag بلا علامة',
          note:
              'هذه المصروفات محمَّلة على العميل لأنها غير معلَّمة Snag. '
              'علِّمها من بند العهدة أو حركة الخزنة إن كانت على الشركة.',
        ),
        _SpendingTable(lines: detail.snag.unmarked, empty: ''),
      ],
    ],
  );
}

/// The client contract, read only; it is created and changed on the web.
class _ContractTab extends StatefulWidget {
  // Bind the cards to the same centre as the contract.
  const _ContractTab({
    super.key,
    required this.summary,
    required this.repository,
    required this.centerId,
  });
  final ClientContractSummary? summary;
  final SettingsRepository repository;
  final String centerId;

  @override
  State<_ContractTab> createState() => _ContractTabState();
}

class _ContractTabState extends State<_ContractTab> {
  late Future<ClientContract?> _contract = widget.repository.clientContract(
    widget.centerId,
  );

  // Display executed changes and collection amounts without inferring payments from the agreement.
  @override
  Widget build(BuildContext context) => FutureBuilder<ClientContract?>(
    future: _contract,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const AppSkeletonList(rows: 2);
      }
      if (snapshot.hasError) {
        return MessagePanel(
          message: snapshot.error.toString(),
          onRetry: () => setState(() {
            _contract = widget.repository.clientContract(widget.centerId);
          }),
        );
      }
      final contract = snapshot.data;
      if (contract == null) {
        return const AppDataTable<Object>(
          rows: [],
          columns: [],
          cells: _noCells,
          empty: AppEmptyState(
            icon: LucideIcons.fileText,
            title: 'لا يوجد عقد لهذا المشروع',
            message: 'يُسجَّل العقد من نسخة الويب.',
          ),
        );
      }
      final tokens = context.tokens;
      final advance = contract.advanceAmount == null
          ? '—'
          : '${_money(contract.advanceAmount!)}'
                '${contract.advancePercent == null ? '' : ' · ${contract.advancePercent}%'}';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: tokens.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'عقد رقم ${contract.contractNo}',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'تاريخ العقد ${_date(contract.contractDate)}',
                            style: TextStyle(color: tokens.muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    AppTag(
                      clientContractStatusLabels[contract.status] ??
                          contract.status,
                      tone: switch (contract.status) {
                        'ACTIVE' => AppTone.success,
                        'ENDED' => AppTone.neutral,
                        _ => AppTone.warning,
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final half = (constraints.maxWidth - 8) / 2;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (label, value) in [
                          ('قيمة العقد', _money(contract.contractValue)),
                          ('الإضافات', _money(contract.additionsTotal)),
                          ('إجمالي العقد', _money(contract.totalValue)),
                          ('المقدَّم', advance),
                          if (widget.summary?.billingType == 'FIXED_PRICE')
                            ('طريقة التحصيل', 'سعر ثابت'),
                          if (widget.summary?.collection case final collection?
                              when contract.status != 'DRAFT') ...[
                            ('المحصّل', _money(collection.settled)),
                            ('نسبة التحصيل', '${collection.settledPercent}%'),
                            (
                              'المحصّل من المقدم',
                              _money(collection.advanceSettled),
                            ),
                            (
                              'الباقي من المقدم',
                              _money(collection.advanceRemaining),
                            ),
                            (
                              'بعد المقدم',
                              _money(collection.settledAfterAdvance),
                            ),
                          ],
                          ('البداية', _date(contract.fromDate)),
                          ('النهاية', _date(contract.toDate)),
                          ('المدة', '${contract.durationDays} يوم'),
                          ('صور العقد', '${contract.attachmentCount}'),
                        ])
                          SizedBox(
                            width: half,
                            child: _Fact(label: label, value: value),
                          ),
                      ],
                    );
                  },
                ),
                if (contract.terms?.isNotEmpty == true) ...[
                  const SizedBox(height: 12),
                  Text(
                    'الشروط',
                    style: TextStyle(
                      color: tokens.muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(contract.terms!),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          const _Heading('أوامر التغيير النافذة'),
          AppDataTable(
            rows: contract.addenda,
            empty: const AppEmptyState(
              icon: LucideIcons.filePlus2,
              title: 'لا توجد أوامر تغيير نافذة',
            ),
            columns: const [
              AppTableColumn('البيان', 190),
              AppTableColumn('القيمة', 110, numeric: true),
              AppTableColumn('أضافه', 120),
              AppTableColumn('التاريخ', 100),
            ],
            cells: (item) => [
              Text(item.description, maxLines: 2),
              _amount(item.amount, strong: true),
              Text(item.creatorName),
              Text(_date(item.createdAt), textDirection: TextDirection.ltr),
            ],
          ),
        ],
      );
    },
  );
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});
  final String label, value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: context.tokens.canvas,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: context.tokens.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: context.tokens.muted,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
        ),
      ],
    ),
  );
}

/// The centre's extracts, one page at a time from the server: the search,
/// the status filter and the paging all run there; the rows are the ones
/// the extracts screen shows.
class _CenterExtracts extends StatefulWidget {
  const _CenterExtracts({required this.repository, required this.centerId});
  final ExtractRepository repository;
  final String centerId;

  @override
  State<_CenterExtracts> createState() => _CenterExtractsState();
}

class _CenterExtractsState extends State<_CenterExtracts> {
  final _search = TextEditingController();
  String _status = '';
  int _page = 0;
  int _pageSize = 10;
  ApiPage<ContractorExtract>? _extracts;
  Object? _error;
  bool _loading = true;
  Timer? _searchPause;

  /// Counts the requests so an older answer never replaces a newer one.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchPause?.cancel();
    _search.dispose();
    super.dispose();
  }

  /// Loads the current page of the centre's extracts with the filters shown.
  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final found = await widget.repository.page(
        centerId: widget.centerId,
        status: _status,
        search: _search.text,
        page: _page,
        size: _pageSize,
      );
      if (mounted && request == _request) setState(() => _extracts = found);
    } catch (error) {
      if (mounted && request == _request) setState(() => _error = error);
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  /// Waits for the typing to pause, then asks the server from the first page.
  void _searchChanged(String _) {
    _searchPause?.cancel();
    _searchPause = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      _page = 0;
      _load();
    });
  }

  Future<void> _openFilters() async {
    final result = await showAppFilterSheet<(String, int)>(
      context: context,
      subtitle: 'مستخلصات المركز',
      initial: (_status, _pageSize),
      empty: ('', _pageSize),
      isActive: (draft) => draft.$1.isNotEmpty,
      fields: (context, draft, update) => AppFilterGrid(
        children: [
          AppSelect<String>(
            compact: true,
            label: 'الحالة',
            value: draft.$1,
            options: const [
              AppSelectOption(value: '', label: 'كل الحالات'),
              AppSelectOption(value: 'PENDING', label: 'بانتظار الاعتماد'),
              AppSelectOption(value: 'APPROVED', label: 'معتمد'),
              AppSelectOption(value: 'REJECTED', label: 'مرفوض'),
            ],
            onChanged: (value) => update((value ?? '', draft.$2)),
          ),
          appPageSizeField(
            value: draft.$2,
            onChanged: (size) => update((draft.$1, size)),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _status = result.$1;
      _pageSize = result.$2;
      _page = 0;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final visible = _extracts?.items ?? const <ContractorExtract>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          label: '',
          hint: 'ابحث بالمقاول أو رقم المستخلص…',
          controller: _search,
          prefixIcon: LucideIcons.search,
          textInputAction: TextInputAction.search,
          onChanged: _searchChanged,
        ),
        const SizedBox(height: 10),
        AppFilterBar(
          activeCount: _status.isEmpty ? 0 : 1,
          summary: switch (_status) {
            'PENDING' => 'بانتظار الاعتماد',
            'APPROVED' => 'معتمد',
            'REJECTED' => 'مرفوض',
            _ => '',
          },
          onOpen: _openFilters,
          onClear: () {
            setState(() {
              _status = '';
              _page = 0;
            });
            _load();
          },
        ),
        const SizedBox(height: 12),
        if (_error != null) ...[
          MessagePanel(message: _error.toString(), onRetry: _load),
          const SizedBox(height: 12),
        ],
        if (_loading && _extracts == null)
          const AppSkeletonList(rows: 2)
        else if (visible.isEmpty)
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: tokens.line),
            ),
            child: const AppEmptyState(
              icon: LucideIcons.fileSpreadsheet,
              title: 'لا توجد مستخلصات مطابقة',
            ),
          )
        else
          AppRecordList(
            children: [
              for (final extract in visible)
                ExtractListRow(
                  extract: extract,
                  // Read only here; the extracts screen has the actions.
                  onTap: () => openExtractPage(
                    context,
                    repository: widget.repository,
                    extractId: extract.id,
                  ),
                ),
            ],
          ),
        const SizedBox(height: 10),
        AppPagination(
          page: _page,
          size: _pageSize,
          total: _extracts?.total ?? 0,
          disabled: _loading,
          onChanged: (page) {
            setState(() => _page = page);
            _load();
          },
        ),
      ],
    );
  }
}
