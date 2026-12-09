import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../interaction/app_feedback.dart';
import '../network/app_error_text.dart';
import '../theme/app_text.dart';
import '../theme/app_theme.dart';

OverlayEntry? _current;

/// The one confirmation / error message: drops from the top in its tone with
/// an icon, a matching haptic, and leaves by itself. Tap to dismiss early.
/// A new toast replaces the one on screen.
void showAppToast(
  BuildContext context,
  String message, {
  AppTone tone = AppTone.success,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  switch (tone) {
    case AppTone.danger:
      AppFeedback.error();
    case AppTone.success:
      AppFeedback.success();
    default:
      break;
  }
  _current?.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Toast(
      message: message,
      tone: tone,
      onDone: () {
        if (_current == entry) _current = null;
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _current = entry;
  overlay.insert(entry);
}

/// A failure as a red toast, in words the user can read.
void showAppErrorToast(BuildContext context, Object? error) =>
    showAppToast(context, appErrorText(error), tone: AppTone.danger);

class _Toast extends StatefulWidget {
  const _Toast({
    required this.message,
    required this.tone,
    required this.onDone,
  });

  final String message;
  final AppTone tone;
  final VoidCallback onDone;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  // One controller for the whole life (in, hold, out) so nothing is left
  // pending once the toast is gone.
  late final AnimationController _life =
      AnimationController(
        vsync: this,
        duration: Duration(
          milliseconds: widget.tone == AppTone.danger ? 4200 : 2800,
        ),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) widget.onDone();
      });

  @override
  void initState() {
    super.initState();
    _life.forward();
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  void _dismiss() {
    if (_life.value < .92) _life.value = .92;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final still = MediaQuery.disableAnimationsOf(context);
    final icon = switch (widget.tone) {
      AppTone.success => LucideIcons.circleCheck,
      AppTone.danger => LucideIcons.circleAlert,
      AppTone.warning => LucideIcons.triangleAlert,
      _ => LucideIcons.info,
    };
    final color = widget.tone.foreground(tokens);
    return Positioned(
      top: MediaQuery.paddingOf(context).top + 10,
      left: AppSpace.md,
      right: AppSpace.md,
      child: AnimatedBuilder(
        animation: _life,
        builder: (context, child) {
          final t = _life.value;
          // In over the first 8%, out over the last 8%.
          final shown = still
              ? 1.0
              : t < .08
              ? Curves.easeOutCubic.transform(t / .08)
              : t > .92
              ? 1 - Curves.easeInCubic.transform((t - .92) / .08)
              : 1.0;
          return Opacity(
            opacity: shown,
            child: Transform.translate(
              offset: Offset(0, -16 * (1 - shown)),
              child: child,
            ),
          );
        },
        child: Semantics(
          liveRegion: true,
          child: Material(
            color: Colors.white,
            elevation: 8,
            shadowColor: tokens.brandStrong.withValues(alpha: .22),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              side: BorderSide(color: color.withValues(alpha: .28)),
            ),
            child: InkWell(
              onTap: _dismiss,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: widget.tone.background(tokens),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 17, color: color),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.message,
                        style: context.text.body.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
