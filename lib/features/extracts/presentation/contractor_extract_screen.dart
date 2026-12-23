import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/interaction/app_feedback.dart';
import '../../../core/network/api_page.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/format/exact_decimal.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_date_picker.dart';
import '../../../core/widgets/app_filter.dart';
import '../../../core/widgets/app_freshness.dart';
import '../../../core/widgets/app_pagination.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/widgets/app_decision.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/app_toast.dart';
import '../../custody/domain/custody_models.dart' show shortDate;
import '../../settings/domain/settings_models.dart';
import '../../workflow/data/workflow_repository.dart';
import '../../workflow/presentation/workflow_panel.dart';
import '../data/extract_repository.dart';
import '../domain/extract_models.dart';

final _extractRequests = ValueNotifier<String?>(null);

/// Opens one extract in the extracts page and scrolls to it (from a
/// notification, after the workspace has switched to that page).
void focusExtract(String id) => _extractRequests.value = id;

class ContractorExtractScreen extends StatefulWidget {
  const ContractorExtractScreen({
    super.key,
    required this.repository,
    required this.permissions,
    this.workflow,
  });
  final ExtractRepository repository;
  final Set<String> permissions;

  /// The generic approval panel on an extract and its measurement batches.
  final WorkflowRepository? workflow;
  @override
  State<ContractorExtractScreen> createState() =>
      _ContractorExtractScreenState();
}

class _ContractorExtractScreenState extends State<ContractorExtractScreen> {
  final _search = TextEditingController();
  ExtractOptions? _options;

  /// The page on screen; the filters, the search and the page run on the
  /// server.
  ApiPage<ContractorExtract> _extracts = const ApiPage.empty(size: 10);

  /// An extract opened from a link that is not on the current page.
  ContractorExtract? _requested;
  Timer? _searchPause;

  /// Counts requests so that a slower answer to an older filter is dropped.
  int _request = 0;
  String _contractorId = '', _centerId = '', _approval = '';
  Object? _error;
  int _page = 0, _pageSize = 10;
  bool _loading = true;
  DateTime? _cachedAt;

  bool get _canApprove =>
      widget.permissions.contains('CONTRACTOR_EXTRACT_APPROVE');
  bool get _canCreate =>
      widget.permissions.contains('CONTRACTOR_EXTRACT_CREATE');
  bool get _canClient =>
      widget.permissions.contains('CONTRACTOR_EXTRACT_CLIENT_PRICE');

  /// The extract whose page is open, inside this screen.
  String? _opened;

  @override
  void initState() {
    super.initState();
    _initialize().then((_) => _takeRequest());
    _extractRequests.addListener(_takeRequest);
  }

  /// Clears the filters, puts the page on the extract, opens it and scrolls
  /// to it; an extract not in the list yet is fetched on its own.
  Future<void> _takeRequest() async {
    final id = _extractRequests.value;
    if (id == null || !mounted || (_loading && _extracts.items.isEmpty)) {
      return;
    }
    _extractRequests.value = null;
    if (!_extracts.items.any((row) => row.id == id)) {
      try {
        final extract = await widget.repository.get(id);
        if (!mounted) return;
        setState(() => _requested = extract);
      } catch (error) {
        if (mounted) showAppErrorToast(context, error);
        return;
      }
    }
    if (mounted) setState(() => _opened = id);
  }

  @override
  void dispose() {
    _extractRequests.removeListener(_takeRequest);
    _searchPause?.cancel();
    _search.dispose();
    super.dispose();
  }

  /// Loads the filter choices and the first page; the saved opening page
  /// paints first while they arrive.
  Future<void> _initialize() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final fresh = Future.wait([widget.repository.options(), _fetchPage()]);
      if (_extracts.items.isEmpty && _isOpeningPage) {
        final cached = await widget.repository.cachedOpeningPage(
          size: _pageSize,
        );
        if (cached != null && mounted) {
          setState(() {
            _extracts = cached.$1;
            _cachedAt = cached.$2;
          });
        }
      }
      final values = await fresh;
      if (!mounted) return;
      setState(() {
        _options = values[0] as ExtractOptions;
        _extracts = values[1] as ApiPage<ContractorExtract>;
        _cachedAt = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Whether the screen shows the plain first page, the one worth saving.
  bool get _isOpeningPage =>
      _page == 0 &&
      _contractorId.isEmpty &&
      _centerId.isEmpty &&
      _approval.isEmpty &&
      _search.text.trim().isEmpty;

  /// Asks the server for the page the filters, the search and [_page] name.
  Future<ApiPage<ContractorExtract>> _fetchPage() => widget.repository.page(
    contractorId: _contractorId,
    centerId: _centerId,
    waiting: _approval == 'waiting',
    search: _search.text,
    page: _page,
    size: _pageSize,
  );

  /// Reloads the current page, dropping an answer overtaken by a newer one.
  Future<void> _refresh() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final found = await _fetchPage();
      if (mounted && request == _request) {
        setState(() {
          _extracts = found;
          _cachedAt = null;
        });
      }
    } catch (error) {
      if (mounted && request == _request) setState(() => _error = error);
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  /// Goes back to the first page and asks the server once the typing pauses.
  void _searchChanged() {
    _searchPause?.cancel();
    _searchPause = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      setState(() => _page = 0);
      _refresh();
    });
  }

  /// Swaps a changed extract into the page in place, keeping the page.
  void _replace(ContractorExtract changed) => setState(() {
    _extracts = _extracts.replacing((row) => row.id == changed.id, changed);
    if (_requested?.id == changed.id) _requested = changed;
  });
  Future<void> _reloadOne(String id) async =>
      _replace(await widget.repository.get(id));

  Future<void> _create() async {
    if (_options == null) return;
    final saved = await showAppSheet<bool>(
      context,
      tall: true,
      dismissible: false,
      builder: (_) => _CreateExtractSheet(
        repository: widget.repository,
        options: _options!,
        initialContractorId: _contractorId,
        initialCenterId: _centerId,
        canClient: _canClient && _options!.operations.twoPricesEnabled,
      ),
    );
    if (saved == true && mounted) {
      _notify('تم حفظ المستخلص');
      await _refresh();
    }
  }

  Future<void> _edit(ContractorExtract extract) async {
    if (_options == null) return;
    final changed = await showAppSheet<ContractorExtract>(
      context,
      tall: true,
      dismissible: false,
      builder: (_) => _CreateExtractSheet(
        repository: widget.repository,
        options: _options!,
        initialContractorId: extract.contractorId,
        initialCenterId: extract.centerId,
        canClient: _canClient && _options!.operations.twoPricesEnabled,
        extract: extract,
      ),
    );
    if (changed != null && mounted) {
      _replace(changed);
      _notify('تم تعديل المستخلص');
    }
  }

  void _notify(String value) => showAppToast(context, value);

  String get _summary {
    String? name(List<ReferenceRecord>? list, String id) => id.isEmpty
        ? null
        : list?.where((item) => item.id == id).firstOrNull?.name;
    return [
      ?name(_options?.centers, _centerId),
      ?name(_options?.contractors, _contractorId),
      if (_approval == 'waiting') 'فيها ما ينتظر الاعتماد',
    ].join(' · ');
  }

