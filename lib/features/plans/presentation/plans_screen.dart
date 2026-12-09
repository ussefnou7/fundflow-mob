import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/app_value.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_decision.dart';
import '../../../core/widgets/app_filter.dart';
import '../../../core/widgets/app_hero.dart';
import '../../../core/widgets/app_press_scale.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_stat_card.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../data/plan_repository.dart';
import '../domain/plan_models.dart';
import 'plan_form.dart';
import 'plan_timesheet.dart';

enum _PlansTab { plans, review }

/// خطط المشاريع: the plans and the QC review list, each plan opening inside.
/// Each tab and action shows only for the permission the server asks for
/// (see [PlanAccess]).
class PlansScreen extends StatefulWidget {
  const PlansScreen({
    super.key,
    required this.repository,
    required this.access,
  });

  final PlanRepository repository;
  final PlanAccess access;

  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> {
  _PlansTab _tab = _PlansTab.plans;
  String? _status;
  List<ProjectPlan>? _plans;
  List<PlanItem>? _queue;
  Object? _error;
  bool _loading = true;
  bool _openingForm = false;
  _PlanTarget? _opened;

  PlanAccess get _access => widget.access;

  @override
  void initState() {
    super.initState();
    _load();
    if (_access.canSeeReviewQueue) _countReviews();
    _planRequests.addListener(_takeRequest);
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeRequest());
  }

  /// The review tab's badge, loaded quietly so the reviewer sees what waits
  /// without opening the tab.
  Future<void> _countReviews() async {
    try {
      final rows = await widget.repository.reviewQueue();
      if (mounted && _queue == null) setState(() => _queue = rows);
    } catch (_) {
      // The tab shows its own error when opened.
    }
  }

