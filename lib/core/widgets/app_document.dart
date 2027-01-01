import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_text.dart';
import '../theme/app_theme.dart';
import 'app_panel.dart';

/// A waiting figure on a white or amber ground: the warning colour, dark
/// enough to read as text.
const appPendingInk = Color(0xFF9A5B00);

/// One labelled fact in a document's summary, such as «المخزن».
typedef AppDocumentFact = ({String label, String value});

/// The head of every document page: who it concerns, its total and its facts,
/// two to a row. Facts with an empty value are left out.
class AppDocumentSummary extends StatelessWidget {
  /// Leaves the unit out of the total unless [currency] is given.
  const AppDocumentSummary({
    super.key,
    required this.partyLabel,
    required this.party,
    required this.facts,
    this.total,
    this.totalLabel = 'الإجمالي',
    this.currency = '',
  });

  final String partyLabel, party;

  /// The formatted total, or null when the document or the reader has none.
  final String? total;

  /// Names [total] when it is not the document's own, such as a payment.
  final String totalLabel;
  final String currency;
  final List<AppDocumentFact> facts;

  /// Lays the party beside the total, then the facts under a divider.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final shownFacts = [
      for (final fact in facts)
        if (fact.value.trim().isNotEmpty) fact,
    ];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: appPanelDecoration(tokens),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(partyLabel, style: context.text.caption),
                    Text(
                      party,
                      style: context.text.section.copyWith(fontSize: 16),
                    ),
                  ],
                ),
              ),
              if (total != null) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(totalLabel, style: context.text.caption),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerEnd,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              total!,
                              textDirection: TextDirection.ltr,
                              style: context.text.number.copyWith(fontSize: 21),
                            ),
                            const SizedBox(width: 4),
                            Text(currency, style: context.text.caption),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          if (shownFacts.isNotEmpty) ...[
            Divider(height: 24, color: tokens.line),
            for (var index = 0; index < shownFacts.length; index += 2) ...[
              if (index > 0) const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _Fact(shownFacts[index])),
                  const SizedBox(width: 14),
                  Expanded(
                    child: index + 1 < shownFacts.length
                        ? _Fact(shownFacts[index + 1])
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.fact);

  final AppDocumentFact fact;

  /// Shows the quiet label over its value.
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(fact.label, style: context.text.caption),
      Text(
        fact.value,
        style: context.text.body.copyWith(
          fontSize: 13.5,
          height: 1.4,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

/// Rows of one kind in a single bordered panel, split by hairlines, with an
/// optional closing block for totals.
class AppRecordList extends StatelessWidget {
  const AppRecordList({super.key, required this.children, this.footer});

  final List<Widget> children;
  final Widget? footer;

  /// Draws the hairline between neighbours only, never after the last row.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: appPanelDecoration(tokens),
      // Drawn again over the rows, whose own ground would hide the corners.
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: tokens.line),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < children.length; index++) ...[
              if (index > 0) Divider(height: 1, color: tokens.line),
              children[index],
            ],
            if (footer != null) ...[
              Divider(height: 1, color: tokens.line),
              footer!,
            ],
          ],
        ),
      ),
    );
  }
}

/// One record readable without scrolling sideways: the name beside its figure,
/// then what explains it. Serves document lines, document lists and the inbox.
class AppRecordRow extends StatelessWidget {
  const AppRecordRow({
    super.key,
    required this.title,
    this.figure,
    this.figureUnit,
    this.figureColor,
    this.detail,
    this.detailEnd,
    this.caption,
    this.tag,
    this.progress,
    this.progressTone = AppTone.warning,
    this.onTap,
  });

  final String title;

  /// The amount or quantity at the end of the first line.
  final String? figure, figureUnit;

  /// Set only when the figure's sign carries a meaning, such as a deduction.
  final Color? figureColor;

  /// A line of its own between the title and the caption.
  final String? detail;