  Future<void> _openFilters() async {
    final result = await showAppFilterSheet<(String, String, String, int)>(
      context: context,
      subtitle: 'المستخلصات',
      initial: (_centerId, _contractorId, _approval, _pageSize),
      empty: ('', '', '', _pageSize),
      isActive: (d) => d.$1.isNotEmpty || d.$2.isNotEmpty || d.$3.isNotEmpty,
      fields: (context, draft, update) {
        final (center, contractor, approval, size) = draft;
        return AppFilterGrid(
          children: [
            _referenceFilter(
              label: 'مركز التكلفة',
              all: 'كل مراكز التكلفة',
              value: center,
              items: _options?.centers ?? const [],
              onChanged: (v) => update((v, contractor, approval, size)),
            ),
            _referenceFilter(
              label: 'المقاول',
              all: 'كل المقاولين',
              value: contractor,
              items: _options?.contractors ?? const [],
              onChanged: (v) => update((center, v, approval, size)),
            ),
            AppSelect<String>(
              compact: true,
              searchable: false,
              label: 'الاعتماد',
              value: approval,
              options: const [
                AppSelectOption(value: '', label: 'كل المستخلصات'),
                AppSelectOption(
                  value: 'waiting',
                  label: 'فيها ما ينتظر الاعتماد',
                ),
              ],
              onChanged: (v) => update((center, contractor, v ?? '', size)),
            ),
            appPageSizeField(
              value: size,
              onChanged: (v) => update((center, contractor, approval, v)),
            ),
          ],
        );
      },
    );
    if (result == null || !mounted) return;
    final reload =
        result.$1 != _centerId ||
        result.$2 != _contractorId ||
        result.$3 != _approval ||
        result.$4 != _pageSize;
    setState(() {
      _centerId = result.$1;
      _contractorId = result.$2;
      _approval = result.$3;
      _pageSize = result.$4;
      _page = 0;
    });
    if (reload) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final opened =
        _extracts.items.where((row) => row.id == _opened).firstOrNull ??
        (_requested?.id == _opened ? _requested : null);
    if (opened != null) return _detail(opened);
    final visible = _extracts.items;
    return AppScreen(
      title: 'مستخلصات المقاولين',
      subtitle: '${_extracts.total} مستخلص',
      actions: [
        if (_canCreate)
          AppAddButton(
            label: 'مستخلص جديد',
            onPressed: _options == null ? null : _create,
          ),
      ],
      onRefresh: _refresh,
      buildAll: true,
      notice: _cachedAt == null
          ? null
          : AppFreshnessNotice(savedAt: _cachedAt!),
      body: [
        AppTextField(
          label: '',
          hint: 'ابحث بالمقاول، المركز أو رقم المستخلص…',
          controller: _search,
          prefixIcon: LucideIcons.search,
          textInputAction: TextInputAction.search,
          onChanged: (_) => _searchChanged(),
        ),
        const SizedBox(height: 10),
        AppFilterBar(
          activeCount: _summary.isEmpty ? 0 : 1,
          summary: _summary,
          onOpen: _openFilters,
          onClear: () {
            final reload =
                _centerId.isNotEmpty ||
                _contractorId.isNotEmpty ||
                _approval.isNotEmpty;
            setState(() {
              _centerId = '';
              _contractorId = '';
              _approval = '';
              _page = 0;
            });
            if (reload) _refresh();
          },
        ),
        if (_loading && _extracts.items.isNotEmpty)
          const LinearProgressIndicator(minHeight: 2),
        const SizedBox(height: 12),
        if (_error != null)
          AppErrorPanel(error: _error, onRetry: _initialize)
        else if (_loading && _extracts.items.isEmpty)
          const AppSkeletonList()
        else if (visible.isEmpty)
          const AppEmptyState(
            icon: LucideIcons.fileSpreadsheet,
            title: 'لا توجد مستخلصات مطابقة للفلاتر',
          )
        else ...[
          for (final extract in visible) ...[
            ContractorExtractCard(
              extract: extract,
              expanded: false,
              opensPage: true,
              showFinancials: extract.financialsVisible,
              canReview: _canApprove,
              repository: widget.repository,
              workflow: widget.workflow,
              permissions: widget.permissions,
              units: _options?.units ?? const [],
              twoPricesEnabled: _options?.operations.twoPricesEnabled ?? true,
              onToggle: () => setState(() => _opened = extract.id),
              onChanged: _replace,
              onReload: () => _reloadOne(extract.id),
              onEdit: _canCreate && extract.financialsVisible
                  ? () => _edit(extract)
                  : null,
            ),
            const SizedBox(height: 10),
          ],
          AppPagination(
            page: _page,
            size: _pageSize,
            total: _extracts.total,
            disabled: _loading,
            onChanged: (v) {
              setState(() => _page = v);
              _refresh();
            },
          ),
        ],
        const SizedBox(height: 24),
      ],
    );
  }

