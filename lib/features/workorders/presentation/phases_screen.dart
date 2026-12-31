import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_panel.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_toast.dart';
import '../data/work_orders_repository.dart';
import '../domain/work_order_models.dart';
import 'deliver_sheet.dart';
import 'phase_parts.dart';

final _phaseRequests = ValueNotifier<String?>(null);

/// Opens one phase's sheet over «المراحل» (from a notification, after the shell has
/// switched to the page).
void focusPhase(String phaseId) => _phaseRequests.value = phaseId;

/// «المراحل»: the open phases the signed-in user is responsible for, across every order,
/// nearest due day first. The responsible starts and delivers here; after a delivery the
/// phase reads only until the manager accepts or returns it. It never opens the order.
class PhasesScreen extends StatefulWidget {
  // Shows the viewer's phases from [repository].
  const PhasesScreen({super.key, required this.repository});

  final WorkOrdersRepository repository;

  // Creates the screen state.
  @override
  State<PhasesScreen> createState() => _PhasesScreenState();
}

class _PhasesScreenState extends State<PhasesScreen> {
  List<MyPhase>? _phases;
  Object? _error;
  bool _working = false;

  WorkOrdersRepository get _repository => widget.repository;

  // Loads the phases and listens for a phase a notification asks to open.
  @override
  void initState() {
    super.initState();
    _load();
    _phaseRequests.addListener(_takeRequest);
  }

  // Stops listening.
  @override
  void dispose() {
    _phaseRequests.removeListener(_takeRequest);
    super.dispose();
  }

  // Opens the phase a notification is about once the list has it.
  void _takeRequest() {
    final id = _phaseRequests.value;
    final phases = _phases;
    if (id == null || phases == null || !mounted) return;
    _phaseRequests.value = null;
    final target = phases.where((item) => item.phase.id == id).firstOrNull;
    if (target != null) _openDetail(target);
  }

  // Reads the phases; the shown list stays while it reloads.
  Future<void> _load() async {
    try {
      final phases = await _repository.myPhases();
      if (!mounted) return;
      setState(() {
        _phases = phases;
        _error = null;
      });
      _takeRequest();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  // Runs a step, then reloads and says what happened.
  Future<void> _step(Future<bool> Function() action, String done) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      final changed = await action();
      if (!changed || !mounted) return;
      showAppToast(context, done, tone: AppTone.success);
      await _load();
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  // Starts a phase; a refusal shows the server's reason.
  Future<bool> _start(WorkOrderPhase phase) async {
    try {
      await _repository.start(phase);
      return true;
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
      return false;
    }
  }

  // Starts [item]'s phase.
  void _startPhase(MyPhase item) =>
      _step(() => _start(item.phase), 'بدأت المرحلة');

  // Opens the delivery sheet of [item]'s phase.
  void _deliverPhase(MyPhase item) => _step(
    () => showDeliverSheet(context, repository: _repository, phase: item.phase),
    'سُلّمت المرحلة — بانتظار قبول المدير',
  );

  // Opens a phase's details in a sheet with the same actions as its row.
  Future<void> _openDetail(MyPhase item) => showAppSheet<void>(
    context,
    builder: (sheetContext) {
      // Closes the sheet before the action opens its own sheet.
      void close(void Function(MyPhase) then) {
        Navigator.pop(sheetContext);
        then(item);
      }

      final actions = _actions(
        item,
        onStart: () => close(_startPhase),
        onDeliver: () => close(_deliverPhase),
      );
      return AppSheetScaffold(
        title: item.phase.title,
        subtitle: '${item.workOrderNo} · ${item.workOrderTitle}',
        footer: actions.isEmpty
            ? null
            : Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: actions,
                ),
              ),
        child: _PhaseDetail(item: item, repository: _repository),
      );
    },
  );

