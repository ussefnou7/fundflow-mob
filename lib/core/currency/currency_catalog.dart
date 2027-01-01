/// A currency amounts can be recorded in. [id] identifies it in requests and
/// comparisons; the codes and names are labels only.
class CurrencyOption {
  /// Describes one currency of the global list.
  const CurrencyOption({
    required this.id,
    required this.code,
    required this.codeAr,
    required this.nameAr,
    required this.nameEn,
    required this.decimals,
    required this.active,
  });

  /// Reads one entry of `GET /currencies`.
  factory CurrencyOption.fromJson(Map<String, dynamic> json) => CurrencyOption(
    id: json['id']?.toString() ?? '',
    code: json['code']?.toString() ?? '',
    codeAr: json['codeAr']?.toString() ?? '',
    nameAr: json['nameAr']?.toString() ?? '',
    nameEn: json['nameEn']?.toString() ?? '',
    decimals: (json['decimals'] as num?)?.toInt() ?? 2,
    active: json['active'] == true,
  );

  final String id, code, codeAr, nameAr, nameEn;
  final int decimals;
  final bool active;

  /// The short Arabic unit beside an amount, or the ISO code without one.
  String get label => codeAr.isEmpty ? code : codeAr;
}

/// The currencies the active company may use and the one it works in.
class CurrencyCatalog {
  /// Pairs the company's default currency with the global list.
  const CurrencyCatalog({
    required this.defaultCurrencyId,
    required this.currencies,
  });

  /// Reads `GET /currencies`.
  factory CurrencyCatalog.fromJson(Map<String, dynamic> json) =>
      CurrencyCatalog(
        defaultCurrencyId: json['defaultCurrencyId']?.toString() ?? '',
        currencies: (json['currencies'] as List? ?? const [])
            .whereType<Map>()
            .map(
              (item) =>
                  CurrencyOption.fromJson(Map<String, dynamic>.from(item)),
            )
            .toList(growable: false),
      );

  final String defaultCurrencyId;
  final List<CurrencyOption> currencies;

  /// The company's own currency; null when the server did not list it.
  CurrencyOption? get defaultCurrency => find(defaultCurrencyId);

  /// The listed currency with [id], or null when it is unknown.
  CurrencyOption? find(String? id) =>
      currencies.where((currency) => currency.id == id).firstOrNull;

  /// What a form offers: the active currencies, plus the inactive one a saved
  /// record already uses so that editing it does not lose its currency.
  List<CurrencyOption> choicesFor(String? selectedId) => currencies
      .where((currency) => currency.active || currency.id == selectedId)
      .toList(growable: false);
}