  /// The extract's own page: a plain summary (status, date, amounts), then
  /// what waits on this user, the tools and the items, all from the same card
  /// logic. A document, so no hero card.
  Widget _detail(ContractorExtract extract) {
    return AppScreen(
      title: extract.contractorName,
      subtitle: '${extract.centerName} · مستخلص ${extract.extractNo}',
      onBack: () {
        setState(() => _opened = null);
        _refresh();
      },
      backTooltip: 'العودة للمستخلصات',
      onRefresh: () => _reloadOne(extract.id),
      body: [
        ContractorExtractCard(
          asPage: true,
          extract: extract,
          expanded: true,
          showFinancials: extract.financialsVisible,
          canReview: _canApprove,
          repository: widget.repository,
          workflow: widget.workflow,
          permissions: widget.permissions,
          units: _options?.units ?? const [],
          twoPricesEnabled: _options?.operations.twoPricesEnabled ?? true,
          onToggle: () {},
          onChanged: _replace,
          onReload: () => _reloadOne(extract.id),
          onEdit: _canCreate && extract.financialsVisible
              ? () => _edit(extract)
              : null,
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

Widget _referenceFilter({
  required String label,
  required String all,
  required String value,
  required List<ReferenceRecord> items,
  required ValueChanged<String> onChanged,
}) => AppSelect<String>(
  compact: true,
  label: label,
  value: value,
  options: [
    AppSelectOption(value: '', label: all),
    for (final item in items)
      AppSelectOption(value: item.id, label: item.name, subtitle: item.code),
  ],
  onChanged: (v) => onChanged(v ?? ''),
);

class ContractorExtractCard extends StatefulWidget {
  const ContractorExtractCard({
    super.key,
    required this.extract,
    required this.expanded,
    required this.showFinancials,
    required this.onToggle,
    this.canReview = false,
    this.repository,
    this.workflow,
    this.permissions = const {},
    this.units = const [],
    this.twoPricesEnabled = true,
    this.onChanged,
    this.onReload,
    this.onPrice,
    this.onReject,
    this.onEdit,
    this.asPage = false,
    this.opensPage = false,
  });
  final ContractorExtract extract;
  final bool expanded, showFinancials, canReview;
  final VoidCallback onToggle;
  final ExtractRepository? repository;

  /// With it, the extract and its measurement batches are decided in the
  /// generic [WorkflowPanel]; without it, by the extract's own buttons.
  final WorkflowRepository? workflow;
  final Set<String> permissions;
  final List<ReferenceRecord> units;

  /// The company's two-prices switch; off hides the client rate when an added
  /// line is approved. Screens without the extract options leave it on and
  /// let the server refuse a second price.
  final bool twoPricesEnabled;
  final ValueChanged<ContractorExtract>? onChanged;
  final Future<void> Function()? onReload;
  final VoidCallback? onPrice, onReject;
  final VoidCallback? onEdit;

  /// The extract's own page: only the content (decisions, tools, items),
  /// without the summary header that the page shows above it.
  final bool asPage;

  /// In the list: the header only, a tap opens the extract's page.
  final bool opensPage;
  @override
  State<ContractorExtractCard> createState() => _ContractorExtractCardState();
}

class _ContractorExtractCardState extends State<ContractorExtractCard> {
  bool _measuring = false, _busy = false;
  final Map<String, TextEditingController> _drafts = {};
  final _all = TextEditingController();
  bool get _canApprove =>
      widget.permissions.contains('CONTRACTOR_EXTRACT_APPROVE') ||
      widget.canReview;
  bool get _canMeasure =>
      _canApprove || widget.permissions.contains('CONTRACTOR_EXTRACT_MEASURE');
  bool get _canClient =>
      widget.permissions.contains('CONTRACTOR_EXTRACT_CLIENT_PRICE');
  List<ExtractItem> get _measurable => widget.extract.items
      .where(
        (i) =>
            i.behaviour == 'WORK' &&
            i.status == 'APPROVED' &&
            i.pendingMeasurementId == null,
      )
      .toList();
  List<String> get _measurementIds => widget.extract.items
      .where((i) => widget.workflow == null || i.pendingBatchId == null)
      .map((i) => i.pendingMeasurementId)
      .whereType<String>()
      .toList();

  /// Measurement batches waiting in their chain, each decided whole.
  List<String> get _pendingBatches => widget.workflow == null
      ? const []
      : widget.extract.items
            .map((i) => i.pendingBatchId)
            .whereType<String>()
            .toSet()
            .toList();

  @override
  void dispose() {
    _clearDrafts();
    _all.dispose();
    super.dispose();
  }

  void _clearDrafts() {
    for (final c in _drafts.values) {
      c.dispose();
    }
    _drafts.clear();
  }

  void _startMeasurement() {
    _clearDrafts();
    for (final item in _measurable) {
      _drafts[item.id] = TextEditingController(
        text: _displayPercent(item.percentage),
      );
    }
    setState(() => _measuring = true);
  }

  Map<String, String> get _changed {
    final result = <String, String>{};
    for (final item in _measurable) {
      final entered = ExactDecimal.tryParse(_drafts[item.id]?.text ?? '');
      final current = ExactDecimal.tryParse(_displayPercent(item.percentage));
      if (entered != null &&
          entered.compareTo(ExactDecimal.zero) >= 0 &&
          entered.compareTo(ExactDecimal.parse('100')) <= 0 &&
          entered.compareTo(current ?? ExactDecimal.zero) != 0) {
        result[item.id] = entered.percent.toString();
      }
    }
    return result;
  }

  Future<void> _run(Future<void> Function() action, String success) async {
    setState(() => _busy = true);
    try {
      await action();
      if (widget.onReload != null) await widget.onReload!();
      if (mounted) showAppToast(context, success);
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveMeasurement() async {
    if (_changed.isEmpty || widget.repository == null) return;
    await _run(
      () => widget.repository!.recordMeasurement(
        extractId: widget.extract.id,
        percentages: _changed,
      ),
      _canApprove ? 'تم حفظ الحصر واعتماده' : 'تم إرسال الحصر للاعتماد',
    );
    if (mounted) setState(() => _measuring = false);
  }

  Future<void> _reviewMeasurements(
    List<String> ids,
    String decision, {
    bool confirm = false,
  }) async {
    if (confirm &&
        decision == 'REJECTED' &&
        (!await _confirm(
              context,
              title: 'رفض الحصر كله',
              message:
                  'سيُرفض الحصر المعلّق على ${ids.length} بنود وتبقى نسب الإنجاز كما هي. هل تريد المتابعة؟',
            ) ||
            !mounted)) {
      return;
    }
    if (widget.repository != null && ids.isNotEmpty) {
      await _run(
        () => widget.repository!.reviewMeasurements(
          extractId: widget.extract.id,
          ids: ids,
          decision: decision,
        ),
        decision == 'APPROVED' ? 'تم اعتماد الحصر' : 'تم رفض الحصر',
      );
    }
  }

  Future<void> _addItem() async {
    if (widget.repository == null) return;
    final input = await showAppSheet<AddedExtractItemInput>(
      context,
      tall: true,
      builder: (_) =>
          _AddItemSheet(units: widget.units, immediate: _canApprove),
    );
    if (input != null && mounted) {
      await _run(() async {
        widget.onChanged?.call(
          await widget.repository!.addItem(
            extractId: widget.extract.id,
            item: input,
          ),
        );
      }, _canApprove ? 'تمت إضافة البند' : 'تم إرسال البند للاعتماد');
    }
  }

  Future<void> _reviewItem(ExtractItem item, String decision) async {
    if (widget.repository == null) return;
    String? rate, clientRate;
    if (decision == 'APPROVED') {
      final values = await showAppSheet<(String, String?)>(
        context,
        builder: (_) => _ReviewItemSheet(
          item: item,
          canClient: _canClient && widget.twoPricesEnabled,
        ),
      );
      if (values == null || !mounted) return;
      rate = values.$1;
      clientRate = values.$2;
    } else if (!await _confirm(
          context,
          title: 'رفض البند المضاف',
          message: 'سيُحذف البند من المستخلص. هل تريد المتابعة؟',
        ) ||
        !mounted) {
      return;
    }
    await _run(() async {
      widget.onChanged?.call(
        await widget.repository!.reviewItem(
          extractId: widget.extract.id,
          itemId: item.id,
          decision: decision,
          rate: rate,
          clientRate: clientRate,
        ),
      );
    }, decision == 'APPROVED' ? 'تم اعتماد البند' : 'تم رفض البند');
  }

  Future<void> _reviewExtract(String decision) async {
    if (widget.repository == null) return;
    String? reason;
    if (decision == 'REJECTED') {
      reason = await showAppSheet<String>(
        context,
        builder: (_) => _RejectSheet(extract: widget.extract),
      );
      if (reason == null || !mounted) return;
    }
    await _run(() async {
      widget.onChanged?.call(
        await widget.repository!.review(
          extract: widget.extract,
          decision: decision,
          reason: reason,
        ),
      );
    }, decision == 'APPROVED' ? 'تم اعتماد المستخلص' : 'تم رفض المستخلص');
  }

  /// Status, date and, for whoever sees money, the amount due and what is
  /// left: the same in the list card and on the page.
  List<Widget> _summary(
    BuildContext context, {
    required bool approved,
    required int waiting,
  }) {
    final extract = widget.extract, tokens = context.tokens;
    return [
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          _statusTag(extract.status),
          if (waiting > 0)
            AppTag(
              'بانتظار الاعتماد ($waiting)',
              tone: AppTone.warning,
              icon: LucideIcons.clock,
            ),
          AppTag(
            shortDate(extract.extractDate),
            icon: LucideIcons.calendarDays,
          ),
        ],
      ),
      if (widget.showFinancials && extract.financialsVisible) ...[
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: tokens.sunken,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: tokens.line),
          ),
          child: Row(
            children: [
              Expanded(
                child: _Amount(
                  label: 'المستحق',
                  value: approved ? _money(extract.net) : '—',
                ),
              ),
              Expanded(
                child: _Amount(
                  label: 'المتبقي',
                  value: approved ? _money(extract.outstanding) : '—',
                ),
              ),
            ],
          ),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final extract = widget.extract, tokens = context.tokens;
    final approved = extract.status == 'APPROVED',
        waiting = _waitingCount(extract);
    if (widget.asPage) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ..._summary(context, approved: approved, waiting: waiting),
          const SizedBox(height: AppSpace.md),
          ..._body(context),
        ],
      );
    }
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: widget.expanded
              ? tokens.brand.withValues(alpha: .45)
              : tokens.line,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: widget.onToggle,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: tokens.wash,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Icon(
                          LucideIcons.fileSpreadsheet,
                          color: tokens.brandStrong,
                          size: 19,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              extract.contractorName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '${extract.centerName} · مستخلص ${extract.extractNo}',
                              style: TextStyle(
                                color: tokens.muted,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (widget.opensPage)
                        Icon(
                          LucideIcons.chevronLeft,
                          color: tokens.muted,
                          size: 19,
                        )
                      else
                        AnimatedRotation(
                          turns: widget.expanded ? .5 : 0,
                          duration: AppMotion.duration(
                            context,
                            AppMotion.feedback,
                          ),
                          child: Icon(
                            LucideIcons.chevronDown,
                            color: tokens.muted,
                            size: 19,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ..._summary(context, approved: approved, waiting: waiting),
                ],
              ),
            ),
          ),
          if (widget.expanded && !widget.opensPage)
            Container(
              color: tokens.sunken,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _body(context),
              ),
            ),
        ],
      ),
    );
  }

  /// Everything under the summary: what waits on this user, the tools, the
  /// measurement, the items and the note. The list card shows it opened;
  /// the extract's page shows it as its content.
  List<Widget> _body(BuildContext context) {
    final extract = widget.extract;
    final approved = extract.status == 'APPROVED',
        changed = _measuring ? _changed.length : 0;
    return [
      // What waits on this user comes first.
      if (widget.workflow != null && extract.status == 'PENDING') ...[
        WorkflowPanel(
          key: ValueKey('extract-workflow-${extract.id}'),
          repository: widget.workflow!,
          docType: 'CONTRACTOR_EXTRACT',
          docId: extract.id,
          onChanged: () => widget.onReload?.call(),
        ),
        const SizedBox(height: 12),
      ] else if (_canApprove &&
          extract.status == 'PENDING' &&
          widget.repository != null) ...[
        AppDecisionPanel(
          key: const ValueKey('extract-decision'),
          title: 'المستخلص بانتظار اعتمادك',
          message: 'راجع البنود والكميات والأسعار قبل القرار.',
          approveLabel: 'اعتماد المستخلص',
          enabled: !_busy,
          onApprove: () => _reviewExtract('APPROVED'),
          onReject: () => _reviewExtract('REJECTED'),
        ),
        const SizedBox(height: 12),
      ],
      if (approved && !_measuring)
        for (final batchId in _pendingBatches) ...[
          WorkflowPanel(
            key: ValueKey('measurement-workflow-$batchId'),
            repository: widget.workflow!,
            docType: 'MEASUREMENT_BATCH',
            docId: batchId,
            onChanged: () => widget.onReload?.call(),
          ),
          const SizedBox(height: 12),
        ],
      if (_canApprove &&
          approved &&
          !_measuring &&
          widget.repository != null &&
          _measurementIds.length > 1) ...[
        AppDecisionPanel(
          key: const ValueKey('measurement-decision'),
          title: 'حصر بانتظار اعتمادك',
          count: _measurementIds.length,
          message:
              'بنود فيها نسب إنجاز جديدة. قرّر للكل من هنا، أو لكل بند من الجدول.',
          approveLabel: 'اعتماد الحصر كله',
          rejectLabel: 'رفض الحصر كله',
          enabled: !_busy,
          onApprove: () => _reviewMeasurements(_measurementIds, 'APPROVED'),
          onReject: () =>
              _reviewMeasurements(_measurementIds, 'REJECTED', confirm: true),
        ),
        const SizedBox(height: 12),
      ],
      if (_canMeasure && !_canApprove && approved && !_measuring) ...[
        _EngineerMeasurementPanel(
          pendingCount: _measurementIds.length,
          canStart: _measurable.isNotEmpty && !_busy,
          onStart: _startMeasurement,
        ),
        const SizedBox(height: 10),
      ],
      if (!_measuring) ...[
        Builder(
          builder: (context) {
            final tools = [
              if (widget.onEdit != null)
                AppTool(
                  key: const ValueKey('edit-extract-button'),
                  label: 'تعديل المستخلص',
                  icon: LucideIcons.pencil,
                  onTap: _busy ? null : widget.onEdit,
                ),
              if (approved && widget.repository != null) ...[
                if (_canApprove && _measurable.isNotEmpty)
                  AppTool(
                    label: 'تسجيل حصر',
                    icon: LucideIcons.ruler,
                    onTap: _busy ? null : _startMeasurement,
                  ),
                if (_canMeasure)
                  AppTool(
                    label: 'إضافة بند',
                    icon: LucideIcons.plus,
                    onTap: _busy ? null : _addItem,
                  ),
              ],
            ];
            if (tools.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AppToolbar(tools: tools),
            );
          },
        ),
      ],
      if (_measuring) ...[
        Text(
          'أدخل نسبة الإنجاز التراكمية لكل بند ثم ارفع الحصر للاعتماد.',
          style: context.text.caption,
        ),
        const SizedBox(height: 8),
        AppTextField(
          label: 'نفس النسبة لكل البنود',
          controller: _all,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.done,
          inputFormatters: [_decimalFormatter],
          suffixText: '%',
          onChanged: (value) {
            for (final c in _drafts.values) {
              c.text = value;
            }
            setState(() {});
          },
        ),
        const SizedBox(height: 10),
      ],
      _ExtractItemsTable(
        items: extract.items,
        showFinancials: widget.showFinancials && extract.financialsVisible,
        measuring: _measuring,
        drafts: _drafts,
        canReview: _canApprove && widget.repository != null,
        batchesInPanel: widget.workflow != null,
        reviewEnabled: !_busy,
        onDraftChanged: () => setState(() {}),
        onReviewMeasurement: (item, decision) =>
            _reviewMeasurements([item.pendingMeasurementId!], decision),
        onReviewItem: _reviewItem,
      ),
      if (_measuring) ...[
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => setState(() => _measuring = false),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                child: const Text('إلغاء'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: AppPrimaryButton(
                label: 'حفظ الحصر ($changed بنود)',
                icon: LucideIcons.ruler,
                onPressed: _busy || changed == 0 ? null : _saveMeasurement,
              ),
            ),
          ],
        ),
      ],
      if (extract.note?.isNotEmpty == true) ...[
        const SizedBox(height: 10),
        Text('ملاحظات: ${extract.note}', style: context.text.body),
      ],
    ];
  }
}

