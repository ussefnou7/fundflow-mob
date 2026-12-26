import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/widgets/app_filter.dart';
import '../../../core/widgets/app_pagination.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/format/arabic_search.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_text.dart';
import '../data/custody_repository.dart';
import '../domain/custody_models.dart';
import 'custody_ledger.dart';
import 'custody_screen.dart';
import 'expense_form_sheet.dart';

enum _AggregateTab { items, balances }

/// Every employee's custody items in one table. This is where managers act on
/// items: Snag, edit, reject, administrative correction and spending on an
/// employee's behalf. A second tab, as on the web, lists every employee's
/// current balance; tapping one opens that employee's custody here.
class AggregateCustodyScreen extends StatefulWidget {
  const AggregateCustodyScreen({
    super.key,
    required this.repository,
    required this.currentUserId,
    required this.permissions,
  });

  final CustodyRepository repository;
  final String currentUserId;
  final Set<String> permissions;

  @override
  State<AggregateCustodyScreen> createState() => _AggregateCustodyScreenState();
}

class _AggregateCustodyScreenState extends State<AggregateCustodyScreen> {
  PageData<LedgerItem>? _page;
  ExpenseFilters? _options;
  ExpenseFilterState _filters = const ExpenseFilterState();
  int _pageIndex = 0;
  int _pageSize = 20;
  bool _loading = true;
  Object? _error;

  _AggregateTab _tab = _AggregateTab.items;
  List<CompanyCustodyBalance>? _balances;
  bool _balancesLoading = false;
  Object? _balancesError;
  final _search = TextEditingController();
  CompanyCustodyBalance? _opened;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadBalances() async {
    setState(() {
      _balancesLoading = true;
      _balancesError = null;
    });
    try {
      final rows = await widget.repository.balances();
      if (mounted) setState(() => _balances = rows);
    } catch (error) {
      if (mounted) setState(() => _balancesError = error);
    } finally {
      if (mounted) setState(() => _balancesLoading = false);
    }
  }

  void _selectTab(_AggregateTab tab) {
    if (tab == _tab) return;
    setState(() => _tab = tab);
    if (tab == _AggregateTab.balances && _balances == null) _loadBalances();
  }

  Future<void> _refresh() =>
      _tab == _AggregateTab.balances ? _loadBalances() : _load();

  /// Employees with a custody opened, filtered by name or code.
  List<CompanyCustodyBalance> get _visibleBalances {
    final term = normalizeArabic(_search.text.trim());
    return [
      for (final row in _balances ?? const <CompanyCustodyBalance>[])
        if (row.custodyId != null &&
            (term.isEmpty ||
                normalizeArabic('${row.name} ${row.code}').contains(term)))
          row,
    ];
  }

