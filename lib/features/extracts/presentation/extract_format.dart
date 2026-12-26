import 'package:flutter/services.dart';

import '../../../core/format/exact_decimal.dart';
import '../../../core/widgets/app_table.dart';
import '../domain/extract_models.dart';

/// A server amount for the screen: «102,000.00»; missing reads as zero.
String extractMoney(String? value) =>
    (ExactDecimal.tryParse(value ?? '') ?? ExactDecimal.zero).money();

/// A change with its sign in front: «+20,400.00».
String extractSignedMoney(String? value) {
  final change = ExactDecimal.tryParse(value ?? '') ?? ExactDecimal.zero;
  return change.compareTo(ExactDecimal.zero) > 0
      ? '+${change.money()}'
      : change.money();
}

/// Whether a change takes from what the contractor is owed.
bool extractDecreases(String? change) =>
    (ExactDecimal.tryParse(change ?? '') ?? ExactDecimal.zero).compareTo(
      ExactDecimal.zero,
    ) <
    0;

/// A share as the percentage people read: 0.8000 reads 80.
String extractPercent(String? share) => extractNumber(
  ((ExactDecimal.tryParse(share ?? '') ?? ExactDecimal.zero) *
          ExactDecimal.parse('100'))
      .rounded(2)
      .toString(),
);

/// A completion with its sign, «80%»; the leading mark keeps the sign after
/// the number when it follows Arabic words.
String extractPercentText(String? share) => '\u200E${extractPercent(share)}%';

/// A figure without the zeros the server pads it with: 120.500 reads 120.5.
String extractNumber(String? value) {
  final figure = (ExactDecimal.tryParse(value ?? '') ?? ExactDecimal.zero)
      .toString();
  return figure.contains('.')
      ? figure.replaceFirst(RegExp(r'\.?0+$'), '')
      : figure;
}

/// A share between 0 and 1 for a progress bar.
double extractShare(String? value) =>
    (double.tryParse(value ?? '') ?? 0).clamp(0, 1).toDouble();

/// «بند واحد», «بندان», «3 بنود», «12 بندًا».
String extractLineCount(int count) => switch (count) {
  1 => 'بند واحد',
  2 => 'بندان',
  >= 3 && <= 10 => '$count بنود',
  _ => '$count بندًا',
};

/// The approval standing of an extract as one tag.
AppTag extractStatusTag(String status) => switch (status) {
  'APPROVED' => const AppTag('معتمد', tone: AppTone.success),
  'REJECTED' => const AppTag('مرفوض', tone: AppTone.danger),
  _ => const AppTag('بانتظار الاعتماد', tone: AppTone.warning),
};

/// The one tag of a list row: something waiting on an approved extract says
/// more than «معتمد».
AppTag extractRowTag(ContractorExtract extract) {
  if (extract.status == 'APPROVED') {
    if (extract.pendingMeasurements.isNotEmpty) {
      return const AppTag('حصر للاعتماد', tone: AppTone.warning);
    }
    if (extract.pendingItemCount > 0) {
      return const AppTag('بند للاعتماد', tone: AppTone.warning);
    }
  }
  return extractStatusTag(extract.status);
}

/// Why a completion cannot be sent: from 0 to 100, two decimals at most.
String? extractPercentageError(String? value) {
  final figure = ExactDecimal.tryParse(value ?? '');
  final outOfRange =
      figure == null ||
      figure.compareTo(ExactDecimal.zero) < 0 ||
      figure.compareTo(ExactDecimal.parse('100')) > 0;
  if (outOfRange) return 'من 0 إلى 100';
  return figure.compareTo(figure.rounded(2)) == 0 ? null : 'منزلتان على الأكثر';
}

/// Why a measured quantity cannot be sent: not negative, three decimals at
/// most, as the server stores it.
String? extractQuantityError(String? value) {
  final figure = ExactDecimal.tryParse(value ?? '');
  if (figure == null || figure.compareTo(ExactDecimal.zero) < 0) {
    return 'أدخل كمية صحيحة';
  }
  return figure.compareTo(figure.rounded(3)) == 0
      ? null
      : 'ثلاث منازل عشرية على الأكثر';
}

/// Refuses an empty text field.
String? extractRequired(String? value) =>
    value == null || value.trim().isEmpty ? 'هذا الحقل مطلوب' : null;

/// A line's quantity: above zero.
String? extractPositive(String? value) {
  final figure = ExactDecimal.tryParse(value ?? '');
  return figure == null || figure.compareTo(ExactDecimal.zero) <= 0
      ? 'أدخل رقمًا أكبر من صفر'
      : null;
}

/// A line's price: zero or more.
String? extractNonNegative(String? value) {
  final figure = ExactDecimal.tryParse(value ?? '');
  return figure == null || figure.compareTo(ExactDecimal.zero) < 0
      ? 'أدخل رقمًا صحيحًا'
      : null;
}

/// Accepts Arabic and Latin digits with a decimal mark.
final extractDecimalFormatter = FilteringTextInputFormatter.allow(
  RegExp(r'[0-9٠-٩۰-۹.,٫-]'),
);
