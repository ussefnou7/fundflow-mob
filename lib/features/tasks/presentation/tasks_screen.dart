import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/server_clock.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_date_picker.dart';
import '../../../core/widgets/app_filter.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../data/tasks_repository.dart';
import '../domain/task_models.dart';

enum _Day { all, yesterday, today, tomorrow, pick }

final _taskRequests = ValueNotifier<String?>(null);

/// Opens one task in a sheet over the tasks page (from a notification,
/// after the workspace has switched to that page).
void focusTask(String id) => _taskRequests.value = id;

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _isoDay(int offset) => _iso(DateTime.now().add(Duration(days: offset)));

String _dayLabel(String iso) {
  if (iso == _isoDay(0)) return 'اليوم';
  if (iso == _isoDay(-1)) return 'أمس';
  if (iso == _isoDay(1)) return 'غدًا';
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

String _moment(String? value) {
  final d = serverWallTime(value);
  if (d == null) return '—';
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')} '
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

/// «المهام»: the same tasks in every company. Everyone, a holder of TASKS_MANAGE included, sees
/// only the tasks they are assigned or responsible for; the holder also filters them by user and
/// adds or edits through a sheet. Cards open in place on a tap.
class TasksScreen extends StatefulWidget {
  const TasksScreen({
    super.key,
    required this.repository,
    required this.canCreate,
  });

  final TasksRepository repository;
  final bool canCreate;

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  List<TaskItem>? _items;
  List<TaskUser> _people = const [];
  Object? _error;
  _Day _day = _Day.all;
  String? _picked;
  String _person = '';
  String? _expanded;

  String? get _date => switch (_day) {
    _Day.all => null,
    _Day.yesterday => _isoDay(-1),
    _Day.today => _isoDay(0),
    _Day.tomorrow => _isoDay(1),
    _Day.pick => _picked,
  };

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.canCreate) _loadPeople();
    _taskRequests.addListener(_takeRequest);
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeRequest());
  }

  @override
  void dispose() {
    _taskRequests.removeListener(_takeRequest);
    super.dispose();
  }

  /// The task the notification is about, open in a sheet with its actions.
  Future<void> _takeRequest() async {
    final id = _taskRequests.value;
    if (id == null || !mounted) return;
    _taskRequests.value = null;
    final TaskItem task;
    try {
      task = await widget.repository.task(id);
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
      return;
    }
    if (!mounted) return;
    await showAppSheet<void>(
      context,
      builder: (sheetContext) {
        void close(VoidCallback then) {
          Navigator.pop(sheetContext);
          then();
        }

        return AppSheetScaffold(
          title: 'المهمة',
          child: _TaskCard(
            task: task,
            open: true,
            onToggle: () {},
            onComplete: () => close(
              () => _run(
                () => widget.repository.complete(task),
                'تم تعليم المهمة منتهية',
              ),
            ),
            onReopen: () => close(
              () => _run(
                () => widget.repository.reopen(task),
                'أُعيد فتح المهمة',
              ),
            ),
            onEdit: () => close(() => _openForm(task)),
            onDelete: () => close(() => _delete(task)),
          ),
        );
      },
    );
  }

  Future<void> _loadPeople() async {
    try {
      final people = await widget.repository.assignees();
      if (mounted) setState(() => _people = people);
    } catch (_) {
      // The form shows its own error if the list is still missing.
    }
  }

  Future<void> _load() async {
    try {
      final items = await widget.repository.list(date: _date, userId: _person);
      if (mounted) {
        setState(() {
          _items = items;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  void _setDay(_Day day) {
    setState(() {
      _day = day;
      _items = null;
    });
    _load();
  }

  Future<void> _openForm([TaskItem? task]) async {
    if (_people.isEmpty) await _loadPeople();
    if (!mounted) return;
    final saved = await showAppSheet<TaskItem>(
      context,
      tall: true,
      dismissible: false,
      builder: (_) => _TaskSheet(
        repository: widget.repository,
        people: _people,
        task: task,
      ),
    );
    if (saved == null || !mounted) return;
    showAppToast(context, task == null ? 'تمت إضافة المهمة' : 'تم حفظ المهمة');
    setState(() => _expanded = saved.id);
    _load();
  }

  Future<void> _run(Future<void> Function() work, String done) async {
    try {
      await work();
      if (!mounted) return;
      showAppToast(context, done);
      _load();
    } catch (error) {
      if (mounted) {
        showAppToast(context, error.toString(), tone: AppTone.danger);
      }
    }
  }

  Future<void> _delete(TaskItem task) async {
    final ok =
        await showAppSheet<bool>(
          context,
          builder: (sheetContext) => AppSheetScaffold(
            title: 'حذف المهمة',
            footer: AppSheetActions(
              primaryLabel: 'حذف',
              destructive: true,
              onPrimary: () => Navigator.pop(sheetContext, true),
              secondaryLabel: 'تراجع',
              onSecondary: () => Navigator.pop(sheetContext, false),
            ),
            child: const Text('حذف المهمة نهائيًا؟'),
          ),
        ) ??
        false;
    if (ok) await _run(() => widget.repository.delete(task), 'تم حذف المهمة');
  }

  @override
  Widget build(BuildContext context) {
    final rows = _items ?? const <TaskItem>[];
    final open = rows.where((t) => !t.completed).length;
    return AppScreen(
      title: 'المهام',
      subtitle: _items == null
          ? null
          : '$open مفتوحة · ${rows.length - open} منتهية',
      actions: [
        if (widget.canCreate)
          AppAddButton(label: 'مهمة جديدة', onPressed: () => _openForm()),
      ],
      onRefresh: _load,
      body: [
        _DayChips(value: _day, onChanged: _setDay),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: AppDateFilterField(
                label: 'تاريخ آخر',
                value: _day == _Day.pick ? _picked : null,
                onChanged: (value) {
                  _picked = value;
                  _setDay(value == null ? _Day.all : _Day.pick);
                },
              ),
            ),
            if (widget.canCreate) ...[
              const SizedBox(width: 10),
              Expanded(
                child: AppSelect<String>(
                  compact: true,
                  label: 'المستخدم',
                  value: _person,
                  options: [
                    const AppSelectOption(value: '', label: 'كل المستخدمين'),
                    for (final p in _people)
                      AppSelectOption(value: p.id, label: p.display),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _person = value ?? '';
                      _items = null;
                    });
                    _load();
                  },
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        if (_error != null)
          AppErrorPanel(error: _error, onRetry: _load)
        else if (_items == null)
          const AppSkeletonList(rows: 3)
        else if (rows.isEmpty)
          _Empty(date: _date)
        else
          for (final task in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _TaskCard(
                task: task,
                open: _expanded == task.id,
                onToggle: () => setState(
                  () => _expanded = _expanded == task.id ? null : task.id,
                ),
                onComplete: () => _run(
                  () => widget.repository.complete(task),
                  'تم تعليم المهمة منتهية',
                ),
                onReopen: () => _run(
                  () => widget.repository.reopen(task),
                  'أُعيد فتح المهمة',
                ),
                onEdit: () => _openForm(task),
                onDelete: () => _delete(task),
              ),
            ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _DayChips extends StatelessWidget {
  const _DayChips({required this.value, required this.onChanged});
  final _Day value;
  final ValueChanged<_Day> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    const chips = [
      (_Day.all, 'الكل'),
      (_Day.yesterday, 'أمس'),
      (_Day.today, 'اليوم'),
      (_Day.tomorrow, 'غدًا'),
    ];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: tokens.line),
      ),
      child: Row(
        children: [
          for (final (day, label) in chips)
            Expanded(
              child: Semantics(
                button: true,
                selected: value == day,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(day),
                  child: AnimatedContainer(
                    duration: AppMotion.duration(context, AppMotion.feedback),
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: value == day ? tokens.brand : Colors.transparent,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      label,
                      style: context.text.label.copyWith(
                        color: value == day ? Colors.white : tokens.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({this.date});
  final String? date;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tokens.line),
      ),
      child: Column(
        children: [
          Icon(LucideIcons.listTodo, size: 32, color: tokens.muted),
          const SizedBox(height: 8),
          Text('لا توجد مهام', style: context.text.section),
          const SizedBox(height: 4),
          Text(
            date == null
                ? 'لم تُضَف أي مهمة بعد'
                : 'لا مهام بتاريخ ${_dayLabel(date!)}',
            style: context.text.caption,
          ),
        ],
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.open,
    required this.onToggle,
    required this.onComplete,
    required this.onReopen,
    required this.onEdit,
    required this.onDelete,
  });

  final TaskItem task;
  final bool open;
  final VoidCallback onToggle;
  final VoidCallback onComplete;
  final VoidCallback onReopen;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final late = !task.completed && task.taskDate.compareTo(_isoDay(0)) < 0;
    final (tone, label) = task.completed
        ? (AppTone.success, 'منتهية')
        : late
        ? (AppTone.warning, 'متأخرة')
        : (AppTone.brand, 'مفتوحة');
    final accent = tone.foreground(tokens);
    return AnimatedContainer(
      duration: AppMotion.duration(context, AppMotion.expand),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.line),
        boxShadow: open
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .06),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          border: BorderDirectional(start: BorderSide(color: accent, width: 4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            task.description,
                            maxLines: open ? 3 : 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.body.copyWith(
                              fontWeight: FontWeight.w700,
                              color: task.completed ? tokens.muted : tokens.ink,
                              decoration: task.completed
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                        ),
                        AnimatedRotation(
                          turns: open ? .5 : 0,
                          duration: AppMotion.duration(
                            context,
                            AppMotion.expand,
                          ),
                          child: Icon(
                            LucideIcons.chevronDown,
                            size: 18,
                            color: tokens.muted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        AppTag(label, tone: tone),
                        const SizedBox(width: 8),
                        Icon(
                          LucideIcons.userRound,
                          size: 13,
                          color: tokens.muted,
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            task.assignee.display,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.caption,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Icon(
                          LucideIcons.calendarDays,
                          size: 13,
                          color: tokens.muted,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          _dayLabel(task.taskDate),
                          style: context.text.caption,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: AppMotion.duration(context, AppMotion.expand),
              curve: AppMotion.curve,
              alignment: Alignment.topCenter,
              child: open
                  ? _body(context)
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final tokens = context.tokens;
    final facts = [
      ('المكلَّف', task.assignee.display),
      ('المسؤول', task.responsible.display),
      ('تاريخ المهمة', _dayLabel(task.taskDate)),
      (
        'تاريخ الانتهاء',
        task.completed ? _moment(task.completedAt) : 'لم تنتهِ بعد',
      ),
      ('أنشأها', task.createdBy?.display ?? '—'),
      ('تاريخ الإنشاء', _moment(task.createdAt)),
    ];
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 14),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: tokens.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            task.description,
            style: context.text.body.copyWith(height: 1.7),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, value) in facts)
                FractionallySizedBox(
                  widthFactor: .48,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.sunken,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: context.text.caption),
                        const SizedBox(height: 2),
                        Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.label,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          if (task.canComplete || task.canEdit || task.canReopen) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (task.canComplete)
                  AppAddButton(
                    label: 'تم الانتهاء',
                    icon: LucideIcons.circleCheck,
                    onPressed: onComplete,
                  ),
                if (task.canEdit)
                  AppAddButton(
                    label: 'تعديل',
                    icon: LucideIcons.pencil,
                    secondary: true,
                    onPressed: onEdit,
                  ),
                if (task.canReopen)
                  AppAddButton(
                    label: 'إعادة فتح',
                    icon: LucideIcons.rotateCcw,
                    secondary: true,
                    onPressed: onReopen,
                  ),
                if (task.canEdit)
                  AppAddButton(
                    label: 'حذف',
                    icon: LucideIcons.trash2,
                    secondary: true,
                    onPressed: onDelete,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// New and edit share one sheet. No «المسؤول» field: the creator is responsible, shown on the
/// card once the task exists; an edit keeps whoever it already was.
class _TaskSheet extends StatefulWidget {
  const _TaskSheet({required this.repository, required this.people, this.task});
  final TasksRepository repository;
  final List<TaskUser> people;
  final TaskItem? task;

  @override
  State<_TaskSheet> createState() => _TaskSheetState();
}

class _TaskSheetState extends State<_TaskSheet> {
  late final _description = TextEditingController(
    text: widget.task?.description ?? '',
  );
  late String? _assignee = widget.task?.assignee.id;
  late String _date = widget.task?.taskDate ?? _isoDay(0);
  final _form = GlobalKey<FormState>();
  bool _busy = false;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false) ||
        _assignee == null ||
        _date.isEmpty) {
      showAppToast(
        context,
        'الوصف والمكلَّف والتاريخ حقول مطلوبة',
        tone: AppTone.danger,
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final task = widget.task;
      final saved = task == null
          ? await widget.repository.create(
              description: _description.text,
              assigneeId: _assignee!,
              responsibleId: null,
              taskDate: _date,
            )
          : await widget.repository.update(
              task,
              description: _description.text,
              assigneeId: _assignee!,
              responsibleId: null,
              taskDate: _date,
            );
      if (mounted) Navigator.pop(context, saved);
    } catch (error) {
      if (mounted) {
        setState(() => _busy = false);
        showAppToast(context, error.toString(), tone: AppTone.danger);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final people = [
      for (final p in widget.people)
        AppSelectOption(value: p.id, label: p.display),
    ];
    return AppSheetScaffold(
      title: widget.task == null ? 'مهمة جديدة' : 'تعديل المهمة',
      subtitle: widget.task == null ? 'يصل المكلَّفَ إشعارٌ بالمهمة' : null,
      closeEnabled: !_busy,
      footer: AppSheetActions(
        primaryLabel: widget.task == null ? 'إضافة' : 'حفظ',
        busy: _busy,
        onPrimary: _busy ? null : _save,
        secondaryLabel: 'تراجع',
        onSecondary: _busy ? null : () => Navigator.pop(context),
      ),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTextField(
              label: 'الوصف',
              controller: _description,
              required: true,
              autofocus: widget.task == null,
              minLines: 3,
              maxLines: 6,
              maxLength: 2000,
              validator: (v) => (v ?? '').trim().isEmpty ? 'الوصف مطلوب' : null,
            ),
            const SizedBox(height: 12),
            AppSelect<String>(
              label: 'المكلَّف *',
              value: _assignee,
              placeholder: 'اختر المكلَّف',
              searchable: true,
              options: people,
              onChanged: (v) => setState(() => _assignee = v),
            ),
            const SizedBox(height: 12),
            AppDateField(
              label: 'تاريخ المهمة',
              value: _date,
              required: true,
              onChanged: (v) => setState(() => _date = v),
            ),
          ],
        ),
      ),
    );
  }
}