  // Lays out the title card and the phase rows.
  @override
  Widget build(BuildContext context) {
    final phases = _phases;
    return AppScreen(
      title: 'المراحل',
      subtitle: phases == null
          ? null
          : '${phases.length} مراحل مفتوحة · الأقرب ميعادًا أولًا',
      onRefresh: _load,
      error: phases == null ? _error : null,
      body: [
        if (phases == null)
          const AppSkeletonList(rows: 4)
        else if (phases.isEmpty)
          const AppEmptyState(
            icon: LucideIcons.listChecks,
            title: 'لا توجد مراحل مفتوحة',
            message: 'تظهر هنا المراحل المسندة إليك حتى يقبلها مدير الأمر.',
          )
        else
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: appPanelDecoration(context.tokens),
            child: Column(
              children: [
                for (final (index, item) in phases.indexed)
                  _row(item, first: index == 0),
              ],
            ),
          ),
        const SizedBox(height: 24),
      ],
    );
  }

  // One phase: its order, name, due day and status, then the reason, delivery and action.
  Widget _row(MyPhase item, {required bool first}) {
    final tokens = context.tokens;
    final phase = item.phase;
    final actions = _actions(
      item,
      onStart: () => _startPhase(item),
      onDeliver: () => _deliverPhase(item),
    );
    return PhaseRowFrame(
      first: first,
      edge: phaseEdgeColor(context, phase.status),
      onTap: () => _openDetail(item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${item.workOrderNo} · ${item.workOrderTitle}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: tokens.muted,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      phase.title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: tokens.ink,
                      ),
                    ),
                    Text.rich(
                      TextSpan(
                        text:
                            'الميعاد ${workOrderDay(phase.plannedDue, year: false)}',
                        children: [
                          if (phase.overdue)
                            const TextSpan(
                              text: ' · متأخرة',
                              style: TextStyle(
                                color: AppTokens.danger,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: tokens.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              AppTag(phase.status.label, tone: phase.status.tone),
            ],
          ),
          ..._notes(item),
          ...actions,
        ],
      ),
    );
  }

  // The lines under a phase: the return reason, the last delivery and the waiting hint.
  List<Widget> _notes(MyPhase item) {
    final phase = item.phase;
    return [
      if (phase.returnReason != null &&
          phase.status == PhaseStatus.inProgress) ...[
        const SizedBox(height: 8),
        PhaseHint(
          'سبب الإعادة: ${phase.returnReason}',
          icon: LucideIcons.undo2,
          tone: AppTone.warning,
        ),
      ],
      if (phase.status == PhaseStatus.delivered) ...[
        const SizedBox(height: 8),
        PhaseDelivery(phase: phase, repository: _repository),
        const SizedBox(height: 6),
        const PhaseHint('بانتظار قبول مدير الأمر', icon: LucideIcons.lock),
      ],
    ];
  }

  // The buttons the phase offers now, or the hint that explains why it cannot start.
  List<Widget> _actions(
    MyPhase item, {
    required VoidCallback onStart,
    required VoidCallback onDeliver,
  }) {
    final phase = item.phase;
    switch (phase.status) {
      case PhaseStatus.notStarted:
        if (!item.previousPhasesAccepted) {
          return const [
            SizedBox(height: 8),
            PhaseHint('تبدأ بعد قبول المرحلة السابقة', icon: LucideIcons.lock),
          ];
        }
        return [
          const SizedBox(height: 8),
          PhaseActionButton(
            label: 'بدء',
            icon: LucideIcons.play,
            onPressed: _working ? null : onStart,
          ),
        ];
      case PhaseStatus.inProgress:
        return [
          const SizedBox(height: 8),
          PhaseActionButton(
            label: 'تسليم',
            icon: LucideIcons.send,
            primary: true,
            onPressed: _working ? null : onDeliver,
          ),
        ];
      case PhaseStatus.delivered:
      case PhaseStatus.accepted:
        return const [];
    }
  }
}

/// A phase's facts in its sheet: status, dates, the return reason and the last delivery.
class _PhaseDetail extends StatelessWidget {
  // Shows [item]; a delivered file opens through [repository].
  const _PhaseDetail({required this.item, required this.repository});

  final MyPhase item;
  final WorkOrdersRepository repository;

  // Lays out the facts grid and the lines under it.
  @override
  Widget build(BuildContext context) {
    final phase = item.phase;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          runSpacing: 10,
          children: [
            _Fact(
              'الحالة',
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: AppTag(phase.status.label, tone: phase.status.tone),
              ),
            ),
            _Fact(
              'الميعاد',
              text:
                  '${workOrderDay(phase.plannedDue)}${phase.overdue ? ' · متأخرة' : ''}',
              danger: phase.overdue,
            ),
            _Fact('البداية المخططة', text: workOrderDay(phase.plannedStart)),
            if (phase.startedAt != null)
              _Fact('بدأت', text: workOrderMoment(phase.startedAt)),
          ],
        ),
        if (phase.returnReason != null) ...[
          const SizedBox(height: AppSpace.sm),
          PhaseHint(
            'سبب الإعادة: ${phase.returnReason}',
            icon: LucideIcons.undo2,
            tone: AppTone.warning,
          ),
        ],
        if (phase.deliveredAt != null) ...[
          const SizedBox(height: AppSpace.sm),
          PhaseDelivery(phase: phase, repository: repository),
        ],
      ],
    );
  }
}

/// One labelled fact in the phase sheet, half the sheet wide.
class _Fact extends StatelessWidget {
  // Shows [label] over [text] or [child].
  const _Fact(this.label, {this.text, this.child, this.danger = false});

  final String label;
  final String? text;
  final Widget? child;
  final bool danger;

  // Lays out the label and value in half the width.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return FractionallySizedBox(
      widthFactor: .5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: tokens.muted,
            ),
          ),
          child ??
              Text(
                text ?? '—',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: danger ? AppTokens.danger : tokens.ink,
                ),
              ),
        ],
      ),
    );
  }
}
