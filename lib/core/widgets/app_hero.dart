import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../format/app_value.dart';
import '../theme/app_text.dart';
import '../theme/app_theme.dart';
import 'app_panel.dart';
import 'app_table.dart';
import 'app_value_text.dart';

/// A small figure under the hero's main value.
class AppMetric {
  /// Describes one secondary figure and, optionally, where it leads.
  const AppMetric(
    this.label,
    this.value, {
    this.needsAttention = false,
    this.note,
    this.onTap,
  });

  final String label;
  final AppValue value;

  /// Turns the figure red. Set it only when the figure itself is a problem
  /// (one overdue item), never as decoration.
  final bool needsAttention;

  /// A short line under the figure ("5 عهدة نشطة").
  final String? note;

  /// Opens the screen behind this figure.
  final VoidCallback? onTap;
}

/// A progress bar inside the hero (completion, spent of budget…).
class AppProgress {
  /// Holds the completed share and the words that explain it.
  const AppProgress(this.value, {this.label});

  /// 0–1; values outside are clamped.
  final double value;
  final String? label;
}

/// The one summary card at the top of a screen: a quiet white panel with a
/// label, one large figure of any [AppValue] kind, and optional status,
/// progress and secondary figures split by hairlines. Colour is left to the
/// screen's main button and to figures that need attention.
class AppHero extends StatefulWidget {
  /// Only [label] is required; every block without content is left out.
  const AppHero({
    super.key,
    required this.label,
    this.value,
    this.extraValues = const [],
    this.onValueTap,
    this.header,
    this.caption,
    this.status,
    this.statusTone = AppTone.neutral,
    this.metrics = const [],
    this.progress,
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

  /// A row above the label, such as [AppHeroSelector] for switching the
  /// account the figures belong to.
  final Widget? header;

  /// A line under the main figure (as of a date, an account name…). With a
  /// [progress] it sits under the bar, beside the bar's own label.
  final String? caption;

  /// A short status word shown at the end of the label row.
  final String? status;
  final AppTone statusTone;
  final List<AppMetric> metrics;
  final AppProgress? progress;

  /// Shows an eye that hides every figure when the phone is shown to others.
  final bool concealable;
  final bool animate;
  final VoidCallback? onTap;

  /// Keeps whether the reader has hidden the figures.
  @override
  State<AppHero> createState() => _AppHeroState();
}

class _AppHeroState extends State<AppHero> {
  bool _hidden = false;

  /// Stacks the blocks that have content, with a hairline between groups.
  @override
  Widget build(BuildContext context) {
    final progress = widget.progress;
    final caption = widget.caption;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.header != null) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.md, 8, AppSpace.md, 8),
            child: widget.header,
          ),
          const AppHeroHairline(),
        ],
        // The eye floats over the corner, so its touch area adds no height.
        Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: AppSpace.sm),
                _labelRow(context),
                if (widget.value != null) _figures(context),
              ],
            ),
            if (widget.concealable)
              PositionedDirectional(top: 0, end: 3, child: _eye(context)),
          ],
        ),
        if (progress != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.md, 8, AppSpace.md, 0),
            child: _HeroProgress(progress: progress, caption: caption),
          )
        else if (caption != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.md, 2, AppSpace.md, 0),
            child: Text(caption, style: _quiet(context)),
          ),
        const SizedBox(height: AppSpace.sm),
        if (widget.metrics.isNotEmpty) ...[
          const AppHeroHairline(),
          AppMetricsGrid(metrics: widget.metrics, hidden: _hidden),
        ],
      ],
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: appPanelDecoration(context.tokens),
      child: Material(
        type: MaterialType.transparency,
        child: widget.onTap == null
            ? content
            : InkWell(onTap: widget.onTap, child: content),
      ),
    );
  }

  /// Names the figure, beside its status, and leaves room for the eye.
  Widget _labelRow(BuildContext context) => Padding(
    padding: EdgeInsetsDirectional.only(
      start: AppSpace.md,
      end: widget.concealable ? 48 : AppSpace.md,
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.label.copyWith(fontSize: 13),
          ),
        ),
        if (widget.status != null) ...[
          const SizedBox(width: AppSpace.xs),
          AppTag(widget.status!, tone: widget.statusTone),
        ],
      ],
    ),
  );

  /// Hides or shows every amount on the card.
  Widget _eye(BuildContext context) => IconButton(
    tooltip: _hidden ? 'إظهار المبالغ' : 'إخفاء المبالغ',
    onPressed: () => setState(() => _hidden = !_hidden),
    style: IconButton.styleFrom(
      foregroundColor: context.tokens.muted,
      minimumSize: const Size(44, 44),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    icon: Icon(_hidden ? LucideIcons.eyeOff : LucideIcons.eye, size: 18),
  );

  /// Shows the main figure and, smaller, the same balance in other currencies.
  Widget _figures(BuildContext context) {
    final figures = Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppValueText(
            widget.value!,
            animate: widget.animate,
            concealed: _hidden,
            style: context.text.display,
            unitStyle: context.text.label,
          ),
          for (final extra in widget.extraValues)
            AppValueText(
              extra,
              concealed: _hidden,
              style: context.text.number.copyWith(fontSize: 17),
              unitStyle: context.text.caption,
            ),
        ],
      ),
    );
    return widget.onValueTap == null
        ? figures
        : InkWell(onTap: widget.onValueTap, child: figures);
  }
}

