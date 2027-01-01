/// A figure shown on a hero or stat card. Each kind knows how to format
/// itself, so a card accepts any kind of data and a new kind is added here
/// once, not in every card.
sealed class AppValue {
  const AppValue();

  /// An exact amount as the API sends it ("12500.5"); never parsed through a
  /// double for the final display. Without a currency it shows no unit.
  const factory AppValue.money(
    String amount, {
    String currency,
    bool dropZeroDecimals,
  }) = AppMoneyValue;
  const factory AppValue.count(int value, {String? unit}) = AppCountValue;
  const factory AppValue.percent(num value, {int digits}) = AppPercentValue;
  const factory AppValue.text(String value) = AppTextValue;

  /// A date as the API sends it ("2026-12-06") or a [DateTime].
  factory AppValue.date(Object value) = AppDateValue;

  /// The exact final text, without the unit.
  String get display;

  /// A unit shown after the figure (currency, %, a count's noun).
  String? get unit => null;

  /// The number a count-up animation runs towards; null when the value is
  /// not a number and so shows at once.
  double? get numeric => null;

  /// The text of an in-between animation frame.
  String frame(double value) => display;

  /// Money shows its decimals smaller; other kinds have no fraction part.
  bool get splitsFraction => false;

  /// What a screen reader says.
  String get spoken => unit == null ? display : '$display $unit';
}

final class AppMoneyValue extends AppValue {
  /// Leaves the unit out unless the caller knows the [currency].
  const AppMoneyValue(
    this.amount, {
    this.currency = '',
    this.dropZeroDecimals = false,
  });

  final String amount;
  final String currency;

  /// Boards round for reading: 4,860,250 instead of 4,860,250.00. Only an
  /// exact .00 is dropped, never real fils.
  final bool dropZeroDecimals;

  String _trim(String text) => dropZeroDecimals && text.endsWith('.00')
      ? text.substring(0, text.length - 3)
      : text;

  @override
  String get display => _trim(formatMoney(amount));

  @override
  String? get unit => currency.isEmpty ? null : currency;

  @override
  double? get numeric => double.tryParse(amount.replaceAll(',', ''));

  @override
  String frame(double value) => _trim(formatMoney(value.toStringAsFixed(2)));

  @override
  bool get splitsFraction => true;
}

final class AppCountValue extends AppValue {
  const AppCountValue(this.value, {this.unit});

  final int value;
  @override
  final String? unit;

  @override
  String get display => _groupThousands('$value');

  @override
  double? get numeric => value.toDouble();

  @override
  String frame(double value) => _groupThousands('${value.round()}');
}

final class AppPercentValue extends AppValue {
  const AppPercentValue(this.value, {this.digits = 0});

  final num value;
  final int digits;

  @override
  String get display => value.toStringAsFixed(digits);

  @override
  String? get unit => '%';

  @override
  double? get numeric => value.toDouble();

  @override
  String frame(double value) => value.toStringAsFixed(digits);
}

final class AppTextValue extends AppValue {
  const AppTextValue(this.value);

  final String value;

  @override
  String get display => value;
}

final class AppDateValue extends AppValue {
  AppDateValue(Object value)
    : date = value is DateTime ? value : DateTime.tryParse('$value'),
      raw = '$value';

  final DateTime? date;
  final String raw;

  @override
  String get display {
    final value = date;
    if (value == null) return raw;
    String two(int part) => part.toString().padLeft(2, '0');
    return '${two(value.day)}/${two(value.month)}/${value.year}';
  }
}

/// "-12500.5" → "-12,500.50". Works on the text, so large amounts keep every
/// digit.
String formatMoney(String value) {
  final trimmed = value.trim().replaceAll(',', '');
  final negative = trimmed.startsWith('-');
  final clean = negative ? trimmed.substring(1) : trimmed;
  final parts = clean.split('.');
  final whole = _groupThousands(parts.first.isEmpty ? '0' : parts.first);
  final fraction = (parts.length > 1 ? parts[1] : '').padRight(2, '0');
  return '${negative ? '-' : ''}$whole.${fraction.substring(0, 2)}';
}

/// "12,500.00" and "ر.س" → "12,500.00 ر.س". Leaves the unit out while the
/// currency is unknown.
String amountWithCurrency(String amount, String currency) =>
    currency.isEmpty ? amount : '$amount $currency';

/// "2500.0000" → "2,500" and "2.5000" → "2.5": a quantity without the
/// padding zeros of its storage scale.
String formatQuantity(String value) => _trimScale(value, 0);

/// "3.2000" → "3.20" and "1.2345" → "1.2345": a unit price keeps every digit
/// that counts, and at least two decimals.
String formatUnitPrice(String value) => _trimScale(value, 2);

/// Groups the whole part and drops trailing zeros down to [minimumDecimals].
/// Works on the text, so no digit is ever rounded away.
String _trimScale(String value, int minimumDecimals) {
  final trimmed = value.trim().replaceAll(',', '');
  final negative = trimmed.startsWith('-');
  final parts = (negative ? trimmed.substring(1) : trimmed).split('.');
  final whole = _groupThousands(parts.first.isEmpty ? '0' : parts.first);
  final significant = (parts.length > 1 ? parts[1] : '').replaceFirst(
    RegExp(r'0+$'),
    '',
  );
  final fraction = significant.padRight(minimumDecimals, '0');
  return '${negative ? '-' : ''}$whole${fraction.isEmpty ? '' : '.$fraction'}';
}

String _groupThousands(String digits) =>
    digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
