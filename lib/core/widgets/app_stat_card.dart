import 'package:flutter/material.dart';

import '../format/app_value.dart';
import '../theme/app_text.dart';
import '../theme/app_theme.dart';
import 'app_press_scale.dart';
import 'app_value_text.dart';

/// The small summary card: an icon in its tone, a label and one figure of any
/// [AppValue] kind. Replaces each screen's own KPI / summary card.
class AppStatCard extends StatelessWidget {
  const AppStatCard({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.caption,
    this.tone = AppTone.brand,
    this.tintValue = false,
    this.figureFirst = false,
    this.accent,
    this.breakdown = const [],
    this.onTap,
  });

  final String label;
  final AppValue value;
  final IconData? icon;
  final String? caption;
  final AppTone tone;

  /// Colours the figure in its tone too (money in green, out in red).
  final bool tintValue;

  /// The figure leads, large, beside the icon, with the label under it: for
  /// boards where the count is the point ("7 اعتمادات معلقة").
  final bool figureFirst;

  /// A colour of the record's own (a section with its identity colour);
  /// it replaces the tone's colour and tints the card lightly.
  final Color? accent;

  /// Label / figure rows under the main figure ("المحصَّل · 1,200").
  final List<(String, AppValue)> breakdown;
  final VoidCallback? onTap;

  Color _fg(AppTokens tokens) => accent ?? tone.foreground(tokens);
  Color _bg(AppTokens tokens) =>
      accent?.withValues(alpha: .1) ?? tone.background(tokens);

  Widget _icon(AppTokens tokens) => Container(
    width: 30,
    height: 30,
    decoration: BoxDecoration(
      color: _bg(tokens),
      borderRadius: BorderRadius.circular(AppRadius.sm),
    ),
    child: Icon(icon, size: 16, color: _fg(tokens)),
  );

  TextStyle? _valueStyle(BuildContext context, {double? size}) {
    final base = context.text.number.copyWith(fontSize: size);
    return tintValue
        ? base.copyWith(color: tone.foreground(context.tokens))
        : base;
  }

  Widget _labelFirst(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          if (icon != null) ...[
            _icon(context.tokens),
            const SizedBox(width: AppSpace.xs),
          ],
          Expanded(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.text.label,
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpace.xs),
      // With a breakdown under it, the main figure leads at a larger size.
      AppValueText(
        value,
        animate: true,
        style: _valueStyle(context, size: breakdown.isEmpty ? null : 20),
      ),
      if (caption != null)
        Text(
          caption!,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.caption,
        ),
      if (breakdown.isNotEmpty) ...[
        const SizedBox(height: AppSpace.xs),
        for (final (label, figure) in breakdown)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.caption.copyWith(fontSize: 12),
                  ),
                ),
                AppValueText(
                  figure,
                  style: context.text.number.copyWith(fontSize: 12.5),
                ),
              ],
            ),
          ),
      ],
    ],
  );

  Widget _figureFirst(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppValueText(
                value,
                animate: true,
                style: _valueStyle(context, size: 22),
              ),
            ),
          ),
          if (icon != null) _icon(context.tokens),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        label,
        style: context.text.label.copyWith(
          fontSize: 12,
          color: context.tokens.ink,
        ),
      ),
      if (caption != null)
        Text(
          caption!,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.caption.copyWith(
            fontFeatures: AppTypography.tabular,
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final radius = BorderRadius.circular(AppRadius.lg);
    final card = Material(
      color: accent == null
          ? Colors.white
          : Color.alphaBlend(accent!.withValues(alpha: .035), Colors.white),
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: accent?.withValues(alpha: .22) ?? tokens.line),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.sm),
          child: figureFirst ? _figureFirst(context) : _labelFirst(context),
        ),
      ),
    );
    return onTap == null ? card : AppPressScale(child: card);
  }
}

/// Stat cards in an even grid (two per row by default).
class AppStatGrid extends StatelessWidget {
  const AppStatGrid({
    super.key,
    required this.children,
    this.columns = 2,
    this.stretchLast = false,
  });

  final List<Widget> children;
  final int columns;

  /// A lone card on the last row takes the whole width.
  final bool stretchLast;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < children.length; i += columns) ...[
        if (i > 0) const SizedBox(height: AppSpace.xs),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (
                var j = i;
                j < i + columns && (j < children.length || !stretchLast);
                j++
              ) ...[
                if (j > i) const SizedBox(width: AppSpace.xs),
                Expanded(
                  child: j < children.length
                      ? children[j]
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