class _ExtractItemsTable extends StatefulWidget {
  const _ExtractItemsTable({
    required this.items,
    required this.showFinancials,
    required this.measuring,
    required this.drafts,
    required this.canReview,
    this.reviewEnabled = true,
    this.batchesInPanel = false,
    required this.onDraftChanged,
    required this.onReviewMeasurement,
    required this.onReviewItem,
  });
  final List<ExtractItem> items;
  final bool showFinancials, measuring, canReview, reviewEnabled;

  /// A batched measurement is decided whole in its workflow panel, not per row.
  final bool batchesInPanel;
  final Map<String, TextEditingController> drafts;
  final VoidCallback onDraftChanged;
  final void Function(ExtractItem, String) onReviewMeasurement, onReviewItem;

  @override
  State<_ExtractItemsTable> createState() => _ExtractItemsTableState();
}

class _ExtractItemsTableState extends State<_ExtractItemsTable> {
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final money = widget.showFinancials;
    final caption = TextStyle(
      fontSize: 10.5,
      fontWeight: FontWeight.w700,
      color: tokens.muted,
    );
    // Stacked rows rather than a wide grid: on a phone every figure of an
    // item stays in view, with no sideways scrolling.
    return Container(
      key: const ValueKey('extract-items-list'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tokens.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: tokens.sunken,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('البند', style: caption),
                      Text(
                        money ? 'الكمية × سعر الوحدة' : 'الكمية',
                        style: caption.copyWith(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(money ? 'الإجمالي' : 'الإنجاز', style: caption),
              ],
            ),
          ),
          for (final item in widget.items)
            _ItemRow(
              item: item,
              showFinancials: money,
              measuring: widget.measuring && widget.drafts.containsKey(item.id),
              draft: widget.drafts[item.id],
              onDraftChanged: widget.onDraftChanged,
              review: widget.canReview
                  ? _ReviewButtons(
                      item: item,
                      batchesInPanel: widget.batchesInPanel,
                      enabled: widget.reviewEnabled,
                      onMeasurement: widget.onReviewMeasurement,
                      onItem: widget.onReviewItem,
                    )
                  : null,
            ),
        ],
      ),
    );
  }
}

