import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/app_value.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_document.dart';
import '../../../core/widgets/app_table.dart';
import '../../custody/domain/custody_models.dart' show shortDate;
import '../domain/extract_models.dart';
import 'extract_format.dart';

/// One extract in a list: the contractor beside what is due, where it is,
/// what is left, and one status.
class ExtractListRow extends StatelessWidget {
  // Opens the extract through [onTap].
  const ExtractListRow({super.key, required this.extract, required this.onTap});

  final ContractorExtract extract;
  final VoidCallback onTap;

  /// Shows amounts only once approved, and only to whoever sees prices.
  @override
  Widget build(BuildContext context) {
    final approved = extract.status == 'APPROVED';
    final showAmounts = approved && extract.financialsVisible;
    return AppRecordRow(
      title: extract.contractorName,
      figure: showAmounts ? extractMoney(extract.net) : null,
      detail: '${extract.centerName} · مستخلص ${extract.extractNo}',
      detailEnd: showAmounts
          ? 'المتبقي ${extractMoney(extract.outstanding)}'
          : extract.status == 'PENDING'
          ? 'لم يُعتمد بعد'
          : null,
      caption: shortDate(extract.extractDate),
      tag: extractRowTag(extract),
      onTap: onTap,
    );
  }
}

/// One item of an extract: its total, quantity × price, then its completion
/// with what a waiting measurement asks for.
class ExtractItemRow extends StatelessWidget {
  // [showAmounts] follows the reader's price permission.
  const ExtractItemRow({
    super.key,
    required this.item,
    required this.showAmounts,
  });

  final ExtractItem item;
  final bool showAmounts;

  /// A deduction is red with a minus and has no completion bar.
  @override
  Widget build(BuildContext context) {
    final deducts = extractLineDeducts(item.behaviour);
    final quantity = '${formatQuantity(item.quantity)} ${item.unitName}';
    final priced = showAmounts
        ? '$quantity × ${formatUnitPrice(item.rate ?? '0')}'
        : quantity;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppRecordRow(
          title: item.description,
          figure: showAmounts
              ? '${deducts ? '-' : ''}${extractMoney(item.amount)}'
              : null,
          figureColor: deducts ? AppTokens.danger : null,
          detail: priced,
          caption: deducts
              ? item.lineTypeName
              : item.pendingQuantity == null
              ? null
              : 'الكمية المطلوبة ${formatQuantity(item.pendingQuantity!)} ${item.unitName}',
          tag: switch (item.status) {
            'PENDING' => const AppTag('بند مضاف', tone: AppTone.warning),
            'CANCELLED' => const AppTag('ملغي', tone: AppTone.neutral),
            _ => null,
          },
        ),
        if (!deducts && item.status != 'CANCELLED')
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: ExtractCompletionBar(item: item),
          ),
      ],
    );
  }
}

/// The approved completion, with the asked one behind it in amber.
class ExtractCompletionBar extends StatelessWidget {
  // Reads both figures from the item itself.
  const ExtractCompletionBar({super.key, required this.item});

  final ExtractItem item;

  /// Fills from the start side and names both percentages.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final asked = item.pendingPercentage;
    // One filled share of the bar.
    Widget fill(String? share, Color color) => FractionallySizedBox(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: extractShare(share),
      child: ColoredBox(color: color, child: const SizedBox.expand()),
    );
    final figure = context.text.caption.copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w800,
      color: tokens.ink,
      fontFeatures: AppTypography.tabular,
    );
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: SizedBox(
              height: 6,
              child: Stack(
                children: [
                  Positioned.fill(child: ColoredBox(color: tokens.line)),
                  if (asked != null) fill(asked, AppTokens.warning),
                  fill(item.percentage, tokens.brand),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(extractPercentText(item.percentage), style: figure),
        if (asked != null) ...[
          const SizedBox(width: 8),
          Text(
            'المطلوب ${extractPercentText(asked)}',
            style: figure.copyWith(color: appPendingInk),
          ),
        ],
      ],
    );
  }
}

/// One line of a measurement under review: only what changes on it, before
/// and after, beside what that does to its amount.
class MeasurementChangeRow extends StatelessWidget {
  // [showAmounts] follows the reader's price permission.
  const MeasurementChangeRow({
    super.key,
    required this.item,
    required this.showAmounts,
  });

  final ExtractItem item;
  final bool showAmounts;

  /// Leaves out a percentage that stays the same when only the quantity moves.
  @override
  Widget build(BuildContext context) {
    final before = extractPercentText(item.percentage);
    final after = extractPercentText(item.pendingPercentage);
    final quantity = item.pendingQuantity;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  item.description,
                  style: context.text.body.copyWith(
                    height: 1.4,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (showAmounts && item.pendingChange != null) ...[
                const SizedBox(width: 12),
                Text(
                  extractSignedMoney(item.pendingChange),
                  textDirection: TextDirection.ltr,
                  style: context.text.number.copyWith(
                    fontSize: 14.5,
                    color: extractDecreases(item.pendingChange)
                        ? AppTokens.danger
                        : AppTokens.success,
                  ),
                ),
              ],
            ],
          ),
          if (before != after || quantity == null)
            _change(context, 'نسبة الإنجاز', before, after),
          if (quantity != null)
            _change(
              context,
              'الكمية (${item.unitName})',
              formatQuantity(item.quantity),
              formatQuantity(quantity),
            ),
        ],
      ),
    );
  }

  // One figure before and after, pointing the way the page reads.
  Widget _change(
    BuildContext context,
    String label,
    String before,
    String after,
  ) {
    final tokens = context.tokens;
    final figure = context.text.number.copyWith(fontSize: 13.5);
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: context.text.label)),
          Text(before, style: figure.copyWith(color: tokens.muted)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Icon(LucideIcons.arrowLeft, size: 13, color: tokens.muted),
          ),
          Text(after, style: figure.copyWith(color: appPendingInk)),
        ],
      ),
    );
  }
}