  Future<void> _load() async {
    final tab = _tab;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      switch (tab) {
        case _PlansTab.plans:
          final rows = await widget.repository.plans(_status);
          if (mounted) setState(() => _plans = rows);
        case _PlansTab.review:
          final rows = await widget.repository.reviewQueue();
          if (mounted) setState(() => _queue = rows);
      }
    } catch (error) {
      if (mounted && tab == _tab) setState(() => _error = error);
    } finally {
      if (mounted && tab == _tab) setState(() => _loading = false);
    }
  }

  void _select(_PlansTab tab) {
    if (tab == _tab) return;
    setState(() => _tab = tab);
    _load();
  }

  Future<void> _open(String id, {String? itemId}) async =>
      setState(() => _opened = _PlanTarget(id, itemId));

  void _takeRequest() {
    final target = _planRequests.value;
    if (target == null) return;
    _planRequests.value = null;
    if (mounted) setState(() => _opened = target);
  }

  @override
  void dispose() {
    _planRequests.removeListener(_takeRequest);
    super.dispose();
  }

  Future<void> _create() async {
    setState(() => _openingForm = true);
    try {
      final options = await widget.repository.options();
      if (!mounted) return;
      if (options.availableProjects.isEmpty) {
        showAppToast(
          context,
          'لا توجد مشاريع متاحة لإنشاء خطة',
          tone: AppTone.warning,
        );
        return;
      }
      String? id;
      final saved = await showPlanForm(
        context,
        title: 'خطة جديدة',
        submitLabel: 'إنشاء الخطة',
        fields: [
          PlanField(
            'costCenterId',
            'المشروع',
            type: PlanFieldType.select,
            required: true,
            options: options.availableProjects,
          ),
          ...planDates(null, null, required: true),
          PlanField(
            'engineerUserId',
            'مهندس المشروع',
            type: PlanFieldType.select,
            options: options.engineers,
          ),
          PlanField(
            'qcUserId',
            'مهندس الجودة',
            type: PlanFieldType.select,
            options: options.reviewers,
          ),
          if (options.templates.isNotEmpty)
            PlanField(
              'templateId',
              'القالب',
              type: PlanFieldType.select,
              options: options.templates,
            ),
        ],
        save: (body) async => id = await widget.repository.create(body),
      );
      if (mounted && saved && id != null) {
        showAppToast(context, 'تم إنشاء الخطة');
        setState(() {
          _tab = _PlansTab.plans;
          _status = null;
        });
        await _open(id!);
      }
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
    } finally {
      if (mounted) setState(() => _openingForm = false);
    }
  }

  Future<void> _openFilters() async {
    final result = await showAppFilterSheet<String>(
      context: context,
      subtitle: plansLabel,
      initial: _status ?? '',
      empty: '',
      isActive: (value) => value.isNotEmpty,
      fields: (context, draft, update) => AppFilterGrid(
        children: [
          AppSelect<String>(
            compact: true,
            searchable: false,
            label: 'حالة الخطة',
            value: draft,
            options: [
              const AppSelectOption(value: '', label: 'كل الحالات'),
              for (final state in _planFilterStates)
                AppSelectOption(value: state.code, label: _planLabel(state)),
            ],
            onChanged: (value) => update(value ?? ''),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _status = result.isEmpty ? null : result);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final opened = _opened;
    if (opened != null) {
      return _PlanDetailScreen(
        key: ValueKey('${opened.id}:${opened.itemId}'),
        repository: widget.repository,
        access: _access,
        id: opened.id,
        itemId: opened.itemId,
        onBack: () {
          setState(() => _opened = null);
          _load();
          if (_access.canSeeReviewQueue) _countReviews();
        },
      );
    }
    final tabs = [
      const AppTab(_PlansTab.plans, 'الخطط'),
      if (_access.canSeeReviewQueue)
        AppTab(_PlansTab.review, 'المراجعة', count: _queue?.length ?? 0),
    ];
    final count = switch (_tab) {
      _PlansTab.plans => _plans == null ? null : '${_plans!.length} خطة',
      _PlansTab.review => _queue == null ? null : '${_queue!.length} بند',
    };
    return AppScreen(
      title: plansLabel,
      subtitle: _access.seesAll
          ? count
          : 'المشاريع المسندة إليك · ${count ?? ''}',
      actions: [
        if (_access.canCreate)
          AppAddButton(
            label: 'خطة جديدة',
            onPressed: _openingForm ? null : _create,
          ),
      ],
      onRefresh: _load,
      tabs: tabs.length > 1
          ? AppTabs<_PlansTab>(value: _tab, tabs: tabs, onChanged: _select)
          : null,
      body: [
        if (_tab == _PlansTab.plans) ...[
          AppFilterBar(
            activeCount: _status == null ? 0 : 1,
            summary: _status == null
                ? ''
                : _planLabel(PlanState.parse(_status!)),
            onOpen: _openFilters,
            onClear: () {
              setState(() => _status = null);
              _load();
            },
          ),
          const SizedBox(height: 10),
        ],
        if (_loading &&
            switch (_tab) {
              _PlansTab.plans => _plans != null,
              _PlansTab.review => _queue != null,
            })
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: LinearProgressIndicator(minHeight: 2),
          ),
        if (_error != null)
          AppErrorPanel(error: _error, onRetry: _load)
        else
          switch (_tab) {
            _PlansTab.plans => _plansTable(),
            _PlansTab.review => _reviewList(),
          },
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _plansTable() {
    final rows = _plans;
    if (rows == null) return const AppSkeletonList(rows: 3);
    if (rows.isEmpty) {
      return AppEmptyState(
        icon: _status == null ? LucideIcons.clipboardList : LucideIcons.searchX,
        title: _status == null ? 'لا توجد خطط بعد' : 'لا توجد خطط بهذه الحالة',
        action: _status == null && _access.canCreate
            ? AppAddButton(
                label: 'خطة جديدة',
                onPressed: _openingForm ? null : _create,
              )
            : null,
      );
    }
    return Column(
      children: [
        for (final plan in rows) ...[
          _PlanCard(plan: plan, onTap: () => _open(plan.id)),
          const SizedBox(height: AppSpace.sm),
        ],
      ],
    );
  }

  /// Items waiting for this reviewer, oldest submission first (the server's
  /// order), each opening its plan at the item.
  Widget _reviewList() {
    final rows = _queue;
    if (rows == null) return const AppSkeletonList(rows: 3);
    if (rows.isEmpty) {
      return const AppEmptyState(
        icon: LucideIcons.clipboardCheck,
        title: 'لا توجد بنود بانتظار مراجعتك',
        message: 'أي بند يسلّمه مهندس المشروع للمراجعة سيظهر هنا.',
      );
    }
    return Column(
      children: [
        for (final item in rows) ...[
          _ReviewCard(
            item: item,
            onOpen: () => _open(item.planId, itemId: item.id),
          ),
          const SizedBox(height: AppSpace.sm),
        ],
      ],
    );
  }
}

/// A plan to show, with the item the user came for.
class _PlanTarget {
  const _PlanTarget(this.id, [this.itemId]);
  final String id;
  final String? itemId;
}

final _planRequests = ValueNotifier<_PlanTarget?>(null);

/// Opens a plan inside the plans page, under the workspace bar (from a
/// notification, after the shell has switched to the plans page).
Future<void> openPlan(
  BuildContext context, {
  required PlanRepository repository,
  required PlanAccess access,
  required String id,
  String? itemId,
}) async => _planRequests.value = _PlanTarget(id, itemId);

class _PlanDetailScreen extends StatefulWidget {
  const _PlanDetailScreen({
    super.key,
    required this.repository,
    required this.access,
    required this.id,
    required this.onBack,
    this.itemId,
  });

  final VoidCallback onBack;

  final PlanRepository repository;
  final PlanAccess access;
  final String id;
  final String? itemId;

  @override
  State<_PlanDetailScreen> createState() => _PlanDetailScreenState();
}

class _PlanDetailScreenState extends State<_PlanDetailScreen> {
  PlanDetails? _details;
  Object? _error;
  bool _busy = false;
  bool _showCancelled = false;
  bool _timesheet = false;

  /// Work types start open, as on the web; groups start closed so a long
  /// plan stays short on a phone. A group opens by itself when it holds the
  /// item the user came for (review queue or a notification).
  final _closedTypes = <String>{};
  final _openSections = <String>{};
  final _focusKey = GlobalKey();
  bool _focused = false;

  PlanRepository get _repository => widget.repository;
  PlanAccess get _access => widget.access;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final details = await _repository.details(widget.id);
      if (!mounted) return;
      setState(() {
        _details = details;
        final target = details.sections
            .where((s) => s.items.any((item) => item.id == widget.itemId))
            .firstOrNull;
        if (target != null && !_focused) _openSections.add(target.id);
      });
      if (!_focused && widget.itemId != null) {
        _focused = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final target = _focusKey.currentContext;
          if (target != null) {
            Scrollable.ensureVisible(
              target,
              alignment: .2,
              duration: AppMotion.duration(context, AppMotion.enter),
              curve: AppMotion.curve,
            );
          }
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  /// Runs one action at a time; the result reloads the plan and says so.
  Future<void> _run(Future<bool> Function() action, {String? done}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final changed = await action();
      if (!mounted || !changed) return;
      if (done != null) showAppToast(context, done);
      await _load();
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _form(
    String title,
    List<PlanField> fields,
    Future<void> Function(PlanJson) save, {
    String submit = 'حفظ',
  }) => showPlanForm(
    context,
    title: title,
    fields: fields,
    save: save,
    submitLabel: submit,
  );

  Future<void> _editPlan(ProjectPlan plan) => _run(
    () => _form(
      'تعديل مدة الخطة',
      planDates(plan.start, plan.end, required: true),
      (data) => _repository.update(plan.id, {
        ...data,
        'costCenterId': plan.projectId,
        'version': plan.version,
      }),
    ),
    done: 'تم تعديل مدة الخطة',
  );

  Future<void> _saveTemplate(ProjectPlan plan) => _run(
    () => _form(
      'حفظ كقالب',
      [const PlanField('name', 'اسم القالب', required: true)],
      (data) => _repository.saveTemplate(plan.id, data['name'] as String),
    ),
    done: 'تم حفظ الخطة كقالب',
  );

  Future<void> _section(
    ProjectPlan plan, {
    PlanSection? section,
    PlanSection? workType,
  }) => _run(
    () => _form(
      section != null ? 'تعديل مجموعة الأعمال' : 'مجموعة أعمال جديدة',
      [
        if (section == null && workType == null)
          const PlanField('workTitle', 'نوع الأعمال', required: true),
        PlanField(
          'title',
          'عنوان المجموعة',
          initial: section?.title,
          required: true,
        ),
        ...planDates(
          section?.start ?? plan.start,
          section?.end ?? plan.end,
          required: true,
        ),
      ],
      (data) => _repository.saveSection(plan.id, section, {
        ...data,
        'workTitleId': workType?.titleId,
        'contractorId': section?.contractorId,
      }),
    ),
    done: section == null ? 'تمت إضافة المجموعة' : 'تم تعديل المجموعة',
  );

  Future<void> _item(PlanSection section, [PlanItem? item]) => _run(
    () => _form(
      item == null ? 'بند جديد' : 'تعديل البند',
      [
        PlanField('title', 'عنوان البند', initial: item?.title, required: true),
        PlanField(
          'description',
          'الوصف',
          initial: item?.description,
          maxLength: 2000,
        ),
        PlanField(
          'durationDays',
          'عدد الأيام',
          type: PlanFieldType.duration,
          initial: item?.duration,
          required: true,
        ),
        ...planDates(item?.start, item?.end, required: false),
      ],
      (data) => _repository.saveItem(section.id, item, {
        ...data,
        'contractorId': item?.contractorId,
      }),
    ),
    done: item == null ? 'تمت إضافة البند' : 'تم تعديل البند',
  );

  Future<void> _assign({
    required String title,
    required String path,
    required String field,
    required String? current,
    required int version,
    required List<PlanOption> Function(PlanOptions) choices,
  }) => _run(() async {
    final options = await _repository.options();
    if (!mounted) return false;
    return _form(
      'إسناد $title',
      [
        PlanField(
          field,
          title,
          type: PlanFieldType.select,
          initial: current,
          options: choices(options),
        ),
      ],
      (data) =>
          _repository.assign(path, field, data[field] as String?, version),
    );
  }, done: 'تم الإسناد');

  Future<void> _review(PlanItem item, PlanState decision) => _run(
    () => _form(
      decision == PlanState.done ? 'قبول البند' : 'رفض البند',
      [
        PlanField(
          'note',
          decision == PlanState.rejected ? 'سبب الرفض' : 'ملاحظة الجودة',
          required: decision == PlanState.rejected,
          maxLength: 1000,
        ),
      ],
      (data) => _repository.step(item, 'review', {
        ...data,
        'decision': decision.code,
      }),
      submit: decision == PlanState.done ? 'قبول' : 'رفض',
    ),
    done: decision == PlanState.done ? 'تم قبول البند' : 'تم رفض البند',
  );

  Future<void> _cancel(PlanItem item) => _run(
    () => _form(
      'إلغاء البند',
      [
        const PlanField(
          'reason',
          'سبب الإلغاء',
          required: true,
          maxLength: 500,
        ),
      ],
      (data) => _repository.step(item, 'cancel', data),
      submit: 'إلغاء البند',
    ),
    done: 'تم إلغاء البند',
  );

  Future<void> _step(PlanItem item, String action, String done) =>
      _run(() async {
        await _repository.step(item, action);
        return true;
      }, done: done);

  @override
  Widget build(BuildContext context) {
    final details = _details;
    final plan = details?.plan;
    return AppScreen(
      title: plan?.name ?? 'خطة المشروع',
      subtitle: plan == null
          ? null
          : '${plan.code} · ${_planLabel(plan.status)}',
      onBack: widget.onBack,
      backTooltip: 'العودة للخطط',
      onRefresh: _load,
      buildAll: true,
      hero: details == null
          ? (_error == null ? const AppHeroPlaceholder() : null)
          : _hero(details.plan),
      tabs: details != null && _access.canSeeTimesheet
          ? AppTabs<bool>(
              value: _timesheet,
              tabs: const [AppTab(false, 'الخطة'), AppTab(true, 'Timesheet')],
              onChanged: (value) => setState(() => _timesheet = value),
            )
          : null,
      error: details == null ? _error : null,
      onRetry: _load,
      body: details == null
          ? [if (_error == null) const AppSkeletonList(rows: 2)]
          : _timesheet
          ? [
              PlanTimesheet(details: details),
              const SizedBox(height: AppSpace.lg),
            ]
          : _content(details),
    );
  }

  Widget _hero(ProjectPlan plan) {
    final metrics = plan.metrics;
    return AppHero(
      key: const ValueKey('plan-hero'),
      label: 'نسبة الإنجاز',
      icon: LucideIcons.clipboardList,
      value: AppValue.percent(metrics.progress),
      status: _planLabel(plan.status),
      caption: _dateRange(plan.start, plan.end),
      progress: AppProgress(
        metrics.progress.toDouble() / 100,
        label: '${metrics.done} من ${metrics.total} بند مكتمل',
      ),
      metrics: [
        AppMetric(
          'للمراجعة',
          AppValue.count(metrics.underReview),
          icon: LucideIcons.clipboardCheck,
          tone: AppTone.warning,
        ),
        AppMetric(
          'متأخر',
          AppValue.count(metrics.overdue),
          icon: LucideIcons.clockAlert,
          tone: AppTone.danger,
        ),
        AppMetric(
          'مرفوض',
          AppValue.count(metrics.rejected),
          icon: LucideIcons.circleX,
          tone: AppTone.danger,
        ),
      ],
    );
  }

  List<Widget> _content(PlanDetails details) {
    final plan = details.plan;
    final metrics = plan.metrics;
    final groups = <String, List<PlanSection>>{};
    for (final section in details.sections) {
      groups.putIfAbsent(section.titleId, () => []).add(section);
    }
    final hasCancelled = details.sections.any(
      (section) => section.items.any((item) => item.cancelled),
    );
    return [
      if (_error != null) ...[
        AppErrorPanel(error: _error, onRetry: _load),
        const SizedBox(height: AppSpace.sm),
      ],
      const AppSectionHeader('فريق المشروع'),
      _Card(
        child: Column(
          children: [
            _PersonRow(
              role: 'مهندس المشروع',
              name: plan.engineer,
              onAssign: _access.manage && !_busy
                  ? () => _assign(
                      title: 'مهندس المشروع',
                      path: '/${plan.id}/engineer',
                      field: 'userId',
                      current: plan.engineerId,
                      version: plan.version,
                      choices: (options) => options.engineers,
                    )
                  : null,
            ),
            Divider(height: 1, color: context.tokens.line),
            _PersonRow(
              role: 'مهندس الجودة',
              name: plan.reviewer,
              onAssign: _access.manage && !_busy
                  ? () => _assign(
                      title: 'مهندس الجودة',
                      path: '/${plan.id}/qc',
                      field: 'userId',
                      current: plan.reviewerId,
                      version: plan.version,
                      choices: (options) => options.reviewers,
                    )
                  : null,
            ),
          ],
        ),
      ),
      if (_access.manage) ...[
        const SizedBox(height: AppSpace.sm),
        AppToolbar(
          tools: [
            AppTool(
              label: 'تعديل المدة',
              icon: LucideIcons.calendarRange,
              onTap: _busy ? null : () => _editPlan(plan),
            ),
            if (groups.isNotEmpty)
              AppTool(
                label: 'حفظ كقالب',
                icon: LucideIcons.copy,
                onTap: _busy ? null : () => _saveTemplate(plan),
              ),
          ],
        ),
      ],
      const AppSectionHeader('مؤشرات التنفيذ'),
      AppStatGrid(
        children: [
          AppStatCard(
            label: 'سُلّم في الموعد',
            value: AppValue.count(metrics.onTime),
            icon: LucideIcons.circleCheck,
            tone: AppTone.success,
            figureFirst: true,
          ),
          AppStatCard(
            label: 'سُلّم بعد الموعد',
            value: AppValue.count(metrics.late),
            icon: LucideIcons.clock,
            tone: AppTone.warning,
            figureFirst: true,
          ),
        ],
      ),
      if (details.contractors.isNotEmpty) ...[
        const SizedBox(height: AppSpace.xs),
        _Card(
          child: Column(
            children: [
              for (final (i, contractor) in details.contractors.indexed) ...[
                if (i > 0) Divider(height: 1, color: context.tokens.line),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          contractor.name ?? 'بدون مقاول',
                          style: context.text.label.copyWith(
                            color: context.tokens.ink,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 150,
                        child: _ProgressCell(metrics: contractor.metrics),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
      const AppSectionHeader('الأعمال'),
      if (_access.manage && hasCancelled) ...[
        AppSwitchTile(
          boxed: true,
          label: 'إظهار البنود الملغاة',
          value: _showCancelled,
          onChanged: (value) => setState(() => _showCancelled = value),
        ),
        const SizedBox(height: AppSpace.sm),
      ],
      if (groups.isEmpty)
        AppEmptyState(
          icon: LucideIcons.layers,
          title: 'لا توجد مجموعات أعمال',
          message: _access.manage ? 'ابدأ بإضافة نوع أعمال للخطة.' : null,
          action: _access.manage
              ? AppAddButton(
                  label: 'نوع أعمال جديد',
                  onPressed: _busy ? null : () => _section(plan),
                  secondary: true,
                )
              : null,
        ),
      for (final sections in groups.values) ...[
        _workType(plan, sections),
        const SizedBox(height: AppSpace.sm),
      ],
      if (_access.manage && groups.isNotEmpty)
        AppAddButton(
          label: 'نوع أعمال جديد',
          icon: LucideIcons.layers,
          onPressed: _busy ? null : () => _section(plan),
        ),
      const SizedBox(height: AppSpace.lg),
    ];
  }

  /// A work type: one collapsible block holding its groups.
  Widget _workType(ProjectPlan plan, List<PlanSection> sections) {
    final tokens = context.tokens;
    final id = sections.first.titleId;
    final open = !_closedTypes.contains(id);
    final done = sections.fold<int>(0, (sum, s) => sum + s.metrics.done);
    final total = sections.fold<int>(0, (sum, s) => sum + s.metrics.total);
    return _Card(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: () => setState(
              () => open ? _closedTypes.add(id) : _closedTypes.remove(id),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              child: Row(
                children: [
                  _Chevron(open: open),
                  const SizedBox(width: AppSpace.xs),
                  Expanded(
                    child: Text(
                      sections.first.workTitle ?? 'الأعمال',
                      style: context.text.section,
                    ),
                  ),
                  Text(
                    '${sections.length} مجموعة · $done من $total بند',
                    style: context.text.caption,
                  ),
                ],
              ),
            ),
          ),
          if (open) ...[
            Divider(height: 1, color: tokens.line),
            Padding(
              padding: const EdgeInsets.all(AppSpace.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final section in sections) ...[
                    _sectionTile(plan, section),
                    const SizedBox(height: AppSpace.xs),
                  ],
                  if (_access.manage)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: AppAddButton(
                        label: 'مجموعة أعمال جديدة',
                        secondary: true,
                        onPressed: _busy
                            ? null
                            : () => _section(plan, workType: sections.first),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// A group of works: a summary row that opens to its items.
  Widget _sectionTile(ProjectPlan plan, PlanSection section) {
    final tokens = context.tokens;
    final open = _openSections.contains(section.id);
    final items = [
      for (final item in section.items)
        if (!item.cancelled || _showCancelled) item,
    ];
    final waiting = section.items.where((item) {
      final actions = _access.actionsFor(plan, item);
      return actions.review || actions.start || actions.submit;
    }).length;
    return Container(
      decoration: BoxDecoration(
        color: open ? Colors.white : tokens.sunken,
        borderRadius: BorderRadius.circular(AppRadius.md + 2),
        border: Border.all(
          color: open ? tokens.brand.withValues(alpha: .3) : tokens.line,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md + 2),
            onTap: () => setState(
              () => open
                  ? _openSections.remove(section.id)
                  : _openSections.add(section.id),
            ),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _Chevron(open: open, size: 17),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          section.title,
                          style: context.text.label.copyWith(
                            color: tokens.ink,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      if (waiting > 0) ...[
                        AppTag('$waiting بانتظارك', tone: AppTone.warning),
                        const SizedBox(width: 4),
                      ],
                      if (open && _access.manage) ...[
                        AppEditButton(
                          tooltip: 'تعديل ${section.title}',
                          onPressed: _busy
                              ? null
                              : () => _section(plan, section: section),
                        ),
                        AppEditButton(
                          tooltip: 'إسناد مقاول للمجموعة',
                          icon: LucideIcons.hardHat,
                          onPressed: _busy
                              ? null
                              : () => _assign(
                                  title: 'مقاول المجموعة',
                                  path: '/sections/${section.id}/contractor',
                                  field: 'contractorId',
                                  current: section.contractorId,
                                  version: section.version,
                                  choices: (options) => options.contractors,
                                ),
                        ),
                      ],
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 23),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 2,
                          children: [
                            _DateSpan(start: section.start, end: section.end),
                            if (section.contractor != null)
                              Text(
                                'المقاول: ${section.contractor}',
                                style: context.text.caption,
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        _ProgressCell(metrics: section.metrics),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(AppSpace.xs),
                      child: Text(
                        'لا توجد بنود في المجموعة',
                        style: context.text.caption,
                      ),
                    ),
                  for (final item in items) ...[
                    _itemTile(
                      plan,
                      section,
                      item,
                      highlighted: item.id == widget.itemId,
                    ),
                    const SizedBox(height: 6),
                  ],
                  if (_access.manage)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: AppAddButton(
                        label: 'بند جديد',
                        secondary: true,
                        onPressed: _busy ? null : () => _item(section),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _itemTile(
    ProjectPlan plan,
    PlanSection section,
    PlanItem item, {
    bool highlighted = false,
  }) {
    final tokens = context.tokens;
    final actions = _access.actionsFor(plan, item);
    final tone = item.cancelled ? AppTone.neutral : _stateTone(item.status);
    return ClipRRect(
      key: highlighted ? _focusKey : null,
      borderRadius: BorderRadius.circular(AppRadius.md + 2),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: highlighted ? AppTokens.warningTint : Colors.white,
          border: Border.all(
            color: highlighted
                ? AppTokens.warning.withValues(alpha: .45)
                : tokens.line,
          ),
          borderRadius: BorderRadius.circular(AppRadius.md + 2),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The item's state at a glance, down its leading edge.
              Container(width: 4, color: tone.foreground(tokens)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              item.title,
                              style: context.text.section.copyWith(
                                fontSize: 14.5,
                                color: item.cancelled
                                    ? tokens.muted
                                    : tokens.ink,
                                decoration: item.cancelled
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpace.xs),
                          _itemTag(item),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _InfoChip(
                            icon: LucideIcons.timer,
                            label: 'المدة',
                            value: '${item.duration} يوم',
                          ),
                          if (item.start != null || item.end != null)
                            _InfoChip(
                              icon: LucideIcons.calendarDays,
                              child: _DateSpan(
                                start: item.start,
                                end: item.end,
                                style: _chipText(context),
                              ),
                            ),
                          if (item.contractor != null)
                            _InfoChip(
                              icon: LucideIcons.hardHat,
                              value: item.contractor!,
                            ),
                        ],
                      ),
                      if (item.description != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          item.description!,
                          style: context.text.body.copyWith(
                            fontSize: 13,
                            color: tokens.muted,
                          ),
                        ),
                      ],
                      if (item.note != null) ...[
                        const SizedBox(height: AppSpace.xs),
                        AppNotice(
                          icon: LucideIcons.messageSquareText,
                          tone: item.status == PlanState.rejected
                              ? AppTone.danger
                              : AppTone.info,
                          message: 'ملاحظة الجودة: ${item.note}',
                        ),
                      ],
                      if (item.cancelReason != null) ...[
                        const SizedBox(height: AppSpace.xs),
                        AppNotice(
                          icon: LucideIcons.ban,
                          tone: AppTone.neutral,
                          message: 'سبب الإلغاء: ${item.cancelReason}',
                        ),
                      ],
                      if (actions.review) ...[
                        const SizedBox(height: AppSpace.sm),
                        AppDecisionPanel(
                          title: 'البند بانتظار مراجعتك',
                          message:
                              'اقبل البند ليُسجَّل منجزًا، أو ارفضه مع سبب يعرفه المهندس.',
                          approveLabel: 'قبول',
                          enabled: !_busy,
                          onApprove: () => _review(item, PlanState.done),
                          onReject: () => _review(item, PlanState.rejected),
                        ),
                      ],
                      if (actions.start || actions.submit) ...[
                        const SizedBox(height: AppSpace.sm),
                        AppPrimaryButton(
                          label: actions.submit
                              ? 'تسليم للمراجعة'
                              : actions.resume
                              ? 'استئناف التنفيذ'
                              : 'بدء التنفيذ',
                          icon: actions.submit
                              ? LucideIcons.send
                              : LucideIcons.play,
                          onPressed: _busy
                              ? null
                              : () => actions.submit
                                    ? _step(
                                        item,
                                        'submit',
                                        'تم تسليم البند للمراجعة',
                                      )
                                    : _step(item, 'start', 'بدأ تنفيذ البند'),
                        ),
                      ],
                      if (actions.blockedReason != null) ...[
                        const SizedBox(height: AppSpace.xs),
                        AppNotice(
                          icon: LucideIcons.userRoundSearch,
                          tone: AppTone.warning,
                          message: actions.blockedReason!,
                        ),
                      ],
                      if (actions.edit || actions.assign || actions.cancel) ...[
                        const SizedBox(height: AppSpace.sm),
                        Row(
                          children: [
                            if (actions.edit)
                              Expanded(
                                child: _ItemAction(
                                  label: 'تعديل',
                                  icon: LucideIcons.pencil,
                                  onTap: _busy
                                      ? null
                                      : () => _item(section, item),
                                ),
                              ),
                            if (actions.assign) ...[
                              const SizedBox(width: 6),
                              Expanded(
                                child: _ItemAction(
                                  label: 'المقاول',
                                  icon: LucideIcons.hardHat,
                                  onTap: _busy
                                      ? null
                                      : () => _assign(
                                          title: 'مقاول البند',
                                          path: '/items/${item.id}/contractor',
                                          field: 'contractorId',
                                          current: item.contractorId,
                                          version: item.version,
                                          choices: (options) =>
                                              options.contractors,
                                        ),
                                ),
                              ),
                            ],
                            if (actions.cancel) ...[
                              const SizedBox(width: 6),
                              Expanded(
                                child: _ItemAction(
                                  label: 'إلغاء',
                                  icon: LucideIcons.ban,
                                  danger: true,
                                  onTap: _busy ? null : () => _cancel(item),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One plan in the list: name and status, progress, the team and dates.
class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan, required this.onTap});

  final ProjectPlan plan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final radius = BorderRadius.circular(AppRadius.lg);
    return AppPressScale(
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: tokens.line),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: tokens.wash,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Icon(
                        LucideIcons.clipboardList,
                        size: 18,
                        color: tokens.brand,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            plan.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.section,
                          ),
                          Text(plan.code, style: context.text.caption),
                        ],
                      ),
                    ),
                    _planTag(plan.status),
                    const SizedBox(width: 4),
                    Icon(
                      LucideIcons.chevronLeft,
                      size: 18,
                      color: tokens.faint,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.sm),
                _ProgressCell(metrics: plan.metrics),
                const SizedBox(height: AppSpace.xs),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    AppTag(
                      plan.engineer ?? 'بدون مهندس مشروع',
                      icon: LucideIcons.hardHat,
                      tone: plan.engineer == null
                          ? AppTone.warning
                          : AppTone.neutral,
                    ),
                    AppTag(
                      plan.reviewer ?? 'بدون مهندس جودة',
                      icon: LucideIcons.shieldCheck,
                      tone: plan.reviewer == null
                          ? AppTone.warning
                          : AppTone.neutral,
                    ),
                    _InfoChip(
                      icon: LucideIcons.calendarDays,
                      child: _DateSpan(
                        start: plan.start,
                        end: plan.end,
                        style: _chipText(context),
                      ),
                    ),
                    if (plan.metrics.overdue > 0)
                      AppTag(
                        '${plan.metrics.overdue} متأخر',
                        icon: LucideIcons.clockAlert,
                        tone: AppTone.danger,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One item waiting for review: what, where, when it was due, and one way
/// in.
class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.item, required this.onOpen});

  final PlanItem item;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final radius = BorderRadius.circular(AppRadius.lg);
    return AppPressScale(
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: item.overdue
                ? AppTokens.danger.withValues(alpha: .3)
                : tokens.line,
          ),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppTokens.warningTint,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: const Icon(
                        LucideIcons.clipboardCheck,
                        size: 18,
                        color: AppTokens.warning,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.title, style: context.text.section),
                          Text(
                            [item.project, ?item.group].join(' · '),
                            style: context.text.caption,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.xs),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    AppTag('${item.duration} يوم', icon: LucideIcons.timer),
                    if (item.end != null)
                      AppTag(
                        'الموعد ${displayPlanDate(item.end!)}',
                        icon: LucideIcons.calendarDays,
                      ),
                    if (item.contractor != null)
                      AppTag(item.contractor!, icon: LucideIcons.hardHat),
                    if (item.overdue)
                      const AppTag(
                        'متأخر',
                        tone: AppTone.danger,
                        icon: LucideIcons.clockAlert,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpace.sm),
                OutlinedButton.icon(
                  onPressed: onOpen,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    foregroundColor: tokens.brandStrong,
                    side: BorderSide(color: tokens.brand.withValues(alpha: .4)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                  ),
                  icon: const Icon(LucideIcons.clipboardCheck, size: 17),
                  label: const Text('مراجعة البند'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Chevron extends StatelessWidget {
  const _Chevron({required this.open, this.size = 19});

  final bool open;
  final double size;

  @override
  Widget build(BuildContext context) => AnimatedRotation(
    turns: open ? 0 : .25,
    duration: AppMotion.duration(context, AppMotion.feedback),
    curve: AppMotion.curve,
    child: Icon(
      LucideIcons.chevronDown,
      size: size,
      color: context.tokens.muted,
    ),
  );
}

/// A small fact about an item: icon, optional label, value.
class _InfoChip extends StatelessWidget {
  const _InfoChip({
    required this.icon,
    this.value = '',
    this.label,
    this.child,
  });

  final IconData icon;
  final String value;
  final String? label;

  /// Replaces the value text (dates with their arrow).
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: tokens.sunken,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: tokens.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: tokens.muted),
          const SizedBox(width: 5),
          if (label != null) ...[Text('$label ', style: context.text.caption)],
          Flexible(
            child: DefaultTextStyle.merge(
              style: context.text.caption.copyWith(
                color: tokens.ink,
                fontWeight: FontWeight.w700,
                fontFeatures: AppTypography.tabular,
              ),
              child:
                  child ??
                  Text(
                    value,
                    style: context.text.caption.copyWith(
                      color: tokens.ink,
                      fontWeight: FontWeight.w700,
                      fontFeatures: AppTypography.tabular,
                    ),
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One of an item's management buttons: tinted so it reads as a button,
/// red for cancelling.
class _ItemAction extends StatelessWidget {
  const _ItemAction({
    required this.label,
    required this.icon,
    required this.onTap,
    this.danger = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final color = danger ? AppTokens.danger : tokens.brand;
    return AppPressScale(
      enabled: onTap != null,
      child: TextButton.icon(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: color,
          backgroundColor: color.withValues(alpha: .08),
          minimumSize: const Size(0, 38),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: BorderSide(color: color.withValues(alpha: .22)),
          ),
          textStyle: context.text.label.copyWith(fontSize: 12.5),
        ),
        icon: Icon(icon, size: 15),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.child,
    this.padding = const EdgeInsets.all(AppSpace.sm),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      border: Border.all(color: context.tokens.line),
    ),
    child: child,
  );
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.role, required this.name, this.onAssign});

  final String role;
  final String? name;
  final VoidCallback? onAssign;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: name == null ? AppTokens.warningTint : tokens.wash,
              shape: BoxShape.circle,
            ),
            child: Icon(
              name == null ? LucideIcons.userRoundX : LucideIcons.userRound,
              size: 17,
              color: name == null ? AppTokens.warning : tokens.brand,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(role, style: context.text.caption),
                Text(
                  name ?? 'غير مسند',
                  style: context.text.label.copyWith(
                    color: name == null ? AppTokens.warning : tokens.ink,
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
          ),
          if (onAssign != null)
            Tooltip(
              message: 'إسناد $role',
              child: _ItemAction(
                label: name == null ? 'إسناد' : 'تغيير',
                icon: LucideIcons.userRoundPlus,
                onTap: onAssign,
              ),
            ),
        ],
      ),
    );
  }
}

class _ProgressCell extends StatelessWidget {
  const _ProgressCell({required this.metrics});

  final PlanMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final value = (metrics.progress.toDouble() / 100).clamp(0.0, 1.0);
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${metrics.done} من ${metrics.total}',
                style: context.text.caption,
              ),
            ),
            Text(
              '${metrics.progress}%',
              textDirection: TextDirection.ltr,
              style: context.text.caption.copyWith(
                color: tokens.ink,
                fontWeight: FontWeight.w800,
                fontFeatures: AppTypography.tabular,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: value,
            minHeight: 6,
            color: value >= 1 ? AppTokens.success : tokens.brand,
            backgroundColor: tokens.line,
          ),
        ),
      ],
    );
  }
}

const _planFilterStates = [
  PlanState.drafted,
  PlanState.inProgress,
  PlanState.done,
];

String _planLabel(PlanState state) =>
    state == PlanState.done ? 'منتهية' : state.label;

AppTone _stateTone(PlanState state) => switch (state) {
  PlanState.drafted => AppTone.neutral,
  PlanState.inProgress => AppTone.info,
  PlanState.underReview => AppTone.warning,
  PlanState.rejected => AppTone.danger,
  PlanState.done => AppTone.success,
};

Widget _planTag(PlanState state) =>
    AppTag(_planLabel(state), tone: _stateTone(state));

Widget _itemTag(PlanItem item) {
  if (item.cancelled) return const AppTag('ملغي', icon: LucideIcons.ban);
  return Wrap(
    spacing: 4,
    runSpacing: 4,
    children: [
      AppTag(item.status.label, tone: _stateTone(item.status)),
      if (item.overdue)
        const AppTag('متأخر', tone: AppTone.danger, icon: LucideIcons.clock),
    ],
  );
}

TextStyle _chipText(BuildContext context) => context.text.caption.copyWith(
  color: context.tokens.ink,
  fontWeight: FontWeight.w700,
);

/// "من 1/10/2026 إلى 31/10/2026", for places that take plain text.
String _dateRange(String? start, String? end) => [
  if (start != null) 'من ${displayPlanDate(start)}',
  if (end != null) 'إلى ${displayPlanDate(end)}',
].join(' ');

/// "1/10/2026 ← 31/10/2026": the start, an arrow towards the end, the end.
/// The arrow is an icon: the app font has no arrow character.
class _DateSpan extends StatelessWidget {
  const _DateSpan({required this.start, required this.end, this.style});

  final String? start;
  final String? end;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final text = (style ?? context.text.caption).copyWith(
      fontFeatures: AppTypography.tabular,
    );
    if (start == null || end == null) {
      return Text(_dateRange(start, end), style: text);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(displayPlanDate(start!), style: text),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Icon(
            LucideIcons.arrowLeft,
            size: 12,
            color: context.tokens.muted,
          ),
        ),
        Text(displayPlanDate(end!), style: text),
      ],
    );
  }
}
