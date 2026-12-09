import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_text.dart';
import '../theme/app_theme.dart';
import 'app_buttons.dart';
import 'app_press_scale.dart';
import 'monetizer_loader.dart';
import 'app_table.dart';

/// "Waiting on your decision": a highlighted panel with what is pending and
/// the two answers. The approve button shows its own progress and cannot be
/// pressed twice; reject is outlined in red. Used wherever an approval
/// workflow asks the current user to decide.
class AppDecisionPanel extends StatelessWidget {
  const AppDecisionPanel({
    super.key,
    required this.title,
    required this.approveLabel,
    required this.onApprove,
    this.onReject,
    this.rejectLabel = 'رفض',
    this.message,
    this.count,
    this.enabled = true,
  });

  final String title;
  final String? message;

  /// How many things wait inside this decision (items, lines…).
  final int? count;
  final String approveLabel;
  final String rejectLabel;
  final Future<void> Function() onApprove;

  /// Null when this step can only be approved.
  final Future<void> Function()? onReject;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.sm),
      decoration: BoxDecoration(
        color: AppTokens.warningTint,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppTokens.warning.withValues(alpha: .35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppDecisionHeader(title: title, message: message, count: count),
          const SizedBox(height: AppSpace.sm),
          Row(
            children: [
              if (onReject != null) ...[
                Expanded(
                  child: _RejectButton(
                    label: rejectLabel,
                    onPressed: enabled ? onReject : null,
                  ),
                ),
                const SizedBox(width: AppSpace.xs),
              ],
              Expanded(
                flex: 2,
                child: AppPrimaryButton(
                  label: approveLabel,
                  icon: LucideIcons.check,
                  onPressed: enabled ? onApprove : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The "waiting on you" heading: clock, title, optional count and line.
/// [AppDecisionPanel] starts with it; a sheet whose answers sit in its footer
/// shows it alone, inside [AppDecisionBanner].
class AppDecisionHeader extends StatelessWidget {
  const AppDecisionHeader({
    super.key,
    required this.title,
    this.message,
    this.count,
  });

  final String title;
  final String? message;
  final int? count;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: AppTokens.warning.withValues(alpha: .16),
              borderRadius: BorderRadius.circular(AppRadius.sm + 2),
            ),
            child: const Icon(
              LucideIcons.clock,
              size: 17,
              color: AppTokens.warning,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: context.text.section.copyWith(fontSize: 14),
            ),
          ),
          if (count != null && count! > 0)
            AppTag('$count', tone: AppTone.warning),
        ],
      ),
      if (message != null) ...[
        const SizedBox(height: 6),
        Text(
          message!,
          style: context.text.caption.copyWith(color: context.tokens.ink),
        ),
      ],
    ],
  );
}

/// The decision heading on its own warm background, for a sheet whose
/// approve / reject live in its footer.
class AppDecisionBanner extends StatelessWidget {
  const AppDecisionBanner({super.key, required this.title, this.message});

  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpace.sm),
    decoration: BoxDecoration(
      color: AppTokens.warningTint,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      border: Border.all(color: AppTokens.warning.withValues(alpha: .35)),
    ),
    child: AppDecisionHeader(title: title, message: message),
  );
}

class _RejectButton extends StatefulWidget {
  const _RejectButton({required this.label, required this.onPressed});

  final String label;
  final Future<void> Function()? onPressed;

  @override
  State<_RejectButton> createState() => _RejectButtonState();
}

class _RejectButtonState extends State<_RejectButton> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy) return;
    HapticFeedback.selectionClick();
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null || _busy;
    return AppPressScale(
      enabled: enabled && !_busy,
      child: OutlinedButton(
        onPressed: enabled ? (_busy ? () {} : _run) : null,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppTokens.danger,
          backgroundColor: Colors.white,
          minimumSize: const Size(0, 48),
          side: BorderSide(
            color: AppTokens.danger.withValues(alpha: enabled ? .45 : .2),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
        ),
        child: _busy
            ? const SizedBox.square(dimension: 18, child: MonetizerLoader())
            : Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}

/// Approve / reject for one row of a table: two tinted round buttons big
/// enough to hit with a thumb.
class AppRowDecision extends StatelessWidget {
  const AppRowDecision({
    super.key,
    required this.onApprove,
    required this.onReject,
    this.enabled = true,
  });

  final VoidCallback onApprove;
  final VoidCallback onReject;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    mainAxisSize: MainAxisSize.min,
    children: [
      _RoundDecision(
        tooltip: 'اعتماد',
        icon: LucideIcons.check,
        tone: AppTone.success,
        onTap: enabled ? onApprove : null,
      ),
      const SizedBox(width: 6),
      _RoundDecision(
        tooltip: 'رفض',
        icon: LucideIcons.x,
        tone: AppTone.danger,
        onTap: enabled ? onReject : null,
      ),
    ],
  );
}

class _RoundDecision extends StatelessWidget {
  const _RoundDecision({
    required this.tooltip,
    required this.icon,
    required this.tone,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final AppTone tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Tooltip(
      message: tooltip,
      child: AppPressScale(
        enabled: onTap != null,
        scale: .92,
        child: Material(
          color: tone.background(tokens),
          shape: CircleBorder(
            side: BorderSide(
              color: tone.foreground(tokens).withValues(alpha: .25),
            ),
          ),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap == null
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    onTap!();
                  },
            child: SizedBox(
              width: 36,
              height: 36,
              child: Icon(
                icon,
                size: 17,
                color: onTap == null ? tokens.faint : tone.foreground(tokens),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A secondary action on a record (edit, record a measurement, add a line).
class AppTool {
  const AppTool({
    required this.label,
    required this.icon,
    required this.onTap,
    this.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final Key? key;
}

/// A record's secondary actions as even tiles, two per row, so a card with
/// many actions still reads as one tidy block.
class AppToolbar extends StatelessWidget {
  const AppToolbar({super.key, required this.tools});

  final List<AppTool> tools;

  @override
  Widget build(BuildContext context) {
    final rows = <List<AppTool>>[
      for (var i = 0; i < tools.length; i += 2)
        tools.sublist(i, (i + 2).clamp(0, tools.length)),
    ];
    return Column(
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) const SizedBox(height: AppSpace.xs),
          Row(
            children: [
              for (var i = 0; i < rows[r].length; i++) ...[
                if (i > 0) const SizedBox(width: AppSpace.xs),
                Expanded(child: _ToolTile(tool: rows[r][i])),
              ],
              // A lone last tool keeps half the width, like its neighbours.
              if (rows[r].length == 1 && tools.length > 1) ...[
                const SizedBox(width: AppSpace.xs),
                const Expanded(child: SizedBox.shrink()),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({required this.tool});

  final AppTool tool;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final enabled = tool.onTap != null;
    return AppPressScale(
      enabled: enabled,
      child: OutlinedButton.icon(
        key: tool.key,
        onPressed: enabled
            ? () {
                HapticFeedback.selectionClick();
                tool.onTap!();
              }
            : null,
        icon: Icon(tool.icon, size: 17),
        label: Text(tool.label, maxLines: 1, overflow: TextOverflow.ellipsis),
        style: OutlinedButton.styleFrom(
          foregroundColor: tokens.brand,
          backgroundColor: tokens.wash,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          side: BorderSide(color: tokens.brand.withValues(alpha: .22)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          textStyle: context.text.label.copyWith(fontSize: 13),
        ),
      ),
    );
  }
}
