import 'dart:async';

import 'package:flutter/widgets.dart';

import 'currency_catalog.dart';
import 'currency_repository.dart';

/// The active company's currency catalog, kept in memory for amount labels.
/// It loads the first time a screen needs a label, never blocks that screen,
/// and is dropped when the workspace moves to another company.
class CompanyCurrencies extends ChangeNotifier {
  /// Loads nothing until a company is selected and a label is needed.
  CompanyCurrencies(this._repository);

  final CurrencyRepository _repository;

  /// How long a failed load rests, so that rebuilds do not repeat it at once.
  static const _retryDelay = Duration(seconds: 30);

  String? _companyId;
  int _generation = 0;
  bool _loading = false;
  DateTime? _failedAt;
  CurrencyCatalog? _catalog;

  /// Null until the active company's catalog arrives.
  CurrencyCatalog? get catalog => _catalog;

  /// Forgets the previous company's currencies and ignores its late replies.
  void selectCompany(String? companyId) {
    if (companyId == _companyId) return;
    _companyId = companyId;
    _generation++;
    _loading = false;
    _failedAt = null;
    _catalog = null;
    notifyListeners();
  }

  /// Starts the first load of the active company's catalog when it is due.
  void ensureLoaded() {
    final failedAt = _failedAt;
    final restingAfterFailure =
        failedAt != null && DateTime.now().difference(failedAt) < _retryDelay;
    if (_catalog != null || restingAfterFailure) return;
    unawaited(_load());
  }

  /// Rereads the catalog when a screen already asked for it: its default may
  /// have changed on the server, or its first load failed. Keeps the current
  /// labels until the reply, and after another failure.
  Future<void> refresh() async {
    final inUse = _catalog != null || _failedAt != null;
    if (inUse) await _load();
  }

  /// Publishes the catalog unless the company changed while it was loading.
  Future<void> _load() async {
    if (_companyId == null || _loading) return;
    final generation = _generation;
    _loading = true;
    try {
      final loaded = await _repository.catalog();
      if (generation != _generation) return;
      _catalog = loaded;
      _failedAt = null;
      notifyListeners();
    } catch (_) {
      // Amounts stay readable without a unit; the API client already handles
      // a refused company or an expired session.
      if (generation == _generation) _failedAt = DateTime.now();
    } finally {
      if (generation == _generation) _loading = false;
    }
  }
}

/// Gives every page and sheet the active company's currency labels.
class CompanyCurrencyScope extends InheritedNotifier<CompanyCurrencies> {
  /// Rebuilds the amounts under [child] when the company or catalog changes.
  const CompanyCurrencyScope({
    super.key,
    required CompanyCurrencies currencies,
    required super.child,
  }) : super(notifier: currencies);

  /// The unit to write beside an amount. A record's own currency wins, by
  /// [currencyId] and then by its [currencyCode] label; an amount without
  /// either is in the company's currency. Empty while that is unknown, so an
  /// amount never shows a guessed currency. May start the catalog's first load.
  static String labelOf(
    BuildContext context, {
    String? currencyId,
    String? currencyCode,
  }) {
    final currencies = context
        .dependOnInheritedWidgetOfExactType<CompanyCurrencyScope>()
        ?.notifier;
    currencies?.ensureLoaded();
    final catalog = currencies?.catalog;
    final hasOwnCurrency = currencyId != null || currencyCode != null;
    if (!hasOwnCurrency) return catalog?.defaultCurrency?.label ?? '';
    return catalog?.find(currencyId)?.label ?? currencyCode ?? '';
  }
}
