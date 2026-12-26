import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/app_value.dart';
import '../../../core/network/app_error_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_filter.dart';
import '../../../core/widgets/app_pagination.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_stat_card.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_toast.dart';
import '../data/hr_repository.dart';
import '../domain/hr_models.dart';
import 'hr_request_form.dart';
import 'hr_widgets.dart';

enum _RequestsTab { mine, team, balances }

/// Every request flow in one place: the employee's own requests, the team's
/// approval queue and the employee's balances. Tabs appear only when they are useful to the signed-in user.
class HrRequestsScreen extends StatefulWidget {
  const HrRequestsScreen({
    super.key,
    required this.repository,
    this.canCreate = true,
    this.showTeam = false,
    this.companyWide = false,
  });
  final HrRepository repository;
  final bool canCreate;
  final bool showTeam;
  final bool companyWide;

  @override
  State<HrRequestsScreen> createState() => _HrRequestsScreenState();
}

class _HrRequestsScreenState extends State<HrRequestsScreen> {
  List<HrRequest> _requests = const [];
  List<HrRequest> _teamRequests = const [];
  HrRequestOptions? _options;
  _RequestsTab _tab = _RequestsTab.mine;
  String _type = '';
  String _status = '';
  int _page = 0;
  int _teamPage = 0;
  int _pageSize = 10;
  bool _loaded = false;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    if (!widget.canCreate && widget.showTeam) _tab = _RequestsTab.team;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<Object?>([
        widget.canCreate
            ? widget.repository.requests()
            : Future.value(const <HrRequest>[]),
        widget.canCreate
            ? widget.repository.requestOptions()
            : Future.value(null),
        widget.showTeam
            ? widget.repository.teamRequests(companyWide: widget.companyWide)
            : Future.value(const <HrRequest>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _loaded = true;
        // Copied before sorting: the empty default list cannot be modified.
        _requests = [...results.first as List<HrRequest>]
          ..sort(
            (a, b) => (b.createdAt ?? DateTime(0)).compareTo(
              a.createdAt ?? DateTime(0),
            ),
          );
        _options = results[1] as HrRequestOptions?;
        if (widget.showTeam) {
          _teamRequests = [...results[2] as List<HrRequest>]
            ..sort((a, b) {
              final pending =
                  (b.status == 'PENDING' ? 1 : 0) -
                  (a.status == 'PENDING' ? 1 : 0);
              return pending != 0
                  ? pending
                  : (b.createdAt ?? DateTime(0)).compareTo(
                      a.createdAt ?? DateTime(0),
                    );
            });
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<HrRequest> get _filtered =>
      _requests.where(_matches).toList(growable: false);

  Future<void> _create() async {
    final filed = await showHrRequestForm(
      context,
      repository: widget.repository,
    );
    if (!filed || !mounted) return;
    showAppToast(context, 'تم إرسال الطلب');
    setState(() => _page = 0);
    await _load();
  }

  Future<void> _open(HrRequest request) async {
    final cancelled = await showAppSheet<bool>(
      context,
      builder: (context) =>
          _RequestDetail(request: request, repository: widget.repository),
    );
    if (cancelled == true && mounted) {
      showAppToast(context, 'تم إلغاء الطلب');
      await _load();
    }
  }

  Future<void> _openTeam(HrRequest request) async {
    final changed = await showAppSheet<bool>(
      context,
      builder: (context) => _RequestDetail(
        request: request,
        repository: widget.repository,
        allowDecision: request.decidable,
      ),
    );
    if (changed == true && mounted) {
      showAppToast(context, 'تم حفظ القرار');
      await _load();
    }
  }

  Future<void> _openFilters() async {
    final result = await showAppFilterSheet<(String, String, int)>(
      context: context,
      subtitle: 'الطلبات',
      initial: (_type, _status, _pageSize),
      empty: ('', '', _pageSize),
      isActive: (draft) => draft.$1.isNotEmpty || draft.$2.isNotEmpty,
      fields: (context, draft, update) => AppFilterGrid(
        children: [
          AppSelect<String>(
            compact: true,
            label: 'نوع الطلب',
            value: draft.$1,
            options: [
              const AppSelectOption(value: '', label: 'كل الأنواع'),
              for (final type in const [
                'LEAVE',
                'PERMISSION',
                'MISSION',
                'ATTENDANCE_CORRECTION',
                'OVERTIME',
              ])
                AppSelectOption(value: type, label: requestTypeLabel(type)),
            ],
            onChanged: (value) => update((value ?? '', draft.$2, draft.$3)),
          ),
          AppSelect<String>(
            compact: true,
            label: 'الحالة',
            value: draft.$2,
            options: const [
              AppSelectOption(value: '', label: 'كل الحالات'),
              AppSelectOption(value: 'PENDING', label: 'قيد المراجعة'),
              AppSelectOption(value: 'APPROVED', label: 'مقبول'),
              AppSelectOption(value: 'REJECTED', label: 'مرفوض'),
              AppSelectOption(value: 'CANCELLED', label: 'ملغى'),
            ],
            onChanged: (value) => update((draft.$1, value ?? '', draft.$3)),
          ),
          appPageSizeField(
            value: draft.$3,
            onChanged: (size) => update((draft.$1, draft.$2, size)),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _type = result.$1;
      _status = result.$2;
      _pageSize = result.$3;
      _page = 0;
      _teamPage = 0;
    });
  }

  String get _summary => [
    if (_type.isNotEmpty) requestTypeLabel(_type),
    if (_status.isNotEmpty) requestStatusLabel(_status),
  ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    final pending = _teamRequests
        .where((item) => item.status == 'PENDING')
        .length;
    final tabs = [
      if (widget.canCreate) const AppTab(_RequestsTab.mine, 'الطلبات المقدمة'),
      if (widget.showTeam)
        AppTab(_RequestsTab.team, 'موافقات الفريق', count: pending),
      if (widget.canCreate) const AppTab(_RequestsTab.balances, 'الأرصدة'),
    ];
    return AppScreen(
      title: 'الطلبات',
      subtitle: 'الطلبات المقدمة وموافقات الفريق والأرصدة',
      onRefresh: _load,
      tabs: tabs.length < 2
          ? null
          : AppTabs<_RequestsTab>(
              value: _tab,
              tabs: tabs,
              onChanged: (tab) => setState(() => _tab = tab),
            ),
      body: [
        if (_tab != _RequestsTab.balances) ...[
          AppFilterBar(
            activeCount: summary.isEmpty ? 0 : 1,
            summary: summary,
            onOpen: _openFilters,
            onClear: () => setState(() {
              _type = '';
              _status = '';
              _page = 0;
              _teamPage = 0;
            }),
          ),
          const SizedBox(height: 10),
        ],
        if (_error != null)
          AppErrorPanel(error: _error, onRetry: _load)
        else if (!_loaded)
          const AppSkeletonList(rows: 3)
        else
          switch (_tab) {
            _RequestsTab.mine => _mine(summary),
            _RequestsTab.team => _team(summary),
            _RequestsTab.balances =>
              _options == null
                  ? const SizedBox.shrink()
                  : _Balances(options: _options!),
          },
        const SizedBox(height: AppSpace.xl),
      ],
    );
  }

  bool _matches(HrRequest r) =>
      (_type.isEmpty || r.requestType == _type) &&
      (_status.isEmpty || r.status == _status);

  Widget _mine(String summary) {
    final filtered = _filtered;
    final visible = filtered
        .skip(_page * _pageSize)
        .take(_pageSize)
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTableHeader(
          title: 'الطلبات المقدمة',
          count: filtered.length,
          addLabel: 'طلب جديد',
          onAdd: widget.canCreate ? _create : null,
        ),
        AppDataTable<HrRequest>(
          columns: const [
            AppTableColumn('الطلب', 140),
            AppTableColumn('الحالة', 116),
            AppTableColumn('المدة', 90),
            AppTableColumn('تاريخ التقديم', 110),
            AppTableColumn('السبب', 180),
          ],
          rows: visible,
          loading: _loading,
          onTap: _open,
          cells: (request) => [
            _requestTitle(request),
            requestStatusTag(request.status),
            Text(requestExtent(request) ?? '—'),
            Text(
              request.createdAt == null
                  ? '—'
                  : hrDate(request.createdAt!.toIso8601String()),
            ),
            Text(request.reason?.isNotEmpty == true ? request.reason! : '—'),
          ],
          empty: AppEmptyState(
            icon: summary.isEmpty ? LucideIcons.fileText : LucideIcons.searchX,
            title: summary.isEmpty
                ? 'لا توجد طلبات حتى الآن'
                : 'لا توجد طلبات مطابقة',
            message: summary.isEmpty
                ? 'قدّم طلب إجازة أو إذن أو مأمورية وتابع قراره من هنا.'
                : 'غيّر الفلاتر أو امسحها لعرض كل الطلبات.',
          ),
        ),
        if (filtered.length > _pageSize) ...[
          const SizedBox(height: AppSpace.sm),
          AppPagination(
            page: _page,
            size: _pageSize,
            total: filtered.length,
            onChanged: (page) => setState(() => _page = page),
          ),
        ],
      ],
    );
  }

  Widget _team(String summary) {
    final filtered = _teamRequests.where(_matches).toList(growable: false);
    final visible = filtered
        .skip(_teamPage * _pageSize)
        .take(_pageSize)
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTableHeader(title: 'موافقات الفريق', count: filtered.length),
        AppDataTable<HrRequest>(
          columns: const [
            AppTableColumn('الموظف', 140),
            AppTableColumn('الطلب', 120),
            AppTableColumn('الحالة', 116),
            AppTableColumn('المدة', 90),
            AppTableColumn('تاريخ التقديم', 110),
          ],
          rows: visible,
          loading: _loading,
          onTap: _openTeam,
          cells: (request) => [
            AppTableTitle(
              title: request.employee?.name ?? '—',
              subtitle: request.employee?.code,
            ),
            _requestTitle(request),
            requestStatusTag(request.status),
            Text(requestExtent(request) ?? '—'),
            Text(
              request.createdAt == null
                  ? '—'
                  : hrDate(request.createdAt!.toIso8601String()),
            ),
          ],
          empty: AppEmptyState(
            icon: LucideIcons.clipboardCheck,
            title: summary.isEmpty
                ? 'لا توجد طلبات للفريق'
                : 'لا توجد طلبات مطابقة',
            message: summary.isEmpty
                ? 'ستظهر هنا الطلبات التي تحتاج قرارك.'
                : 'غيّر الفلاتر أو امسحها لعرض كل الطلبات.',
          ),
        ),
        if (filtered.length > _pageSize) ...[
          const SizedBox(height: AppSpace.sm),
          AppPagination(
            page: _teamPage,
            size: _pageSize,
            total: filtered.length,
            onChanged: (page) => setState(() => _teamPage = page),
          ),
        ],
      ],
    );
  }

  Widget _requestTitle(HrRequest request) => AppTableTitle(
    title: request.typeName ?? requestTypeLabel(request.requestType),
    subtitle: requestPeriod(request),
  );
}

String requestPeriod(HrRequest r) {
  if (r.fromTime != null) {
    final time = r.toTime == null
        ? hrTime(r.fromTime)
        : hrTimeRange(hrTime(r.fromTime), hrTime(r.toTime));
    return '${hrDate(r.fromDate)} · $time';
  }
  if (r.toDate == null || r.toDate == r.fromDate) return hrDate(r.fromDate);
  return hrRange(hrDate(r.fromDate), hrDate(r.toDate!));
}

String? requestExtent(HrRequest r) {
  if (r.days != null && r.days != '0') return '${r.days} يوم';
  if (r.minutes != null && r.minutes! > 0) return '${r.minutes} دقيقة';
  return null;
}

/// The employee's balances: one card per leave type, then the period's
/// permissions.
class _Balances extends StatelessWidget {
  const _Balances({required this.options});
  final HrRequestOptions options;

  @override
  Widget build(BuildContext context) {
    final permissions = options.permissions;
    final cards = <Widget>[
      for (final balance in options.balances)
        AppStatCard(
          label: balance.leaveType?.name ?? 'إجازة',
          value: AppValue.text('${balance.availableDays} يوم متاح'),
          icon: LucideIcons.palmtree,
          caption:
              'مستحق ${balance.entitledDays} · مستخدم ${balance.usedDays} · معلّق ${balance.pendingDays}',
        ),
      if (permissions != null)
        AppStatCard(
          label: 'الأذونات',
          value: AppValue.text(
            permissions.maxMinutes == null
                ? '${permissions.usedMinutes} دقيقة مستخدمة'
                : '${permissions.usedMinutes} من ${permissions.maxMinutes} دقيقة',
          ),
          icon: LucideIcons.clock,
          tone: AppTone.info,
          caption:
              '${permissions.usedCount}${permissions.maxCount == null ? '' : ' من ${permissions.maxCount}'} مرة في الفترة',
        ),
    ];
    if (cards.isEmpty) {
      return const AppEmptyState(
        icon: LucideIcons.palmtree,
        title: 'لا توجد أرصدة',
      );
    }
    return AppStatGrid(columns: 1, children: cards);
  }
}

class _RequestDetail extends StatefulWidget {
  const _RequestDetail({
    required this.request,
    required this.repository,
    this.allowDecision = false,
  });
  final HrRequest request;
  final HrRepository repository;
  final bool allowDecision;

  @override
  State<_RequestDetail> createState() => _RequestDetailState();
}

class _RequestDetailState extends State<_RequestDetail> {
  bool _busy = false;
  Object? _error;

  Future<void> _send(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final rows = <(String, String)>[
      if (widget.allowDecision && r.employee != null)
        ('الموظف', '${r.employee!.name} · ${r.employee!.code}'),
      ('نوع الطلب', requestTypeLabel(r.requestType)),
      if (r.leaveType != null) ('نوع الإجازة', r.leaveType!.name),
      if (r.permissionType != null) ('نوع الإذن', r.permissionType!.name),
      if (r.missionType != null) ('نوع المأمورية', r.missionType!.name),
      if (r.destination != null) ('الجهة', r.destination!),
      ('الفترة', requestPeriod(r)),
      if (requestExtent(r) != null) ('المدة', requestExtent(r)!),
      if (r.punchType != null) ('البصمة', punchTypeLabel(r.punchType!)),
      if (r.waitingStep != null) ('في دورة الموافقة عند', r.waitingStep!),
      ('السبب', r.reason?.isNotEmpty == true ? r.reason! : '—'),
      if (r.attachmentName != null) ('المرفق', r.attachmentName!),
      if (r.createdAt != null)
        (
          'تاريخ التقديم',
          '${hrDate(r.createdAt!.toIso8601String())} · ${hrClock(r.createdAt)}',
        ),
      if (r.reviewedBy != null) ('صاحب القرار', r.reviewedBy!),
      if (r.reviewedAt != null)
        (
          'تاريخ القرار',
          '${hrDate(r.reviewedAt!.toIso8601String())} · ${hrClock(r.reviewedAt)}',
        ),
    ];
    return AppSheetScaffold(
      title: 'تفاصيل الطلب',
      subtitle: r.typeName ?? requestTypeLabel(r.requestType),
      closeEnabled: !_busy,
      footer: widget.allowDecision
          ? AppSheetActions(
              primaryLabel: 'اعتماد الطلب',
              primaryIcon: LucideIcons.check,
              busy: _busy,
              busyLabel: 'جارٍ الحفظ…',
              onPrimary: () => _send(
                () => widget.repository.decideRequest(r, approve: true),
              ),
              secondaryLabel: 'رفض',
              secondaryDestructive: true,
              onSecondary: () => _send(
                () => widget.repository.decideRequest(r, approve: false),
              ),
            )
          : r.cancellable
          ? AppSheetActions(
              primaryLabel: 'إلغاء الطلب',
              primaryIcon: LucideIcons.ban,
              destructive: true,
              busy: _busy,
              busyLabel: 'جارٍ الإلغاء…',
              onPrimary: () => _send(() => widget.repository.cancel(r)),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: requestStatusTag(r.status),
          ),
          const SizedBox(height: AppSpace.sm),
          HrFacts(rows: rows, sunken: true),
          if (r.reviewNote?.isNotEmpty == true) ...[
            const SizedBox(height: AppSpace.sm),
            AppNotice(
              title: 'ملاحظة القرار',
              message: r.reviewNote!,
              tone: r.status == 'REJECTED' ? AppTone.danger : AppTone.info,
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: AppSpace.sm),
            AppNotice(
              message: appErrorText(_error),
              icon: LucideIcons.circleAlert,
              tone: AppTone.danger,
            ),
          ],
        ],
      ),
    );
  }
}