  /// What explains the figure, under it («المتبقي 32,000.00»).
  final String? detailEnd;
  final String? caption;

  /// A status at the end of the caption line.
  final Widget? tag;

  /// Between 0 and 1; null hides the bar.
  final double? progress;
  final AppTone progressTone;
  final VoidCallback? onTap;

  /// Stacks the lines that have content.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: context.text.body.copyWith(
                    height: 1.4,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (figure != null) ...[
                const SizedBox(width: 12),
                Text(
                  figure!,
                  textDirection: TextDirection.ltr,
                  style: context.text.number.copyWith(
                    fontSize: 14.5,
                    color: figureColor,
                  ),
                ),
              ],
              if (figureUnit != null) ...[
                const SizedBox(width: 4),
                Text(figureUnit!, style: context.text.caption),
              ],
            ],
          ),
          if (detail?.isNotEmpty == true || detailEnd != null)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    detail ?? '',
                    style: context.text.body.copyWith(
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ),
                if (detailEnd != null) ...[
                  const SizedBox(width: 10),
                  Text(
                    detailEnd!,
                    style: context.text.caption.copyWith(
                      fontSize: 12.5,
                      fontFeatures: AppTypography.tabular,
                    ),
                  ),
                ],
              ],
            ),
          if (caption?.isNotEmpty == true || tag != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      caption ?? '',
                      style: context.text.caption.copyWith(
                        fontSize: 12.5,
                        fontFeatures: AppTypography.tabular,
                      ),
                    ),
                  ),
                  if (tag != null) ...[const SizedBox(width: 10), tag!],
                ],
              ),
            ),
          if (progress != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: progress!.clamp(0, 1).toDouble(),
                minHeight: 6,
                color: progressTone.foreground(tokens),
                backgroundColor: tokens.line,
              ),
            ),
          ],
        ],
      ),
    );
    return onTap == null ? content : InkWell(onTap: onTap, child: content);
  }
}

/// The closing block of a priced document: each amount on its line, the last
/// one emphasised.
class AppDocumentTotals extends StatelessWidget {
  const AppDocumentTotals({super.key, required this.amounts});

  final List<AppDocumentFact> amounts;

  /// Emphasises the final amount, which is the document's total.
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.tokens.wash,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        children: [
          for (var index = 0; index < amounts.length; index++)
            Row(
              children: [
                Expanded(
                  child: Text(
                    amounts[index].label,
                    style: index == amounts.length - 1
                        ? context.text.section
                        : context.text.label,
                  ),
                ),
                Text(
                  amounts[index].value,
                  textDirection: TextDirection.ltr,
                  style: context.text.number.copyWith(
                    fontSize: index == amounts.length - 1 ? 15 : 13,
                  ),
                ),
              ],
            ),
        ],
      ),
    ),
  );
}

/// Something on this record that waits for a decision, above its lines: a tap
/// opens the page or sheet that takes it.
class AppAttentionTile extends StatelessWidget {
  // Leads to the decision through [onTap]; [note] says what it changes.
  const AppAttentionTile({
    super.key,
    required this.title,
    required this.onTap,
    this.note,
    this.icon = LucideIcons.clock,
  });

  final String title;
  final String? note;
  final IconData icon;
  final VoidCallback onTap;

  /// Tinted amber, the colour of everything that waits.
  @override
  Widget build(BuildContext context) {
    const ink = appPendingInk;
    return Material(
      color: AppTokens.warningTint,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(color: AppTokens.warning.withValues(alpha: .45)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 20, color: ink),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: context.text.section.copyWith(fontSize: 13.5),
                    ),
                    if (note != null)
                      Text(
                        note!,
                        style: context.text.caption.copyWith(color: ink),
                      ),
                  ],
                ),
              ),
              const Icon(LucideIcons.chevronLeft, size: 18, color: ink),
            ],
          ),
        ),
      ),
    );
  }
}