  List<Widget> _balancesBody(BuildContext context) {
    final rows = _visibleBalances;
    final searching = _search.text.trim().isNotEmpty;
    return [
      AppTextField(
        label: '',
        hint: 'ابحث باسم الموظف أو الكود',
        controller: _search,
        prefixIcon: LucideIcons.search,
        textInputAction: TextInputAction.search,
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 10),
      AppDataTable<CompanyCustodyBalance>(
        key: const ValueKey('custody-balances'),
        columns: const [
          AppTableColumn('اسم الموظف', 150),
          AppTableColumn('الكود', 78),
          AppTableColumn('الرصيد الحالي', 122, numeric: true),
        ],
        rows: rows,
        loading: _balancesLoading,
        cells: (row) {
          final negative = row.remaining.trim().startsWith('-');
          return [
            Text(
              row.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              row.code,
              textDirection: TextDirection.ltr,
              style: TextStyle(color: context.tokens.muted, fontSize: 12),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    money(row.remaining),
                    textDirection: TextDirection.ltr,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontFeatures: AppTypography.tabular,
                      color: negative ? AppTokens.danger : null,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  LucideIcons.chevronLeft,
                  size: 15,
                  color: context.tokens.muted,
                ),
              ],
            ),
          ];
        },
        onTap: (row) => setState(() => _opened = row),
        empty: AppEmptyState(
          icon: searching ? LucideIcons.searchX : LucideIcons.wallet,
          title: searching
              ? 'لا توجد عهد مطابقة للبحث'
              : 'لا توجد عهد في الشركة',
        ),
      ),
      const SizedBox(height: 24),
    ];
  }

  bool get _canReview => widget.permissions.contains('CUSTODY_EXPENSE_REVIEW');
  bool get _canReject => widget.permissions.contains('CUSTODY_EXPENSE_REJECT');
  bool get _canCorrect => widget.permissions.contains('CUSTODY_CORRECT');
  bool get _canOnBehalf =>
      widget.permissions.contains('CUSTODY_COMPANY_VIEW') &&
      widget.permissions.contains('CUSTODY_EXPENSE_ON_BEHALF');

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
      final results = await Future.wait([
        if (_options == null) widget.repository.expenseFilters(),
        widget.repository.ledger(
          aggregate: true,
          page: _pageIndex,
          size: _pageSize,
          filters: _filters,
        ),
      ]);
      if (!mounted) return;
      setState(() {
        if (results.length > 1) _options = results.first as ExpenseFilters;
        _page = results.last as PageData<LedgerItem>;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _spendOnBehalf() async {
    final saved = await showExpenseForm(
      context: context,
      repository: widget.repository,
      currentUserId: widget.currentUserId,
      permissions: widget.permissions,
      onBehalf: true,
    );
    if (!mounted || !saved) return;
    showAppToast(context, 'تم صرف البند على عهدة الموظف');
    setState(() => _pageIndex = 0);
    await _load();
  }

  String _summary() {
    final options = _options;
    String? name(List<ExpenseFilterOption>? list, String? id) =>
        list?.where((item) => item.id == id).firstOrNull?.name;
    final f = _filters;
    return [
      ?name(options?.people, f.ownerId),
      ?name(options?.centers, f.centerId),
      ?name(options?.categories, f.categoryId),
      ?name(options?.contractors, f.contractorId),
      if (f.status == 'APPROVED') 'معتمد',
      if (f.status == 'REJECTED') 'مرفوض',
      if (f.settled == true) 'مُصفّى',
      if (f.settled == false) 'غير مُصفّى',
      if (f.isSnag == true) 'Snag',
      if (f.isSnag == false) 'بدون Snag',
      if (f.dateFrom != null || f.dateTo != null)
        '${f.dateFrom == null ? '…' : shortDate(f.dateFrom!)} إلى ${f.dateTo == null ? '…' : shortDate(f.dateTo!)}',
    ].join(' · ');
  }

  Future<void> _openFilters() async {
    final options = _options;
    final result = await showAppFilterSheet<(ExpenseFilterState, int)>(
      context: context,
      subtitle: 'كل بنود عهد الموظفين',
      initial: (_filters, _pageSize),
      empty: (const ExpenseFilterState(), _pageSize),
      isActive: (value) => value.$1.isActive,
      fields: (context, draft, update) {
        final (f, size) = draft;
        void set(_Changes changes) => update((changes.apply(f), size));
        return AppFilterGrid(
          children: [
            _referenceSelect(
              label: 'الموظف',
              all: 'كل الموظفين',
              value: f.ownerId,
              options: options?.people ?? const [],
              onChanged: (value) => set(_Changes(ownerId: () => value)),
            ),
            _referenceSelect(
              label: 'المشروع / مركز التكلفة',
              all: 'كل المراكز',
              value: f.centerId,
              options: options?.centers ?? const [],
              onChanged: (value) => set(_Changes(centerId: () => value)),
            ),
            _referenceSelect(
              label: 'بند الصرف',
              all: 'كل البنود',
              value: f.categoryId,
              options: options?.categories ?? const [],
              onChanged: (value) => set(_Changes(categoryId: () => value)),
            ),
            _choiceSelect(
              label: 'حالة البند',
              all: 'كل الحالات',
              value: f.status,
              options: const [('APPROVED', 'معتمد'), ('REJECTED', 'مرفوض')],
              onChanged: (value) => set(_Changes(status: () => value)),
            ),
            _referenceSelect(
              label: 'المقاول',
              all: 'كل المقاولين',
              value: f.contractorId,
              options: options?.contractors ?? const [],
              onChanged: (value) => set(_Changes(contractorId: () => value)),
            ),
            _choiceSelect(
              label: 'التصفية',
              all: 'الكل',
              value: f.settled?.toString(),
              options: const [('true', 'مُصفّى'), ('false', 'غير مُصفّى')],
              onChanged: (value) => set(
                _Changes(settled: () => value == null ? null : value == 'true'),
              ),
            ),
            if (_canReview)
              _choiceSelect(
                label: 'علامة Snag',
                all: 'الكل',
                value: f.isSnag?.toString(),
                options: const [
                  ('true', 'معلّم بـ Snag'),
                  ('false', 'غير معلّم'),
                ],
                onChanged: (value) => set(
                  _Changes(
                    isSnag: () => value == null ? null : value == 'true',
                  ),
                ),
              ),
            appPageSizeField(
              value: size,
              onChanged: (value) => update((f, value)),
            ),
            AppDateFilterField(
              label: 'من تاريخ',
              value: f.dateFrom,
              onChanged: (value) => set(_Changes(dateFrom: () => value)),
            ),
            AppDateFilterField(
              label: 'إلى تاريخ',
              value: f.dateTo,
              onChanged: (value) => set(_Changes(dateTo: () => value)),
            ),
          ],
        );
      },
    );
    if (result == null || !mounted) return;
    setState(() {
      _filters = result.$1;
      _pageSize = result.$2;
      _pageIndex = 0;
    });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final opened = _opened;
    if (opened != null) {
      return CustodyScreen(
        key: ValueKey('aggregate-owner-${opened.ownerId}'),
        repository: widget.repository,
        ownerId: opened.ownerId,
        ownerName: opened.name,
        currentUserId: widget.currentUserId,
        permissions: widget.permissions,
        onBack: () {
          setState(() => _opened = null);
          _loadBalances();
        },
      );
    }
    final page = _page;
    final actions = LedgerReviewActions(
      canReview: _canReview,
      canReject: _canReject,
      canCorrect: _canCorrect,
    );
    return AppScreen(
      title: 'مُجمّع العُهد',
      actions: [
        if (_canOnBehalf)
          AppAddButton(
            label: 'صرف باسم موظف',
            icon: LucideIcons.userPlus,
            onPressed: _spendOnBehalf,
          ),
      ],
      onRefresh: _refresh,
      error: _tab == _AggregateTab.balances ? _balancesError : _error,
      onRetry: _refresh,
      tabs: AppTabs<_AggregateTab>(
        value: _tab,
        onChanged: _selectTab,
        tabs: const [
          AppTab(_AggregateTab.items, 'بنود العهد'),
          AppTab(_AggregateTab.balances, 'أرصدة العهد'),
        ],
      ),
      body: _tab == _AggregateTab.balances
          ? _balancesBody(context)
          : [
              AppFilterBar(
                activeCount: _filters.isActive ? 1 : 0,
                summary: _summary(),
                onOpen: _openFilters,
                onClear: () {
                  setState(() {
                    _filters = const ExpenseFilterState();
                    _pageIndex = 0;
                  });
                  _load();
                },
              ),
              const SizedBox(height: 10),
              AppDataTable<LedgerItem>(
                columns: ledgerColumns(aggregate: true),
                rows: page?.items ?? const [],
                loading: _loading,
                rowColor: (item) => ledgerRowColor(item, showSnag: _canReview),
                cells: (item) => ledgerCells(context, item, aggregate: true),
                onTap: (item) => showLedgerDetail(
                  context,
                  item: item,
                  repository: widget.repository,
                  actions: actions,
                  onChanged: _load,
                ),
                empty: AppEmptyState(
                  icon: _filters.isActive
                      ? LucideIcons.searchX
                      : LucideIcons.inbox,
                  title: _filters.isActive
                      ? 'لا توجد بنود مطابقة'
                      : 'لا توجد بنود بعد',
                  message: _filters.isActive
                      ? 'غيّر الفلاتر أو امسحها لعرض كل البنود.'
                      : null,
                ),
              ),
              if (page != null) ...[
                const SizedBox(height: 12),
                AppPagination(
                  page: _pageIndex,
                  size: _pageSize,
                  total: page.total,
                  disabled: _loading,
                  onChanged: (index) {
                    setState(() => _pageIndex = index);
                    _load();
                  },
                ),
              ],
              const SizedBox(height: 24),
            ],
    );
  }
}

/// A filter change; each field is a thunk so «clear this one» can be told
/// apart from «leave it as it is».
class _Changes {
  const _Changes({
    this.ownerId,
    this.centerId,
    this.categoryId,
    this.status,
    this.contractorId,
    this.settled,
    this.isSnag,
    this.dateFrom,
    this.dateTo,
  });

  final String? Function()? ownerId;
  final String? Function()? centerId;
  final String? Function()? categoryId;
  final String? Function()? status;
  final String? Function()? contractorId;
  final bool? Function()? settled;
  final bool? Function()? isSnag;
  final String? Function()? dateFrom;
  final String? Function()? dateTo;

  ExpenseFilterState apply(ExpenseFilterState f) => ExpenseFilterState(
    ownerId: ownerId == null ? f.ownerId : ownerId!(),
    centerId: centerId == null ? f.centerId : centerId!(),
    categoryId: categoryId == null ? f.categoryId : categoryId!(),
    status: status == null ? f.status : status!(),
    contractorId: contractorId == null ? f.contractorId : contractorId!(),
    settled: settled == null ? f.settled : settled!(),
    isSnag: isSnag == null ? f.isSnag : isSnag!(),
    dateFrom: dateFrom == null ? f.dateFrom : dateFrom!(),
    dateTo: dateTo == null ? f.dateTo : dateTo!(),
  );
}

Widget _referenceSelect({
  required String label,
  required String all,
  required String? value,
  required List<ExpenseFilterOption> options,
  required ValueChanged<String?> onChanged,
}) => AppSelect<String>(
  compact: true,
  label: label,
  value: value ?? '',
  options: [
    AppSelectOption(value: '', label: all),
    for (final option in options)
      AppSelectOption(value: option.id, label: option.label),
  ],
  onChanged: (value) =>
      onChanged(value == null || value.isEmpty ? null : value),
);

Widget _choiceSelect({
  required String label,
  required String all,
  required String? value,
  required List<(String, String)> options,
  required ValueChanged<String?> onChanged,
}) => AppSelect<String>(
  compact: true,
  label: label,
  value: value ?? '',
  options: [
    AppSelectOption(value: '', label: all),
    for (final (id, name) in options) AppSelectOption(value: id, label: name),
  ],
  onChanged: (value) =>
      onChanged(value == null || value.isEmpty ? null : value),
);