/// One item: what it is and its total on the first line, quantity × price
/// under it, then its progress (or the measuring field) across the row, and
/// the decision buttons when something of it waits for review.
class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.item,
    required this.showFinancials,
    required this.measuring,
    required this.draft,
    required this.onDraftChanged,
    required this.review,
  });

  final ExtractItem item;
  final bool showFinancials, measuring;
  final TextEditingController? draft;
  final VoidCallback onDraftChanged;
  final _ReviewButtons? review;

  bool get _waiting =>
      item.status == 'PENDING' || item.pendingMeasurementId != null;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final quantity = '${_number(item.quantity)} ${item.unitName}';
    final hasReview =
        review != null &&
        (item.pendingMeasurementId != null || item.status == 'PENDING');
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: _waiting ? const Color(0xFFFFF8EA) : Colors.white,
        border: Border(top: BorderSide(color: tokens.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.description,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        fontWeight: FontWeight.w800,
                        color: tokens.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      showFinancials
                          ? '$quantity × ${_money(item.rate)}'
                          : quantity,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: tokens.muted,
                        fontFeatures: AppTypography.tabular,
                      ),
                    ),
                    if (item.status == 'PENDING' ||
                        item.behaviour == 'DEDUCTION') ...[
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 4,
                        children: [
                          if (item.status == 'PENDING')
                            const AppTag('بند مضاف', tone: AppTone.warning),
                          if (item.behaviour == 'DEDUCTION')
                            AppTag(item.lineTypeName, tone: AppTone.danger),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (showFinancials)
                _TotalCell(item)
              else if (item.behaviour == 'WORK')
                Text(
                  '${_displayPercent(item.percentage)}%',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: tokens.ink,
                  ),
                ),
            ],
          ),
          if (item.behaviour == 'WORK') ...[
            const SizedBox(height: 10),
            if (measuring && draft != null)
              AppTextField(
                label: 'نسبة الإنجاز',
                controller: draft,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [_decimalFormatter],
                textDirection: TextDirection.ltr,
                suffixText: '%',
                onChanged: (_) => onDraftChanged(),
              )
            else
              _Progress(item, showPercent: showFinancials),
          ],
          if (hasReview) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.status == 'PENDING'
                        ? 'بند مضاف بانتظار مراجعتك'
                        : 'حصر بانتظار مراجعتك',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF9A5B00),
                    ),
                  ),
                ),
                review!,
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _EngineerMeasurementPanel extends StatelessWidget {
  const _EngineerMeasurementPanel({
    required this.pendingCount,
    required this.canStart,
    required this.onStart,
  });

  final int pendingCount;
  final bool canStart;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.wash,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tokens.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.ruler, color: tokens.brandStrong, size: 19),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'متابعة التنفيذ والحصر',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                ),
              ),
              if (pendingCount > 0)
                AppTag(
                  '$pendingCount بانتظار الاعتماد',
                  tone: AppTone.warning,
                  icon: LucideIcons.clock,
                ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            'حدّث نسب الإنجاز التراكمية وارفع حصرًا جديدًا لهذا المستخلص.',
            style: TextStyle(
              color: tokens.muted,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: canStart ? onStart : null,
            icon: const Icon(LucideIcons.upload, size: 17),
            label: const Text('رفع حصر جديد'),
          ),
        ],
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress(this.item, {this.showPercent = true});
  final ExtractItem item;

  /// Off where the row already shows the percentage at its end.
  final bool showPercent;
  @override
  Widget build(BuildContext context) {
    final current = _share(item.percentage),
        pending = item.pendingPercentage == null
            ? null
            : _share(item.pendingPercentage);
    final tokens = context.tokens;
    Widget bar(double factor, Color color) => FractionallySizedBox(
      widthFactor: factor,
      child: Container(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(5),
        ),
      ),
    );
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 7,
            child: Stack(
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: tokens.line,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                if (pending != null) bar(pending, const Color(0xFFF2B45D)),
                bar(current, tokens.brand),
              ],
            ),
          ),
        ),
        if (showPercent) ...[
          const SizedBox(width: 10),
          Text(
            '${_displayPercent(item.percentage)}%',
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
          ),
        ],
        if (pending != null) ...[
          const SizedBox(width: 8),
          const _PendingArrow(),
          Text(
            '${_displayPercent(item.pendingPercentage)}% معلّق',
            style: const TextStyle(
              fontSize: 10.5,
              color: _pendingInk,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ],
    );
  }
}

