import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/currency/company_currencies.dart';
import '../../../core/format/app_value.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_hero.dart';
import '../../../core/widgets/app_panel.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_toast.dart';
import '../data/work_orders_repository.dart';
import '../domain/work_order_models.dart';
import 'deliver_sheet.dart';
import 'phase_parts.dart';
import 'work_order_sheets.dart';

/// The page of one order, inside «أوامر العمل»: the progress panel, the contract's
/// collection for readers of contracts, then the phases in running order with what the
/// viewer may do to each. Reordering and deleting phases stay on the web.
class WorkOrderDetailPage extends StatefulWidget {
  // [onBack] returns to the list (the phone's back button or the edge swipe).
  const WorkOrderDetailPage({
    super.key,
    required this.repository,
    required this.orderId,
    required this.canChangeManager,
    required this.onBack,
    this.viewerId,
  });

  final WorkOrdersRepository repository;
  final String orderId;

  /// WORK_ORDER_MANAGE: the edit form lets the manager change.
  final bool canChangeManager;

  /// The signed-in user, who may start and deliver the phases they are responsible for.
  final String? viewerId;
  final VoidCallback onBack;

  // Creates the page state.
  @override
  State<WorkOrderDetailPage> createState() => _WorkOrderDetailPageState();
}

class _WorkOrderDetailPageState extends State<WorkOrderDetailPage> {
  WorkOrder? _order;
  Object? _error;
  bool _working = false;

  WorkOrdersRepository get _repository => widget.repository;

  // Loads the order.
  @override
  void initState() {
    super.initState();
    _load();
  }

