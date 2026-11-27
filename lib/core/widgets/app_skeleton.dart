import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A lightweight loading placeholder that mirrors the app's card-based lists.
/// It deliberately uses no third-party shimmer dependency and respects the
/// platform's reduced-motion setting.
class AppSkeletonList extends StatefulWidget {
  const AppSkeletonList({super.key, this.rows = 3, this.showHero = false});

  final int rows;
  final bool showHero;

  @override
  State<AppSkeletonList> createState() => _AppSkeletonListState();
}

class _AppSkeletonListState extends State<AppSkeletonList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showHero) ...[
          const _SkeletonCard(hero: true),
          const SizedBox(height: AppSpace.sm),
        ],
        for (var i = 0; i < widget.rows; i++) ...[
          const _SkeletonCard(),
          if (i != widget.rows - 1) const SizedBox(height: AppSpace.sm),
        ],
      ],
    );
    if (MediaQuery.disableAnimationsOf(context)) return content;
    return AnimatedBuilder(
      animation: _controller,
      child: content,
      builder: (context, child) =>
          Opacity(opacity: .58 + (_controller.value * .34), child: child),
    );
  }
}

class _SkeletonCard extends StatelessWidget {
  const _SkeletonCard({this.hero = false});

  final bool hero;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final base = tokens.line.withValues(alpha: .9);
    return Container(
      height: hero ? 142 : 92,
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: tokens.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Container(
                width: hero ? 44 : 38,
                height: hero ? 44 : 38,
                decoration: BoxDecoration(
                  color: base,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SkeletonLine(width: hero ? 150 : 180, color: base),
                    const SizedBox(height: AppSpace.xs),
                    _SkeletonLine(width: hero ? 95 : 125, color: base),
                  ],
                ),
              ),
            ],
          ),
          if (hero) ...[
            const SizedBox(height: AppSpace.lg),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: _SkeletonLine(width: 170, height: 24, color: base),
            ),
          ],
        ],
      ),
    );
  }
}

class _SkeletonLine extends StatelessWidget {
  const _SkeletonLine({
    required this.width,
    required this.color,
    this.height = 11,
  });

  final double width;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(height / 2),
    ),
  );
}
