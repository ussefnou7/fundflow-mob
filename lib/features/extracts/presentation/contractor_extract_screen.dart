import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/navigation/app_page_route.dart';
import '../../../core/network/api_page.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_document.dart';
import '../../../core/widgets/app_filter.dart';
import '../../../core/widgets/app_freshness.dart';
import '../../../core/widgets/app_pagination.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_table.dart';
import '../../settings/domain/settings_models.dart';
import '../../workflow/data/workflow_repository.dart';
import '../data/extract_repository.dart';
import '../domain/extract_models.dart';
import 'extract_access.dart';
import 'extract_form_page.dart';
import 'extract_page.dart';
import 'extract_rows.dart';

final _extractRequests = ValueNotifier<String?>(null);

/// Opens one extract over the extracts list (from a notification, after the
/// workspace has switched to that page).
void focusExtract(String id) => _extractRequests.value = id;

/// The views of the list one tap away; the rest is in the filters.
enum _ExtractView { all, waiting, outstanding }

/// The company's extracts, newest first, one compact row each. The filters,
/// the search and the paging run on the server.
class ContractorExtractScreen extends StatefulWidget {
  // [permissions] are the active company's.
  const ContractorExtractScreen({
    super.key,
    required this.repository,
    required this.permissions,
    this.workflow,
  });

  final ExtractRepository repository;
  final Set<String> permissions;

  /// Decides an extract and its measurements through the approval engine.
  final WorkflowRepository? workflow;

  /// Creates the screen's state.
  @override
  State<ContractorExtractScreen> createState() =>
      _ContractorExtractScreenState();
}

class _ContractorExtractScreenState extends State<ContractorExtractScreen> {
  final _search = TextEditingController();
  ExtractOptions? _options;
  ApiPage<ContractorExtract> _extracts = const ApiPage.empty(size: 10);
  Timer? _searchPause;

  /// Counts requests so that a slower answer to an older filter is dropped.
  int _request = 0;
  String _contractorId = '', _centerId = '';
  _ExtractView _view = _ExtractView.all;

  /// How many extracts have something to approve, whatever the filters.
  int _waitingCount = 0;
  Object? _error;
  int _page = 0, _pageSize = 10;
  bool _loading = true;
  DateTime? _cachedAt;

  ExtractAccess get _access => ExtractAccess(widget.permissions);

