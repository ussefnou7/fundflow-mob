import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Adds edge-back to app-level navigation that is not a Navigator route.
class AppEdgeBack extends StatefulWidget {
  const AppEdgeBack({
    super.key,
    required this.child,
    required this.onBack,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback onBack;
  final bool enabled;

  @override
  State<AppEdgeBack> createState() => _AppEdgeBackState();
}

class _AppEdgeBackState extends State<AppEdgeBack> {
  double _inwardDistance = 0;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Stack(
      children: [
        Positioned.fill(child: widget.child),
        if (widget.enabled)
          PositionedDirectional(
            key: const ValueKey('edge-back-target'),
            start: 0,
            top: 0,
            bottom: 0,
            width: 24,
            child: Semantics(
              label: 'رجوع',
              button: true,
              onTap: widget.onBack,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: (_) => _inwardDistance = 0,
                onHorizontalDragUpdate: (details) {
                  final inward = rtl ? -details.delta.dx : details.delta.dx;
                  _inwardDistance = math.max(0, _inwardDistance + inward);
                },
                onHorizontalDragEnd: (_) {
                  if (_inwardDistance < 52) return;
                  HapticFeedback.selectionClick();
                  widget.onBack();
                },
              ),
            ),
          ),
      ],
    );
  }
}
