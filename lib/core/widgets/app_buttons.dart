import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_theme.dart';
import 'app_press_scale.dart';
import 'monetizer_loader.dart';

/// The one "add" button: «+ label». Filled for a screen or tab's main action;
/// [secondary] is the outlined form for adding a line inside a form.
class AppAddButton extends StatelessWidget {
  const AppAddButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.secondary = false,
    this.compact = false,
    this.icon = LucideIcons.plus,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool secondary;

  /// The smaller form that sits in a table header beside the title.
  final bool compact;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final iconWidget = Icon(icon, size: compact ? 16 : 17);
    final text = Text(label);
    final action = onPressed == null
        ? null
        : () {
            HapticFeedback.selectionClick();
            onPressed!();
          };
    return AppPressScale(
      enabled: action != null,
      child: secondary
          ? OutlinedButton.icon(
              onPressed: action,
              icon: iconWidget,
              label: text,
              style: OutlinedButton.styleFrom(
                foregroundColor: context.tokens.brand,
                backgroundColor: context.tokens.wash,
                side: BorderSide(
                  color: context.tokens.brand.withValues(alpha: .25),
                ),
              ),
            )
          : FilledButton.icon(
              onPressed: action,
              icon: iconWidget,
              label: text,
              style: compact
                  ? FilledButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      textStyle: Theme.of(
                        context,
                      ).textTheme.labelLarge?.copyWith(fontSize: 12.5),
                    )
                  : null,
            ),
    );
  }
}

/// The one button for saving or confirming. While [onPressed]'s future runs
/// it shows a spinner at the same width and ignores taps, so a money action
/// is never sent twice; success gives a light haptic. [danger] is for reject
/// and delete.
class AppPrimaryButton extends StatefulWidget {
  const AppPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.danger = false,
    this.expand = true,
  });

  final String label;
  final Future<void> Function()? onPressed;
  final IconData? icon;
  final bool danger;
  final bool expand;

  @override
  State<AppPrimaryButton> createState() => _AppPrimaryButtonState();
}

class _AppPrimaryButtonState extends State<AppPrimaryButton> {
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
    // While its own action runs the button stays in colour with the spinner,
    // even if the screen disables everything else meanwhile.
    final enabled = widget.onPressed != null || _busy;
    final color = widget.danger ? AppTokens.danger : context.tokens.brand;
    final child = Stack(
      alignment: Alignment.center,
      children: [
        // The label keeps its space while busy, so the button never resizes.
        Opacity(
          opacity: _busy ? 0 : 1,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 17),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        if (_busy)
          const SizedBox.square(dimension: 18, child: MonetizerLoader()),
      ],
    );
    final button = FilledButton(
      onPressed: enabled ? (_busy ? () {} : _run) : null,
      style: FilledButton.styleFrom(
        backgroundColor: color,
        minimumSize: Size(widget.expand ? double.infinity : 96, 48),
      ),
      child: Semantics(label: _busy ? 'جارٍ التنفيذ' : null, child: child),
    );
    return AppPressScale(enabled: enabled && !_busy, child: button);
  }
}

/// The one "edit" button: an outlined pencil, on a row or beside a title.
class AppEditButton extends StatelessWidget {
  const AppEditButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
    this.icon = LucideIcons.pencil,
  });

  final String tooltip;
  final VoidCallback? onPressed;
  final IconData icon;

  /// Tinted with the brand so it reads as a button, not an icon.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        foregroundColor: tokens.brand,
        backgroundColor: tokens.wash,
        disabledBackgroundColor: tokens.sunken,
        side: BorderSide(color: tokens.brand.withValues(alpha: .22)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      icon: Icon(icon, size: 17),
    );
  }
}
