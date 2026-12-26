import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/app_error_text.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_sheet.dart';
import '../domain/workflow_models.dart';
import 'workflow_panel.dart';

/// One line on a document page saying where its approval stands. Tapping it
/// opens the steps and the decision log.
class DocumentApprovalTile extends StatelessWidget {
  const DocumentApprovalTile({
    super.key,
    required this.state,
    this.error,
    this.onRetry,
  });

  /// Null while loading, or when loading failed with [error].
  final WorkflowState? state;
  final Object? error;
  final VoidCallback? onRetry;

  /// Opens the full trail in a sheet; the decision itself stays on the page.
  void _openTrail(BuildContext context, WorkflowState state) {
    showAppSheet<void>(
      context,
      builder: (_) => AppSheetScaffold(
        title: 'مسار الموافقة',
        subtitle: state.currentStep,
        child: WorkflowTrail(state: state),
      ),
    );
  }

  /// Shows loading, a retry, or the standing with its current step.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final state = this.state;
    final failed = state == null && error != null;
    final title = failed
        ? 'تعذّر تحميل مسار الموافقة'
        : state == null
        ? 'مسار الموافقة'
        : _standing(state);
    final note = failed
        ? '${appErrorText(error)} اضغط لإعادة المحاولة'
        : state == null
        ? 'جارٍ التحميل…'
        : _currentStepNote(state);
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(color: tokens.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: failed
            ? onRetry
            : state == null
            ? null
            : () => _openTrail(context, state),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            children: [
              Icon(
                failed ? LucideIcons.refreshCw : LucideIcons.route,
                size: 20,
                color: failed ? AppTokens.danger : tokens.brand,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: context.text.section.copyWith(fontSize: 13.5),
                    ),
                    if (note.isNotEmpty)
                      Text(note, style: context.text.caption),
                  ],
                ),
              ),
              if (!failed && state != null)
                Icon(LucideIcons.chevronLeft, size: 18, color: tokens.muted),
            ],
          ),
        ),
      ),
    );
  }

  /// Says it is the reader's turn before it says anything else.
  String _standing(WorkflowState state) {
    if (state.actions.any((action) => action.code == 'APPROVE')) {
      return 'بانتظار قرارك';
    }
    return switch (state.status) {
      'PENDING' => 'بانتظار الموافقة',
      'APPROVED' => 'تمت الموافقة',
      'COMPLETED' => 'اكتملت الموافقة',
      'REJECTED' => 'رُفض المستند',
      'WITHDRAWN' => 'سُحب من الموافقة',
      _ => 'مسار الموافقة',
    };
  }

  /// «الخطوة 2 من 3: اعتماد المدير المالي», or the last decision once closed.
  String _currentStepNote(WorkflowState state) {
    final position = state.steps.indexWhere((step) => step.status == 'CURRENT');
    if (position >= 0) {
      return 'الخطوة ${position + 1} من ${state.steps.length}: '
          '${state.steps[position].name}';
    }
    final last = state.history.lastOrNull;
    return last == null ? '' : 'آخر قرار: ${last.actor.name}';
  }
}

/// The page's fixed answers: approve and reject together, or the single other
/// action the server allows. Renders nothing when there is nothing to do.
class DocumentApprovalActions extends StatelessWidget {
  const DocumentApprovalActions({
    super.key,
    required this.actions,
    required this.busy,
    required this.onAction,
  });

  final List<WorkflowAction> actions;
  final bool busy;
  final ValueChanged<WorkflowAction> onAction;

  /// The approve action is primary whenever the server offers it.
  static WorkflowAction? primaryOf(List<WorkflowAction> actions) =>
      actions.where((action) => action.code == 'APPROVE').firstOrNull ??
      actions.firstOrNull;

  /// The action beside the primary: reject next to approve, else the next one.
  static WorkflowAction? secondaryOf(List<WorkflowAction> actions) {
    final primary = primaryOf(actions);
    final rest = actions.where((action) => action != primary);
    return rest.where((action) => action.code == 'REJECT').firstOrNull ??
        rest.firstOrNull;
  }

  /// Hands both actions to the shared sheet buttons.
  @override
  Widget build(BuildContext context) {
    final primary = primaryOf(actions);
    if (primary == null) return const SizedBox.shrink();
    final secondary = secondaryOf(actions);
    return AppSheetActions(
      primaryLabel: workflowActionLabel(primary),
      primaryIcon: switch (primary.code) {
        'WITHDRAW' => LucideIcons.undo2,
        'COMPLETE' => LucideIcons.checkCheck,
        _ => LucideIcons.check,
      },
      busy: busy,
      busyLabel: 'جارٍ التنفيذ…',
      destructive: primary.code == 'REJECT',
      onPrimary: () => onAction(primary),
      secondaryLabel: secondary == null ? null : workflowActionLabel(secondary),
      secondaryDestructive: secondary?.code == 'REJECT',
      onSecondary: secondary == null ? null : () => onAction(secondary),
    );
  }
}
