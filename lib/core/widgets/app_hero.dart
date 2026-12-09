import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../format/app_value.dart';
import '../theme/app_text.dart';
import '../theme/app_theme.dart';
import 'app_value_text.dart';

/// A small figure under the hero's main value.
class AppMetric {
  const AppMetric(
    this.label,
    this.value, {
    this.icon,
    this.tone = AppTone.neutral,
    this.note,
    this.onTap,
  });

  final String label;
  final AppValue value;
  final IconData? icon;
  final AppTone tone;

  /// A short line under the figure ("5 عهدة نشطة").
  final String? note;

  /// Opens the screen behind this figure.
  final VoidCallback? onTap;
}

/// A progress bar inside the hero (completion, spent of budget…).
class AppProgress {
  const AppProgress(this.value, {this.label});

  /// 0–1; values outside are clamped.
  final double value;
  final String? label;
}

/// The one hero card: the brand gradient with a label, one main figure of
/// any [AppValue] kind, and optional status, metrics, progress and trailing
/// control. Every screen's top summary is built from this.
class AppHero extends StatefulWidget {
  const AppHero({
    super.key,
    required this.label,
    this.value,
    this.extraValues = const [],
    this.onValueTap,
    this.icon,
    this.header,
    this.caption,
    this.status,
    this.metrics = const [],
    this.progress,
    this.trailing,
    this.concealable = false,
    this.animate = true,
    this.onTap,
  });

  final String label;

  /// The main figure; null when the card only carries metrics.
  final AppValue? value;

  /// More figures of the same kind under the main one, smaller (the same
  /// balance in other currencies).
  final List<AppValue> extraValues;

  /// Opens the screen behind the main figure.
  final VoidCallback? onValueTap;
  final IconData? icon;

  /// A row above the label, such as [AppHeroSelector] for switching the
  /// account the figures belong to.
  final Widget? header;

  /// A line under the main figure (as of a date, an account name…).
  final String? caption;

  /// A short status word shown at the end of the label row.
  final String? status;
  final List<AppMetric> metrics;
  final AppProgress? progress;

  /// A control at the end of the label row, such as switching the account.
  final Widget? trailing;

  /// Shows an eye that hides every figure when the phone is shown to others.
  final bool concealable;
  final bool animate;
  final VoidCallback? onTap;

  @override
  State<AppHero> createState() => _AppHeroState();
}

class _AppHeroState extends State<AppHero> {
  bool _hidden = false;

  static const _soft = Color(0xB8FFFFFF);

  Widget _tappable(VoidCallback? onTap, Widget child) => onTap == null
      ? child
      : Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: SizedBox(width: double.infinity, child: child),
          ),
        );

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final progress = widget.progress;
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.header != null) ...[
            widget.header!,
            const SizedBox(height: 10),
          ],
          SizedBox(
            height: 36,
            child: Row(
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, size: 18, color: _soft),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.label.copyWith(color: _soft),
                  ),
                ),
                if (widget.status != null) ...[
                  _HeroChip(label: widget.status!),
                  const SizedBox(width: 6),
                ],
                if (widget.trailing != null) ...[
                  widget.trailing!,
                  const SizedBox(width: 6),
                ],
                if (widget.concealable)
                  AppHeroIconButton(
                    tooltip: _hidden ? 'إظهار المبالغ' : 'إخفاء المبالغ',
                    icon: _hidden ? LucideIcons.eyeOff : LucideIcons.eye,
                    onPressed: () => setState(() => _hidden = !_hidden),
                  ),
              ],
            ),
          ),
          if (widget.value != null) ...[
            const SizedBox(height: 4),
            _tappable(
              widget.onValueTap,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppValueText(
                    widget.value!,
                    animate: widget.animate,
                    concealed: _hidden,
                    style: context.text.display.copyWith(color: Colors.white),
                    unitStyle: context.text.label.copyWith(color: _soft),
                  ),
                  for (final extra in widget.extraValues)
                    AppValueText(
                      extra,
                      concealed: _hidden,
                      style: context.text.number.copyWith(
                        color: Colors.white,
                        fontSize: 17,
                      ),
                      unitStyle: context.text.caption.copyWith(color: _soft),
                    ),
                ],
              ),
            ),
          ],
          if (widget.caption != null) ...[
            const SizedBox(height: 2),
            Text(
              widget.caption!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.caption.copyWith(color: _soft),
            ),
          ],
          if (progress != null) ...[
            const SizedBox(height: 12),
            _HeroProgress(progress: progress),
          ],
          if (widget.metrics.isNotEmpty) ...[
            const SizedBox(height: 14),
            _MetricsRow(metrics: widget.metrics, hidden: _hidden),
          ],
        ],
      ),
    );
    final radius = BorderRadius.circular(AppRadius.xl + 6);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [tokens.brand, tokens.brandStrong, tokens.brandDeep],
          stops: const [0, .55, 1],
        ),
        boxShadow: [
          BoxShadow(
            color: tokens.brandStrong.withValues(alpha: .35),
            blurRadius: 30,
            offset: const Offset(0, 14),
            spreadRadius: -16,
          ),
        ],
      ),
      child: widget.onTap == null
          ? content
          : Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: radius,
                onTap: widget.onTap,
                child: content,
              ),
            ),
    );
  }
}

