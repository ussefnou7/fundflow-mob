import 'package:flutter/material.dart';

class MonetizerLoader extends StatelessWidget {
  const MonetizerLoader({super.key});

  /// Shows a pending action in the surrounding color and respects reduced motion.
  @override
  Widget build(BuildContext context) {
    final color =
        IconTheme.of(context).color ?? Theme.of(context).colorScheme.primary;
    final indicator = Icon(
      Icons.refresh,
      size: 21,
      color: color,
      semanticLabel: 'جارٍ التحميل',
    );
    if (MediaQuery.disableAnimationsOf(context)) return indicator;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 550),
      child: indicator,
      builder: (context, turns, child) => RotationTransition(
        turns: AlwaysStoppedAnimation(turns),
        child: child,
      ),
    );
  }
}