const _pendingInk = Color(0xFF9A5B00);

/// Points from the approved figure to the one waiting for approval (Cairo
/// has no ← glyph).
class _PendingArrow extends StatelessWidget {
  const _PendingArrow();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsetsDirectional.only(end: 3),
    child: Icon(LucideIcons.arrowLeft, size: 11, color: _pendingInk),
  );
}

class _TotalCell extends StatelessWidget {
  const _TotalCell(this.item);
  final ExtractItem item;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 1),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          _money(item.amount),
          textDirection: TextDirection.ltr,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            fontFeatures: AppTypography.tabular,
          ),
        ),
        if (item.pendingPercentage != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _PendingArrow(),
              Text(
                _pendingAmount(item),
                style: const TextStyle(
                  fontSize: 10.5,
                  color: _pendingInk,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
      ],
    ),
  );
}

class _ReviewButtons extends StatelessWidget {
  const _ReviewButtons({
    required this.item,
    required this.onMeasurement,
    required this.onItem,
    this.enabled = true,
    this.batchesInPanel = false,
  });
  final ExtractItem item;
  final bool batchesInPanel;
  final void Function(ExtractItem, String) onMeasurement, onItem;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    if (item.pendingMeasurementId == null && item.status != 'PENDING') {
      return const SizedBox.shrink();
    }
    if (batchesInPanel &&
        item.status != 'PENDING' &&
        item.pendingBatchId != null) {
      return const SizedBox.shrink();
    }
    void decide(String value) => item.status == 'PENDING'
        ? onItem(item, value)
        : onMeasurement(item, value);
    return AppRowDecision(
      enabled: enabled,
      onApprove: () => decide('APPROVED'),
      onReject: () => decide('REJECTED'),
    );
  }
}

class _Amount extends StatelessWidget {
  const _Amount({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: context.tokens.muted,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        AppMoney(value, size: 16),
      ],
    ),
  );
}

class _RejectSheet extends StatefulWidget {
  const _RejectSheet({required this.extract});
  final ContractorExtract extract;
  @override
  State<_RejectSheet> createState() => _RejectSheetState();
}

class _RejectSheetState extends State<_RejectSheet> {
  final _form = GlobalKey<FormState>(), _reason = TextEditingController();
  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppSheetScaffold(
    title: 'رفض المستخلص',
    subtitle:
        '${widget.extract.contractorName} · مستخلص ${widget.extract.extractNo}',
    footer: AppSheetActions(
      primaryLabel: 'تأكيد الرفض',
      destructive: true,
      onPrimary: () {
        if (_form.currentState!.validate()) {
          Navigator.pop(context, _reason.text.trim());
        }
      },
      secondaryLabel: 'إلغاء',
      onSecondary: () => Navigator.pop(context),
    ),
    child: Form(
      key: _form,
      child: AppTextField(
        label: 'سبب الرفض',
        required: true,
        controller: _reason,
        minLines: 2,
        maxLines: 4,
        validator: _required,
      ),
    ),
  );
}

class _AddItemSheet extends StatefulWidget {
  const _AddItemSheet({required this.units, required this.immediate});
  final List<ReferenceRecord> units;
  final bool immediate;
  @override
  State<_AddItemSheet> createState() => _AddItemSheetState();
}

class _AddItemSheetState extends State<_AddItemSheet> {
  final _form = GlobalKey<FormState>(),
      _description = TextEditingController(),
      _quantity = TextEditingController(),
      _rate = TextEditingController();
  String _unitId = '';
  @override
  void dispose() {
    _description.dispose();
    _quantity.dispose();
    _rate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppSheetScaffold(
    title: 'إضافة بند',
    subtitle: widget.immediate
        ? 'سيُضاف البند مباشرة'
        : 'سيبقى البند بانتظار اعتماد المدير',
    footer: AppSheetActions(
      primaryLabel: widget.immediate ? 'إضافة البند' : 'إرسال للاعتماد',
      onPrimary: () {
        if (_form.currentState!.validate()) {
          Navigator.pop(
            context,
            AddedExtractItemInput(
              description: _description.text,
              unitId: _unitId,
              quantity: _quantity.text,
              rate: _rate.text,
            ),
          );
        }
      },
      secondaryLabel: 'إلغاء',
      onSecondary: () => Navigator.pop(context),
    ),
    child: Form(
      key: _form,
      child: Column(
        children: [
          AppTextField(
            label: 'بيان الأعمال',
            required: true,
            controller: _description,
            validator: _required,
          ),
          const SizedBox(height: 12),
          AppSelect<String>(
            label: 'وحدة القياس *',
            value: _unitId.isEmpty ? null : _unitId,
            options: [
              for (final unit in widget.units)
                AppSelectOption(
                  value: unit.id,
                  label: unit.name,
                  subtitle: unit.code,
                ),
            ],
            validator: (v) =>
                v == null || v.isEmpty ? 'اختر وحدة القياس' : null,
            onChanged: (v) => setState(() => _unitId = v ?? ''),
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: 'الكمية',
            required: true,
            controller: _quantity,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_decimalFormatter],
            validator: _positive,
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: 'سعر الوحدة',
            required: true,
            controller: _rate,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_decimalFormatter],
            validator: _nonNegative,
          ),
        ],
      ),
    ),
  );
}

class _ReviewItemSheet extends StatefulWidget {
  const _ReviewItemSheet({required this.item, required this.canClient});
  final ExtractItem item;
  final bool canClient;
  @override
  State<_ReviewItemSheet> createState() => _ReviewItemSheetState();
}

class _ReviewItemSheetState extends State<_ReviewItemSheet> {
  late final _rate = TextEditingController(text: widget.item.rate ?? ''),
      _clientRate = TextEditingController();
  final _form = GlobalKey<FormState>();
  @override
  void dispose() {
    _rate.dispose();
    _clientRate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppSheetScaffold(
    title: 'اعتماد البند المضاف',
    subtitle: widget.item.description,
    footer: AppSheetActions(
      primaryLabel: 'اعتماد البند',
      onPrimary: () {
        if (_form.currentState!.validate()) {
          Navigator.pop(context, (
            _rate.text,
            widget.canClient && _clientRate.text.trim().isNotEmpty
                ? _clientRate.text
                : null,
          ));
        }
      },
      secondaryLabel: 'إلغاء',
      onSecondary: () => Navigator.pop(context),
    ),
    child: Form(
      key: _form,
      child: Column(
        children: [
          AppTextField(
            label: 'سعر المقاول',
            required: true,
            controller: _rate,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_decimalFormatter],
            validator: _nonNegative,
          ),
          if (widget.canClient) ...[
            const SizedBox(height: 12),
            AppTextField(
              label: 'سعر العميل',
              hint: widget.item.rate ?? 'مماثل لسعر المقاول',
              controller: _clientRate,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [_decimalFormatter],
              validator: (value) => value == null || value.trim().isEmpty
                  ? null
                  : _nonNegative(value),
            ),
          ],
        ],
      ),
    ),
  );
}

