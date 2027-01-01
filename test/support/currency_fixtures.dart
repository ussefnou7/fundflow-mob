import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:fundflow_mob/core/currency/company_currencies.dart';
import 'package:fundflow_mob/core/currency/currency_catalog.dart';
import 'package:fundflow_mob/core/currency/currency_repository.dart';
import 'package:fundflow_mob/core/network/api_client.dart';

const egpId = '00000000-0000-0000-0000-000000000001';
const sarId = '00000000-0000-0000-0000-000000000002';
const usdId = '00000000-0000-0000-0000-000000000004';
const gbpId = '00000000-0000-0000-0000-000000000006';

// GET /currencies as the server sends it; the pound sterling is inactive.
Map<String, dynamic> currencyCatalogJson({String defaultCurrencyId = egpId}) =>
    {
      'defaultCurrencyId': defaultCurrencyId,
      'currencies': [
        _currencyJson(egpId, 'EGP', 'ج.م', 'جنيه مصري', 'Egyptian Pound'),
        _currencyJson(sarId, 'SAR', 'ر.س', 'ريال سعودي', 'Saudi Riyal'),
        _currencyJson(usdId, 'USD', r'$', 'دولار أمريكي', 'US Dollar'),
        _currencyJson(
          gbpId,
          'GBP',
          '£',
          'جنيه إسترليني',
          'Pound Sterling',
          active: false,
        ),
      ],
    };

// One entry of the catalog.
Map<String, dynamic> _currencyJson(
  String id,
  String code,
  String codeAr,
  String nameAr,
  String nameEn, {
  bool active = true,
}) => {
  'id': id,
  'code': code,
  'codeAr': codeAr,
  'nameAr': nameAr,
  'nameEn': nameEn,
  'decimals': 2,
  'active': active,
};

// Answers with one company's catalog, or fails while [error] is set.
class FakeCurrencyRepository extends CurrencyRepository {
  FakeCurrencyRepository({this.defaultCurrencyId = egpId})
    : super(ApiClient(dio: Dio(), cookieJar: CookieJar()));

  String defaultCurrencyId;
  Object? error;
  int loads = 0;

  // Counts every request, failed ones included.
  @override
  Future<CurrencyCatalog> catalog() async {
    loads++;
    final failure = error;
    if (failure != null) throw failure;
    return CurrencyCatalog.fromJson(
      currencyCatalogJson(defaultCurrencyId: defaultCurrencyId),
    );
  }
}

// The labels of an open company that works in [defaultCurrencyId].
CompanyCurrencies companyCurrencies({String defaultCurrencyId = egpId}) =>
    CompanyCurrencies(
      FakeCurrencyRepository(defaultCurrencyId: defaultCurrencyId),
    )..selectCompany('company-1');

// Puts the company's currency around [app], as FundFlowApp does.
Widget withCompanyCurrency(Widget app, {String defaultCurrencyId = egpId}) =>
    CompanyCurrencyScope(
      currencies: companyCurrencies(defaultCurrencyId: defaultCurrencyId),
      child: app,
    );
