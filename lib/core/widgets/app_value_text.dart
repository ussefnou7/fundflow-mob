import 'package:flutter/material.dart';

import '../format/app_value.dart';
import '../theme/app_text.dart';
import '../theme/app_theme.dart';

/// Shows any [AppValue]: aligned digits, money decimals smaller, the unit
/// after the figure, an optional count-up when the number changes, and a
/// mask when the figures are hidden. The last frame is always the exact text.
class AppValueText extends StatefulWidget {
  const AppValueText(
    this.value, {
    super.key,
    this.style,
    this.unitStyle,
    this.animate = false,
    this.concealed = false,
  });

  final AppValue value;
  final TextStyle? style;
  final TextStyle? unitStyle;
  final bool animate;
  final bool concealed;

  @override
  State<AppValueText> createState() => _AppValueTextState();
}

class _AppValueTextState extends State<AppValueText> {
  // The first load counts up from zero; later loads from the old figure.
  late double _from = 0;

  @override
  void didUpdateWidget(covariant AppValueText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value.spoken != widget.value.spoken) {
      _from = oldWidget.value.numeric ?? 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final base = (widget.style ?? context.text.number).copyWith(
      fontFeatures: AppTypography.tabular,
    );
    final unitStyle =
        widget.unitStyle ??
        base.copyWith(
          fontSize: (base.fontSize ?? 15) * .42 + 6,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
          color: base.color?.withValues(alpha: .72),
        );
    final target = widget.value.numeric;
    final Widget figure;
    if (widget.concealed) {
      figure = _line('••••••', base, unitStyle, split: false);
    } else if (!widget.animate || target == null) {
      figure = _line(widget.value.display, base, unitStyle);
    } else {
      figure = TweenAnimationBuilder<double>(
        key: ValueKey(widget.value.spoken),
        tween: Tween(begin: _from, end: target),
        duration: AppMotion.duration(
          context,
          const Duration(milliseconds: 520),
        ),
        curve: AppMotion.curve,
        builder: (context, current, _) => _line(
          current == target
              ? widget.value.display
              : widget.value.frame(current),
          base,
          unitStyle,
        ),
      );
    }
    return Semantics(
      label: widget.concealed ? 'المبلغ مخفي' : widget.value.spoken,
      excludeSemantics: true,
      child: figure,
    );
  }

  static final _arabic = RegExp(r'[\u0600-\u06FF]');

  /// Draws the figure, its smaller fraction and its unit on one baseline.
  Widget _line(
    String text,
    TextStyle base,
    TextStyle unitStyle, {
    bool split = true,
  }) {
    final fraction = split && widget.value.splitsFraction && text.contains('.');
    final parts = fraction ? text.split('.') : [text];
    final unit = widget.value.unit;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Flexible(
          child: Directionality(
            // «8:04 ص» reads right to left; plain figures keep their sign first.
            textDirection: _arabic.hasMatch(text)
                ? TextDirection.rtl
                : TextDirection.ltr,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: parts.first),
                  if (parts.length > 1)
                    TextSpan(
                      text: '.${parts[1]}',
                      style: TextStyle(
                        fontSize: (base.fontSize ?? 15) * .64,
                        color: base.color?.withValues(alpha: .7),
                      ),
                    ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.fade,
              softWrap: false,
              style: base,
            ),
          ),
        ),
        if (unit != null && !widget.concealed) ...[
          const SizedBox(width: 5),
          Text(unit, style: unitStyle),
        ],
      ],
    );
  }
}
