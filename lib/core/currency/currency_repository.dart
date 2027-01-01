import '../network/api_client.dart';
import '../network/api_error.dart';
import 'currency_catalog.dart';

/// Reads the currencies of the company the request is sent under.
class CurrencyRepository {
  /// Uses the workspace client, which adds the company to every request.
  const CurrencyRepository(this._client);

  final ApiClient _client;

  /// Loads the active company's default currency and the currencies it may use.
  Future<CurrencyCatalog> catalog() async =>
      CurrencyCatalog.fromJson(requireMap(await _client.get('/currencies')));
}