class _CreateExtractSheet extends StatefulWidget {
  const _CreateExtractSheet({
    required this.repository,
    required this.options,
    required this.initialContractorId,
    required this.initialCenterId,
    required this.canClient,
    this.extract,
  });
  final ExtractRepository repository;
  final ExtractOptions options;
  final String initialContractorId, initialCenterId;
  final bool canClient;
  final ContractorExtract? extract;
  @override
  State<_CreateExtractSheet> createState() => _CreateExtractSheetState();
}

class _CreateExtractSheetState extends State<_CreateExtractSheet> {
  final _form = GlobalKey<FormState>(), _note = TextEditingController();
  late String _contractorId, _centerId;
  late DateTime _date;
  late final List<_DraftLine> _lines;
  bool _saving = false;
  bool _saved = false;
  String? _error;

  bool get _editing => widget.extract != null;

  @override
  void initState() {
    super.initState();
    final extract = widget.extract;
    _contractorId = widget.initialContractorId;
    _centerId = widget.initialCenterId;
    _date = extract == null
        ? DateTime.now()
        : DateTime.parse(extract.extractDate);
    _note.text = extract?.note ?? '';
    _lines = extract == null
        ? [_DraftLine(_defaultLineTypeId)]
        : [for (final item in extract.items) _DraftLine.fromItem(item)];
  }

  // A new line starts as the company's seeded «أعمال», or its first work type.
  String get _defaultLineTypeId {
    final types = widget.options.lineTypes;
    final work =
        types.where((type) => type.systemKey == 'WORK').firstOrNull ??
        types.where((type) => type.behaviour == 'WORK').firstOrNull;
    return work?.id ?? '';
  }

  // The company type a draft line picked, null when the options no longer list it.
  ExtractLineType? _lineTypeOf(_DraftLine line) => widget.options.lineTypes
      .where((type) => type.id == line.lineTypeId)
      .firstOrNull;

  // The behaviour that decides the draft line's sign: the picked type's, else the saved copy.
  String _behaviourOf(_DraftLine line) =>
      _lineTypeOf(line)?.behaviour ?? line.behaviour;

  @override
  void dispose() {
    _note.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  String get _total {
    var total = ExactDecimal.zero;
    for (final line in _lines) {
      final amount =
          (ExactDecimal.tryParse(line.quantity.text) ?? ExactDecimal.zero) *
          (ExactDecimal.tryParse(line.rate.text) ?? ExactDecimal.zero);
      total = extractLineDeducts(_behaviourOf(line))
          ? total + -amount
          : total + amount;
    }
    return total.money();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final items = [
        for (final line in _lines)
          ExtractLineInput(
            lineTypeId: line.lineTypeId,
            description: line.description.text,
            unitId: line.unitId,
            quantity: line.quantity.text,
            rate: line.rate.text,
            percentage: line.percentage,
            clientRate:
                widget.canClient && line.clientRate.text.trim().isNotEmpty
                ? line.clientRate.text
                : null,
          ),
      ];
      final changed = _editing
          ? await widget.repository.update(
              extract: widget.extract!,
              extractDate: _date.toIso8601String().substring(0, 10),
              note: _note.text,
              items: items,
            )
          : await widget.repository.create(
              contractorId: _contractorId,
              centerId: _centerId,
              extractDate: _date.toIso8601String().substring(0, 10),
              note: _note.text,
              items: items,
            );
      if (!mounted) return;
      setState(() => _saved = true);
      AppFeedback.success();
      await Future<void>.delayed(const Duration(milliseconds: 650));
      if (mounted) Navigator.pop(context, _editing ? changed : true);
    } catch (error) {
      AppFeedback.error();
      if (mounted) {
        setState(() {
          _error = error.toString();
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AppSheetScaffold(
    title: _editing ? 'تعديل المستخلص' : 'مستخلص جديد',
    subtitle: _editing
        ? 'عدّل البنود والكميات والأسعار مع الحفاظ على نسب الإنجاز'
        : 'يبدأ إنجاز بنود الأعمال من صفر ويُرفع بالحصر',
    closeEnabled: !_saving && !_saved,
    footer: AppSheetActions(
      primaryLabel: _editing ? 'حفظ التعديلات' : 'حفظ المستخلص',
      busy: _saving,
      success: _saved,
      onPrimary: _save,
      secondaryLabel: 'إلغاء',
      onSecondary: () => Navigator.pop(context),
    ),
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            AppErrorPanel(error: _error),
            const SizedBox(height: 12),
          ],
          AppSelect<String>(
            label: 'المقاول *',
            value: _contractorId.isEmpty ? null : _contractorId,
            options: [
              for (final item in widget.options.contractors)
                AppSelectOption(
                  value: item.id,
                  label: item.name,
                  subtitle: item.code,
                ),
            ],
            validator: (v) => v == null || v.isEmpty ? 'اختر المقاول' : null,
            enabled: !_editing,
            onChanged: (v) => setState(() => _contractorId = v ?? ''),
          ),
          const SizedBox(height: 12),
          AppSelect<String>(
            label: 'مركز التكلفة *',
            value: _centerId.isEmpty ? null : _centerId,
            options: [
              for (final item in widget.options.centers)
                AppSelectOption(
                  value: item.id,
                  label: item.name,
                  subtitle: item.code,
                ),
            ],
            validator: (v) =>
                v == null || v.isEmpty ? 'اختر مركز التكلفة' : null,
            enabled: !_editing,
            onChanged: (v) => setState(() => _centerId = v ?? ''),
          ),
          const SizedBox(height: 12),
          AppDateField(
            label: 'تاريخ المستخلص',
            required: true,
            value: _date.toIso8601String().substring(0, 10),
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
            enabled: !_saving,
            onChanged: (value) => setState(() => _date = DateTime.parse(value)),
          ),
          const SizedBox(height: 16),
          for (final (index, line) in _lines.indexed) ...[
            _DraftLineCard(
              index: index,
              line: line,
              units: widget.options.units,
              lineTypes: widget.options.lineTypes,
              canClient:
                  widget.canClient && _lineTypeOf(line)?.billsClient != false,
              canRemove: _lines.length > 1,
              onChanged: () => setState(() {}),
              onRemove: () => setState(() {
                _lines.removeAt(index).dispose();
              }),
            ),
            const SizedBox(height: 10),
          ],
          AppAddButton(
            label: 'إضافة بند',
            onPressed: () =>
                setState(() => _lines.add(_DraftLine(_defaultLineTypeId))),
            secondary: true,
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'قيمة التعاقد عند تمام الإنجاز',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              AppMoney(_total),
            ],
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: 'ملاحظات',
            controller: _note,
            enabled: !_saving,
            minLines: 2,
            maxLines: 4,
          ),
        ],
      ),
    ),
  );
}

class _DraftLine {
  _DraftLine(this.lineTypeId);