  // Reads the order with its phases; the shown order stays while it reloads.
  Future<void> _load() async {
    try {
      final order = await _repository.order(widget.orderId);
      if (mounted) {
        setState(() {
          _order = order;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  // Runs one phase step, then reloads and says what happened; a refusal shows its reason.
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

  // Starts a phase the viewer is responsible for.
  Future<bool> _start(WorkOrderPhase phase) async {
    try {
      await _repository.start(phase);
      return true;
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
      return false;
    }
  }

  // Opens the edit form of the order's header.
  Future<void> _editOrder(WorkOrder order) async {
    final saved = await showWorkOrderForm(
      context,
      repository: _repository,
      canChangeManager: widget.canChangeManager,
      order: order,
    );
    if (saved == null || !mounted) return;
    showAppToast(context, 'حُفظ أمر العمل');
    await _load();
  }

  // Opens the new-phase form and reloads once the phase is saved.
  Future<void> _addPhase(WorkOrder order) async {
    final saved = await showPhaseForm(
      context,
      repository: _repository,
      order: order,
    );
    if (!saved || !mounted) return;
    showAppToast(context, 'أُضيفت المرحلة');
    await _load();
  }

  // Lays out the page, a skeleton on the first load, or the reason it could not load.
  @override
  Widget build(BuildContext context) {
    final order = _order;
    if (order == null) {
      return AppScreen(
        title: 'أمر العمل',
        onBack: widget.onBack,
        onRefresh: _load,
        error: _error,
        body: const [AppSkeletonList(rows: 4, showHero: true)],
      );
    }
    final accepted = order.acceptedCount;
    final total = order.phases.length;
    return AppScreen(
      title: order.title,
      subtitle: order.documentNo,
      onBack: widget.onBack,
      onRefresh: _load,
      actions: [
        if (order.canManage)
          AppEditButton(
            tooltip: 'تعديل أمر العمل',
            onPressed: () => _editOrder(order),
          ),
      ],
      hero: AppHero(
        label: 'التقدم',
        status: order.status.label,
        statusTone: order.status.tone,
        value: AppValue.count(accepted, unit: 'من $total مراحل مقبولة'),
        progress: AppProgress(total == 0 ? 0 : accepted / total),
        caption: 'مدير الأمر: ${order.manager.display}',
        metrics: [
          AppMetric(
            'البدء',
            AppValue.text(workOrderDay(order.startDate, year: false)),
          ),
          AppMetric(
            'التسليم',
            AppValue.text(workOrderDay(order.dueDate, year: false)),
            needsAttention: order.phases.any((phase) => phase.overdue),
          ),
        ],
      ),
      body: [
        if (order.money != null) ...[
          _ContractPanel(money: order.money!, centerName: order.centerName),
          const SizedBox(height: AppSpace.sm),
        ] else if (order.centerName != null) ...[
          PhaseHint(order.centerName!, icon: LucideIcons.building2),
          const SizedBox(height: AppSpace.sm),
        ],
        AppTableHeader(
          title: 'المراحل',
          count: total,
          addLabel: order.canManage ? 'مرحلة' : null,
          onAdd: order.canManage ? () => _addPhase(order) : null,
        ),
        const SizedBox(height: AppSpace.xs),
        if (total == 0)
          const AppEmptyState(
            icon: LucideIcons.listChecks,
            title: 'لا توجد مراحل بعد',
            message: 'أضف أول مرحلة.',
          )
        else
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: appPanelDecoration(context.tokens),
            child: Column(
              children: [
                for (final (index, phase) in order.phases.indexed)
                  _phaseRow(order, index, phase),
              ],
            ),
          ),
        const SizedBox(height: 24),
      ],
    );
  }

  // One phase: its step, name, responsible and dates, status, then the delivery and actions.
  Widget _phaseRow(WorkOrder order, int index, WorkOrderPhase phase) {
    final tokens = context.tokens;
    final previous = index == 0 ? null : order.phases[index - 1];
    final waitsForPrevious =
        previous != null && previous.status != PhaseStatus.accepted;
    final next = index + 1 < order.phases.length
        ? order.phases[index + 1]
        : null;
    final responsibleIsMe =
        widget.viewerId != null && phase.responsible?.id == widget.viewerId;
    final mayWork = responsibleIsMe || order.canManage;
    final editable = order.canManage && phase.status != PhaseStatus.accepted;
    final dates =
        '${workOrderDay(phase.plannedStart, year: false)} إلى ${workOrderDay(phase.plannedDue, year: false)}';
    return PhaseRowFrame(
      first: index == 0,
      edge: phaseEdgeColor(context, phase.status),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PhaseStep(
                number: index + 1,
                accepted: phase.status == PhaseStatus.accepted,
              ),
              const SizedBox(width: 10),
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
                    Text(
                      '${phase.responsible?.display ?? 'بدون مسؤول'} · $dates',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: tokens.muted,
                      ),
                    ),
                    if (phase.overdue)
                      const Text(
                        'متأخرة',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTokens.danger,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              AppTag(phase.status.label, tone: phase.status.tone),
              if (editable)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 6),
                  child: AppEditButton(
                    tooltip: 'تعديل المرحلة',
                    onPressed: () async {
                      final saved = await showPhaseForm(
                        context,
                        repository: _repository,
                        order: order,
                        phase: phase,
                      );
                      if (saved && mounted) {
                        showAppToast(context, 'حُفظت المرحلة');
                        await _load();
                      }
                    },
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 36, top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (phase.returnReason != null &&
                    phase.status == PhaseStatus.inProgress) ...[
                  PhaseHint(
                    'سبب الإعادة: ${phase.returnReason}',
                    icon: LucideIcons.undo2,
                    tone: AppTone.warning,
                  ),
                  const SizedBox(height: 6),
                ],
                PhaseDelivery(phase: phase, repository: _repository),
                if (phase.status == PhaseStatus.accepted &&
                    phase.acceptedBy != null) ...[
                  const SizedBox(height: 6),
                  PhaseHint(
                    'قبلها ${phase.acceptedBy!.display} — ${workOrderMoment(phase.acceptedAt)}',
                    icon: LucideIcons.circleCheck,
                    tone: AppTone.success,
                  ),
                ],
                ..._phaseActions(
                  order: order,
                  phase: phase,
                  next: next,
                  mayWork: mayWork,
                  waitingFor: waitsForPrevious ? previous : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // The buttons a phase offers this viewer, or the hint that explains why it cannot start.
  List<Widget> _phaseActions({
    required WorkOrder order,
    required WorkOrderPhase phase,
    required WorkOrderPhase? next,
    required bool mayWork,
    required WorkOrderPhase? waitingFor,
  }) {
    switch (phase.status) {
      case PhaseStatus.notStarted:
        if (waitingFor != null) {
          return [
            PhaseHint(
              'تبدأ بعد قبول «${waitingFor.title}»',
              icon: LucideIcons.lock,
            ),
          ];
        }
        if (!mayWork) return const [];
        if (phase.responsible == null) {
          return [
            const PhaseHint(
              'أسند المرحلة لمسؤول أولًا',
              icon: LucideIcons.userRound,
            ),
          ];
        }
        return [
          const SizedBox(height: 4),
          PhaseActionButton(
            label: 'بدء',
            icon: LucideIcons.play,
            onPressed: _working
                ? null
                : () => _step(() => _start(phase), 'بدأت المرحلة'),
          ),
        ];
      case PhaseStatus.inProgress:
        if (!mayWork) return const [];
        return [
          const SizedBox(height: 4),
          PhaseActionButton(
            label: 'تسليم',
            icon: LucideIcons.send,
            primary: true,
            onPressed: _working
                ? null
                : () => _step(
                    () => showDeliverSheet(
                      context,
                      repository: _repository,
                      phase: phase,
                    ),
                    'سُلّمت المرحلة — بانتظار قبول المدير',
                  ),
          ),
        ];
      case PhaseStatus.delivered:
        if (!order.canManage) {
          return [
            const SizedBox(height: 6),
            const PhaseHint('بانتظار قبول مدير الأمر', icon: LucideIcons.lock),
          ];
        }
        return [
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: PhaseActionButton(
                  label: 'قبول',
                  icon: LucideIcons.circleCheck,
                  primary: true,
                  onPressed: _working
                      ? null
                      : () => _step(
                          () => confirmAcceptPhase(
                            context,
                            repository: _repository,
                            phase: phase,
                            nextPhase: next,
                          ),
                          'قُبلت المرحلة',
                        ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: PhaseActionButton(
                  label: 'إعادة للتعديل',
                  icon: LucideIcons.undo2,
                  onPressed: _working
                      ? null
                      : () => _step(
                          () => showReturnPhaseSheet(
                            context,
                            repository: _repository,
                            phase: phase,
                          ),
                          'أُعيدت المرحلة للتعديل',
                        ),
                ),
              ),
            ],
          ),
        ];
      case PhaseStatus.accepted:
        return const [];
    }
  }
}

/// The order's fixed-price contract: its total, advance and what is collected, and the
/// «لم يُحصَّل المقدم» warning that never stops the work.
class _ContractPanel extends StatelessWidget {
  // Shows [money]; [centerName] is the order's project centre.
  const _ContractPanel({required this.money, required this.centerName});

  final WorkOrderMoney money;
  final String? centerName;

  // Lays out the header line, the three figures and the warning.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final currency = CompanyCurrencyScope.labelOf(context);
    AppValue contractAmount(String amount) =>
        AppValue.money(amount, currency: currency, dropZeroDecimals: true);
    return Container(
      decoration: appPanelDecoration(tokens),
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'العقد ${money.contractNo} · سعر ثابت',
                    style: context.text.label.copyWith(fontSize: 12),
                  ),
                ),
                if (centerName != null)
                  Flexible(
                    child: Text(
                      centerName!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.caption,
                    ),
                  ),
              ],
            ),
          ),
          AppMetricsGrid(
            metrics: [
              AppMetric('قيمة العقد', contractAmount(money.contractTotal)),
              AppMetric('المقدم', contractAmount(money.advance)),
              AppMetric(
                'المحصَّل',
                contractAmount(money.settled),
                needsAttention: money.advanceOutstanding,
              ),
            ],
          ),
          if (money.advanceOutstanding)
            const Padding(
              padding: EdgeInsets.fromLTRB(AppSpace.sm, 0, AppSpace.sm, 8),
              child: AppNotice(
                message: 'لم يُحصَّل المقدم — العمل غير متوقف',
                icon: LucideIcons.triangleAlert,
                tone: AppTone.warning,
              ),
            ),
        ],
      ),
    );
  }
}