/// The secondary line style the hero's captions and notes share.
TextStyle _quiet(BuildContext context) =>
    context.text.caption.copyWith(fontSize: 12);

/// The line between two groups of a summary card.
class AppHeroHairline extends StatelessWidget {
  const AppHeroHairline({super.key});

  /// Splits two groups without touching the card's border.
  @override
  Widget build(BuildContext context) => Divider(
    height: 1,
    indent: AppSpace.md,
    endIndent: AppSpace.md,
    color: context.tokens.line,
  );
}

/// The hero's loading shape: the same panel, so nothing jumps when data lands.
class AppHeroPlaceholder extends StatelessWidget {
  /// Leave [withMetrics] on when the loaded card has secondary figures.
  const AppHeroPlaceholder({super.key, this.withMetrics = true});

  final bool withMetrics;

  /// Draws quiet bars where the label and the figures will appear.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    // Stands in for one line of text.
    Widget bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: tokens.wash,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
    );
    return Semantics(
      label: 'جارٍ التحميل',
      child: Container(
        decoration: appPanelDecoration(tokens),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  bar(96, 12),
                  const SizedBox(height: 14),
                  bar(180, 30),
                ],
              ),
            ),
            if (withMetrics) ...[
              const AppHeroHairline(),
              Padding(
                padding: const EdgeInsets.all(AppSpace.md),
                child: Row(
                  children: [
                    Expanded(child: bar(double.infinity, 30)),
                    const SizedBox(width: 28),
                    Expanded(child: bar(double.infinity, 30)),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HeroProgress extends StatelessWidget {
  const _HeroProgress({required this.progress, this.caption});

  final AppProgress progress;
  final String? caption;

  /// Fills the bar once, then explains it; long texts wrap to a second line.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final value = progress.value.clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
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
              color: tokens.brand,
              backgroundColor: tokens.washStrong,
            ),
          ),
        ),
        if (progress.label != null || caption != null) ...[
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: AppSpace.sm,
            children: [
              if (progress.label != null)
                Text(progress.label!, style: _quiet(context)),
              if (caption != null) Text(caption!, style: _quiet(context)),
            ],
          ),
        ],
      ],
    );
  }
}

/// Secondary figures split by hairlines, as on every summary card.
class AppMetricsGrid extends StatelessWidget {
  const AppMetricsGrid({super.key, required this.metrics, this.hidden = false});

  final List<AppMetric> metrics;
  final bool hidden;

  /// Puts up to three figures on a row; four make a 2×2 grid.
  @override
  Widget build(BuildContext context) {
    final perRow = metrics.length == 4 ? 2 : metrics.length.clamp(1, 3);
    final line = context.tokens.line;
    return Column(
      children: [
        for (var start = 0; start < metrics.length; start += perRow) ...[
          if (start > 0) const AppHeroHairline(),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = start; i < start + perRow; i++) ...[
                  if (i > start)
                    VerticalDivider(
                      width: 1,
                      indent: AppSpace.sm,
                      endIndent: AppSpace.sm,
                      color: line,
                    ),
                  Expanded(
                    child: i < metrics.length
                        ? _MetricCell(metric: metrics[i], hidden: hidden)
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _MetricCell extends StatelessWidget {
  const _MetricCell({required this.metric, required this.hidden});

  final AppMetric metric;
  final bool hidden;

  /// Shows the label over its figure; the whole cell opens the source screen.
  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: 10,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            metric.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _quiet(context),
          ),
          AppValueText(
            metric.value,
            concealed: hidden,
            style: context.text.number.copyWith(
              fontSize: 16,
              color: metric.needsAttention ? AppTokens.danger : null,
            ),
            unitStyle: context.text.caption,
          ),
          if (metric.note != null)
            Text(
              metric.note!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _quiet(context),
            ),
        ],
      ),
    );
    return metric.onTap == null
        ? content
        : InkWell(onTap: metric.onTap, child: content);
  }
}

/// The hero's picker row: which account (treasury, employee…) the figures
/// belong to, with «تغيير» when there is more than one.
class AppHeroSelector extends StatelessWidget {
  /// Shows a plain title when [onTap] is null.
  const AppHeroSelector({
    super.key,
    required this.title,
    this.subtitle,
    this.onTap,
  });

  final String title;
  final String? subtitle;

  /// Null when there is nothing to switch to.
  final VoidCallback? onTap;

  /// Names the account and keeps the whole row tappable.
  @override
  Widget build(BuildContext context) {
    final brand = context.tokens.brand;
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.section,
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _quiet(context),
                  ),
              ],
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: AppSpace.xs),
            Text('تغيير', style: context.text.label.copyWith(color: brand)),
            const SizedBox(width: 4),
            Icon(LucideIcons.chevronDown, color: brand, size: 16),
          ],
        ],
      ),
    );
    return onTap == null
        ? content
        : InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: content,
          );
  }
}