  _DraftLine.fromItem(ExtractItem item) {
    lineTypeId = item.lineTypeId;
    lineTypeName = item.lineTypeName;
    behaviour = item.behaviour;
    unitId = item.unitId;
    percentage = item.percentage;
    description.text = item.description;
    quantity.text = item.quantity;
    rate.text = item.rate ?? '';
    clientRate.text = item.clientRate ?? '';
  }

  String lineTypeId = '', unitId = '';

  /// The saved line's own type name and behaviour, kept so a type the company
  /// has since switched off still shows and counts while the line is edited.
  String lineTypeName = '', behaviour = 'WORK';
  String? percentage;
  final description = TextEditingController(),
      quantity = TextEditingController(),
      rate = TextEditingController(),
      clientRate = TextEditingController();
  void dispose() {
    description.dispose();
    quantity.dispose();
    rate.dispose();
    clientRate.dispose();
  }
}

class _DraftLineCard extends StatelessWidget {
  const _DraftLineCard({
    required this.index,
    required this.line,
    required this.units,
    required this.lineTypes,
    required this.canClient,
    required this.canRemove,
    required this.onChanged,
    required this.onRemove,
  });
  final int index;
  final _DraftLine line;
  final List<ReferenceRecord> units;

  /// The company's active types; the settlement is left out, it has its own action.
  final List<ExtractLineType> lineTypes;
  final bool canClient, canRemove;
  final VoidCallback onChanged, onRemove;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: context.tokens.sunken,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: context.tokens.line),
    ),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'البند ${index + 1}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            if (canRemove)
              IconButton(
                onPressed: onRemove,
                icon: const Icon(
                  LucideIcons.trash2,
                  color: AppTokens.danger,
                  size: 18,
                ),
              ),
          ],
        ),
        AppSelect<String>(
          label: 'النوع *',
          searchable: false,
          value: line.lineTypeId.isEmpty ? null : line.lineTypeId,
          options: [
            for (final type in lineTypes)
              if (type.behaviour != 'SETTLEMENT')
                AppSelectOption(value: type.id, label: type.name),
            if (line.lineTypeName.isNotEmpty &&
                !lineTypes.any((type) => type.id == line.lineTypeId))
              AppSelectOption(value: line.lineTypeId, label: line.lineTypeName),
          ],
          onChanged: (v) {
            if (v == null) return;
            line.lineTypeId = v;
            onChanged();
          },
        ),
        const SizedBox(height: 10),
        AppTextField(
          label: 'بيان الأعمال',
          required: true,
          controller: line.description,
          validator: _required,
        ),
        const SizedBox(height: 10),
        AppSelect<String>(
          label: 'الوحدة *',
          value: line.unitId.isEmpty ? null : line.unitId,
          options: [
            for (final unit in units)
              AppSelectOption(
                value: unit.id,
                label: unit.name,
                subtitle: unit.code,
              ),
          ],
          validator: (v) => v == null || v.isEmpty ? 'اختر الوحدة' : null,
          onChanged: (v) {
            line.unitId = v ?? '';
            onChanged();
          },
        ),
        const SizedBox(height: 10),
        AppTextField(
          label: 'الكمية',
          required: true,
          controller: line.quantity,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [_decimalFormatter],
          validator: _positive,
          onChanged: (_) => onChanged(),
        ),
        const SizedBox(height: 10),
        AppTextField(
          label: canClient ? 'سعر المقاول' : 'سعر الوحدة',
          required: true,
          controller: line.rate,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [_decimalFormatter],
          validator: _nonNegative,
          onChanged: (_) => onChanged(),
        ),
        if (canClient) ...[
          const SizedBox(height: 10),
          AppTextField(
            label: 'سعر العميل',
            hint: line.rate.text,
            controller: line.clientRate,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [_decimalFormatter],
            validator: (v) =>
                v == null || v.trim().isEmpty ? null : _nonNegative(v),
          ),
        ],
      ],
    ),
  );
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String message,
}) async =>
    await showAppSheet<bool>(
      context,
      builder: (sheetContext) => AppSheetScaffold(
        title: title,
        footer: AppSheetActions(
          primaryLabel: 'تأكيد الرفض',
          destructive: true,
          onPrimary: () => Navigator.pop(sheetContext, true),
          secondaryLabel: 'إلغاء',
          onSecondary: () => Navigator.pop(sheetContext, false),
        ),
        child: Text(message),
      ),
    ) ??
    false;

int _waitingCount(ContractorExtract extract) => extract.items
    .where(
      (item) => item.status == 'PENDING' || item.pendingMeasurementId != null,
    )
    .length;
String _statusLabel(String status) => switch (status) {
  'APPROVED' => 'معتمد',
  'REJECTED' => 'مرفوض',
  _ => 'بانتظار الاعتماد',
};
AppTag _statusTag(String status) => AppTag(
  _statusLabel(status),
  tone: switch (status) {
    'APPROVED' => AppTone.success,
    'REJECTED' => AppTone.danger,
    _ => AppTone.warning,
  },
);
double _share(String? value) {
  final decimal = ExactDecimal.tryParse(value ?? '0') ?? ExactDecimal.zero;
  final clamped = decimal.compareTo(ExactDecimal.zero) < 0
      ? ExactDecimal.zero
      : decimal.compareTo(ExactDecimal.parse('1')) > 0
      ? ExactDecimal.parse('1')
      : decimal;
  return double.parse(clamped.toString());
}

String _displayPercent(String? share) =>
    ((ExactDecimal.tryParse(share ?? '') ?? ExactDecimal.zero) *
            ExactDecimal.parse('100'))
        .rounded(2)
        .toString()
        .replaceFirst(RegExp(r'\.0+$'), '');
String _pendingAmount(ExtractItem item) =>
    ((ExactDecimal.tryParse(item.quantity) ?? ExactDecimal.zero) *
            (ExactDecimal.tryParse(item.rate ?? '') ?? ExactDecimal.zero) *
            (ExactDecimal.tryParse(item.pendingPercentage ?? '') ??
                ExactDecimal.zero))
        .money();
String _money(String? value) =>
    (ExactDecimal.tryParse(value ?? '') ?? ExactDecimal.zero).money();
String _number(String? value) =>
    (ExactDecimal.tryParse(value ?? '') ?? ExactDecimal.zero).toString();
String? _required(String? value) =>
    value == null || value.trim().isEmpty ? 'هذا الحقل مطلوب' : null;
String? _positive(String? value) {
  final decimal = ExactDecimal.tryParse(value ?? '');
  return decimal == null || decimal.compareTo(ExactDecimal.zero) <= 0
      ? 'أدخل رقمًا أكبر من صفر'
      : null;
}

String? _nonNegative(String? value) {
  final decimal = ExactDecimal.tryParse(value ?? '');
  return decimal == null || decimal.compareTo(ExactDecimal.zero) < 0
      ? 'أدخل رقمًا صحيحًا'
      : null;
}

final _decimalFormatter = FilteringTextInputFormatter.allow(
  RegExp(r'[0-9٠-٩۰-۹.,٫-]'),
);
