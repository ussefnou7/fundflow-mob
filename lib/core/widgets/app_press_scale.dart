import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Adds a restrained press depth without replacing the platform button's
/// ripple, focus handling or accessibility semantics.
class AppPressScale extends StatefulWidget {
  const AppPressScale({
    super.key,
    required this.child,
    this.enabled = true,
    this.scale = .985,
  });

  final Widget child;
  final bool enabled;
  final double scale;

  @override
  State<AppPressScale> createState() => _AppPressScaleState();
}

class _AppPressScaleState extends State<AppPressScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (!widget.enabled || value == _pressed) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _setPressed(true),
    onPointerUp: (_) => _setPressed(false),
    onPointerCancel: (_) => _setPressed(false),
    child: AnimatedScale(
      scale: _pressed ? widget.scale : 1,
      duration: AppMotion.duration(context, const Duration(milliseconds: 90)),
      curve: AppMotion.curve,
      child: widget.child,
    ),
  );
}