  /// Loads the list and listens for extracts asked for from outside.
  @override
  void initState() {
    super.initState();
    _initialize();
    _extractRequests.addListener(_takeRequest);
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeRequest());
  }

  /// Opens the extract a notification asked for.
  void _takeRequest() {
    final id = _extractRequests.value;
    if (id == null || !mounted) return;
    _extractRequests.value = null;
    _open(id);
  }

  /// Stops listening and releases the search box.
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
      unawaited(_countWaiting());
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
      _view == _ExtractView.all &&
      _search.text.trim().isEmpty;

  /// Asks the server for the page the filters, the search and [_page] name.
  Future<ApiPage<ContractorExtract>> _fetchPage() => widget.repository.page(
    contractorId: _contractorId,
    centerId: _centerId,
    waiting: _view == _ExtractView.waiting,
    paymentState: _view == _ExtractView.outstanding ? extractOutstanding : null,
    search: _search.text,
    page: _page,
    size: _pageSize,
  );

  /// Counts what waits for the chip. The list stands without it, so a failure
  /// only leaves the last count.
  Future<void> _countWaiting() async {
    try {
      final waiting = await widget.repository.page(waiting: true, size: 1);
      if (mounted) setState(() => _waitingCount = waiting.total);
    } catch (_) {}
  }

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

  /// Reloads the page and the waiting count after a change or a pull.
  Future<void> _refreshAll() async {
    unawaited(_countWaiting());
    await _refresh();
  }

  /// Goes back to the first page and asks the server once the typing pauses.
  void _searchChanged(String _) {
    _searchPause?.cancel();
    _searchPause = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      setState(() => _page = 0);
      _refresh();
    });
  }

  /// Switches between all, waiting and outstanding, from the first page.
  void _showView(_ExtractView view) {
    setState(() {
      _view = view;
      _page = 0;
    });
    _refresh();
  }

  /// Opens one extract and reloads the list when something changed on it.
  Future<void> _open(String id) async {
    final changed = await openExtractPage(
      context,
      repository: widget.repository,
      extractId: id,
      permissions: widget.permissions,
      workflow: widget.workflow,
      options: _options,
    );
    if (changed && mounted) await _refreshAll();
  }

  /// Opens the form on what the list is filtered to.
  Future<void> _create() async {
    final saved = await Navigator.of(context).push(
      AppPageRoute<bool>(
        builder: (_) => ExtractFormPage(
          repository: widget.repository,
          options: _options!,
          canSetClientRate: _access.clientPrice,
          contractorId: _contractorId,
          centerId: _centerId,
        ),
      ),
    );
    if (saved == true && mounted) await _refreshAll();
  }

  /// Names the active filters on the line under the search.
  String get _summary {
    // The chosen record's name, once the choices are loaded.
    String? name(List<ReferenceRecord>? records, String id) => id.isEmpty
        ? null
        : records?.where((record) => record.id == id).firstOrNull?.name;
    return [
      ?name(_options?.centers, _centerId),
      ?name(_options?.contractors, _contractorId),
    ].join(' · ');
  }

  /// Chooses the centre, the contractor and the page size together.
  Future<void> _openFilters() async {
    final result = await showAppFilterSheet<(String, String, int)>(
      context: context,
      subtitle: 'المستخلصات',
      initial: (_centerId, _contractorId, _pageSize),
      empty: ('', '', _pageSize),
      isActive: (draft) => draft.$1.isNotEmpty || draft.$2.isNotEmpty,
      fields: (context, draft, update) {
        final (center, contractor, size) = draft;
        return AppFilterGrid(
          children: [
            _referenceFilter(
              label: 'مركز التكلفة',
              all: 'كل مراكز التكلفة',
              value: center,
              records: _options?.centers ?? const [],
              onChanged: (id) => update((id, contractor, size)),
            ),
            _referenceFilter(
              label: 'المقاول',
              all: 'كل المقاولين',
              value: contractor,
              records: _options?.contractors ?? const [],
              onChanged: (id) => update((center, id, size)),
            ),
            appPageSizeField(
              value: size,
              onChanged: (rows) => update((center, contractor, rows)),
            ),
          ],
        );
      },
    );
    if (result == null || !mounted) return;
    if (result == (_centerId, _contractorId, _pageSize)) return;
    setState(() {
      _centerId = result.$1;
      _contractorId = result.$2;
      _pageSize = result.$3;
      _page = 0;
    });
    await _refresh();
  }

  /// Drops the centre and the contractor, keeping the chosen view.
  void _clearFilters() {
    setState(() {
      _centerId = '';
      _contractorId = '';
      _page = 0;
    });
    _refresh();
  }

  /// Search, the everyday views, then the rows.
  @override
  Widget build(BuildContext context) => AppScreen(
    title: 'المستخلصات',
    subtitle: '${_extracts.total} مستخلص',
    actions: [
      if (_access.create)
        AppAddButton(
          label: 'مستخلص جديد',
          onPressed: _options == null ? null : _create,
        ),
    ],
    onRefresh: _refreshAll,
    notice: _cachedAt == null ? null : AppFreshnessNotice(savedAt: _cachedAt!),
    body: [
      AppSearchFilterBar(
        controller: _search,
        hint: 'المقاول أو المركز أو الرقم',
        onChanged: _searchChanged,
        onOpenFilters: _openFilters,
        summary: _summary,
        onClear: _clearFilters,
      ),
      const SizedBox(height: 10),
      AppFilterChips<_ExtractView>(
        value: _view,
        tabs: [
          const AppTab(_ExtractView.all, 'الكل'),
          AppTab(_ExtractView.waiting, 'ينتظر الاعتماد', count: _waitingCount),
          if (_access.prices)
            const AppTab(_ExtractView.outstanding, 'عليه متبقٍّ'),
        ],
        onChanged: _showView,
      ),
      if (_loading && _extracts.items.isNotEmpty) ...[
        const SizedBox(height: 10),
        const LinearProgressIndicator(minHeight: 2),
      ],
      const SizedBox(height: 12),
      ..._rows(),
      const SizedBox(height: 24),
    ],
  );

  /// The page of extracts, or why there is none.
  List<Widget> _rows() {
    if (_error != null) {
      return [AppErrorPanel(error: _error, onRetry: _initialize)];
    }
    if (_extracts.items.isEmpty) {
      return [
        if (_loading)
          const AppSkeletonList()
        else
          const AppEmptyState(
            icon: LucideIcons.fileSpreadsheet,
            title: 'لا توجد مستخلصات مطابقة',
          ),
      ];
    }
    return [
      AppRecordList(
        children: [
          for (final extract in _extracts.items)
            ExtractListRow(extract: extract, onTap: () => _open(extract.id)),
        ],
      ),
      const SizedBox(height: 10),
      AppPagination(
        page: _page,
        size: _pageSize,
        total: _extracts.total,
        disabled: _loading,
        onChanged: (page) {
          setState(() => _page = page);
          _refresh();
        },
      ),
    ];
  }
}

// A filter over the company's records, with «all» first.
Widget _referenceFilter({
  required String label,
  required String all,
  required String value,
  required List<ReferenceRecord> records,
  required ValueChanged<String> onChanged,
}) => AppSelect<String>(
  compact: true,
  label: label,
  value: value,
  options: [
    AppSelectOption(value: '', label: all),
    for (final record in records)
      AppSelectOption(
        value: record.id,
        label: record.name,
        subtitle: record.code,
      ),
  ],
  onChanged: (id) => onChanged(id ?? ''),
);