/// The hero's loading shape: the same size, so nothing jumps when data lands.
class AppHeroPlaceholder extends StatelessWidget {
  const AppHeroPlaceholder({super.key, this.withMetrics = true});

  final bool withMetrics;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    Widget bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .6),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
    );
    return Semantics(
      label: 'جارٍ التحميل',
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        decoration: BoxDecoration(
          color: tokens.washStrong,
          borderRadius: BorderRadius.circular(AppRadius.xl + 6),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            bar(96, 12),
            const SizedBox(height: 16),
            bar(180, 34),
            if (withMetrics) ...[
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(child: bar(double.infinity, 50)),
                  const SizedBox(width: 8),
                  Expanded(child: bar(double.infinity, 50)),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A round control on the hero's gradient (eye, switch account…).
class AppHeroIconButton extends StatelessWidget {
  const AppHeroIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: Colors.white.withValues(alpha: .08),
      foregroundColor: Colors.white,
      minimumSize: const Size(36, 36),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
    ),
    icon: Icon(icon, size: 18),
  );
}

class _HeroChip extends StatelessWidget {
  const _HeroChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .14),
      border: Border.all(color: Colors.white.withValues(alpha: .16)),
      borderRadius: BorderRadius.circular(AppRadius.md),
    ),
    child: Text(
      label,
      style: context.text.caption.copyWith(
        color: Colors.white,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class _HeroProgress extends StatelessWidget {
  const _HeroProgress({required this.progress});

  final AppProgress progress;

  @override
  Widget build(BuildContext context) {
    final value = progress.value.clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (progress.label != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    progress.label!,
                    style: context.text.caption.copyWith(
                      color: const Color(0xB8FFFFFF),
                    ),
                  ),
                ),
                Text(
                  '${(value * 100).round()}%',
                  textDirection: TextDirection.ltr,
                  style: context.text.caption.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontFeatures: AppTypography.tabular,
                  ),
                ),
              ],
            ),
          ),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value),
            duration: AppMotion.duration(
              context,
              const Duration(milliseconds: 520),
            ),
            curve: AppMotion.curve,
            builder: (context, current, _) => LinearProgressIndicator(
              value: current,
              minHeight: 6,
              color: Colors.white,
              backgroundColor: Colors.white.withValues(alpha: .14),
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricsRow extends StatelessWidget {
  const _MetricsRow({required this.metrics, required this.hidden});

  final List<AppMetric> metrics;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    // Up to three share a row; a fourth wraps into a 2×2 grid.
    final perRow = metrics.length == 4 ? 2 : metrics.length.clamp(1, 3);
    final rows = <List<AppMetric>>[
      for (var i = 0; i < metrics.length; i += perRow)
        metrics.sublist(i, (i + perRow).clamp(0, metrics.length)),
    ];
    return Column(
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < rows[r].length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _MetricTile(metric: rows[r][i], hidden: hidden),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.metric, required this.hidden});

  final AppMetric metric;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.lg);
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (metric.icon != null) ...[
                Icon(metric.icon, size: 13, color: metric.tone.onDark),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: Text(
                  metric.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.caption.copyWith(
                    color: const Color(0xB8FFFFFF),
                  ),
                ),
              ),
            ],
          ),
          AppValueText(
            metric.value,
            concealed: hidden,
            style: context.text.number.copyWith(color: Colors.white),
            unitStyle: context.text.caption.copyWith(
              color: const Color(0xB8FFFFFF),
            ),
          ),
          if (metric.note != null)
            Text(
              metric.note!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.caption.copyWith(
                color: AppTone.warning.onDark,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
    return Material(
      color: Colors.white.withValues(alpha: .07),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: Colors.white.withValues(alpha: .09)),
      ),
      child: metric.onTap == null
          ? content
          : InkWell(onTap: metric.onTap, borderRadius: radius, child: content),
    );
  }
}

/// The hero's picker row: which account (treasury, employee…) the figures
/// belong to, with «تغيير» when there is more than one.
class AppHeroSelector extends StatelessWidget {
  const AppHeroSelector({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// Null when there is nothing to switch to.
  final VoidCallback? onTap;

  static const _soft = Color(0xB8FFFFFF);

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withValues(alpha: .08),
    borderRadius: BorderRadius.circular(AppRadius.lg),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.xs),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(icon, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.section.copyWith(color: Colors.white),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.caption.copyWith(color: _soft),
                    ),
                ],
              ),
            ),
            if (onTap != null) ...[
              Text('تغيير', style: context.text.label.copyWith(color: _soft)),
              const SizedBox(width: 4),
              const Icon(LucideIcons.chevronDown, color: _soft, size: 16),
            ],
          ],
        ),
      ),
    ),
  );
}
