import 'dart:async';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/currency/company_currencies.dart';
import 'package:fundflow_mob/core/currency/currency_catalog.dart';
import 'package:fundflow_mob/core/currency/currency_repository.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/core/widgets/app_select.dart';
import 'package:fundflow_mob/core/widgets/app_text_field.dart';
import 'package:fundflow_mob/features/custody/domain/custody_models.dart';
import 'package:fundflow_mob/features/custody/presentation/custody_requests_transfers.dart';
import 'package:fundflow_mob/features/scm/data/scm_repository.dart';
import 'package:fundflow_mob/features/scm/domain/quotation_models.dart';
import 'package:fundflow_mob/features/scm/domain/scm_models.dart';
import 'package:fundflow_mob/features/scm/presentation/scm_quotations_screen.dart';
import 'package:fundflow_mob/features/scm/presentation/scm_screens.dart';
import 'package:fundflow_mob/features/treasury/domain/treasury_models.dart';

import 'support/currency_fixtures.dart';

// Covers currency IDs in requests and the company's own currency on screen.
void main() {
  group('catalog', () {
    // Labels come from the entry an ID points at, never from a fixed currency.
    test('reads the default and the labels by ID', () {
      final catalog = CurrencyCatalog.fromJson(
        currencyCatalogJson(defaultCurrencyId: sarId),
      );
      expect(catalog.defaultCurrency?.code, 'SAR');
      expect(catalog.find(usdId)?.label, r'$');
      expect(catalog.find('unknown'), isNull);
    });

    // An inactive currency stays only on the record that already uses it.
    test('offers an inactive currency only when already selected', () {
      final catalog = CurrencyCatalog.fromJson(currencyCatalogJson());
      List<String> codes(String? selectedId) => [
        for (final currency in catalog.choicesFor(selectedId)) currency.code,
      ];
      expect(codes(null), ['EGP', 'SAR', 'USD']);
      expect(codes(gbpId), ['EGP', 'SAR', 'USD', 'GBP']);
    });

    // The request belongs to the open company, and so does its reply.
    test('is asked for the open company and dropped after a switch', () async {
      final server = _Server()..client.companyId = 'company-1';
      final repository = CurrencyRepository(server.client);
      expect((await repository.catalog()).defaultCurrency?.code, 'SAR');
      expect(server.sent.single.path, '/api/currencies');
      expect(server.sent.single.headers['X-Company-Id'], 'company-1');

      final release = Completer<void>();
      server.hold = release.future;
      final late = repository.catalog();
      final refused = expectLater(late, throwsA(isA<ApiConnectionException>()));
      await pumpEventQueue();
      server.client.companyId = 'company-2';
      release.complete();
      await refused;
    });
  });

  group('company labels', () {
    // Nothing is requested for a screen without amounts, and once for the rest.
    test('load once, on the first label', () async {
      final repository = FakeCurrencyRepository();
      final currencies = CompanyCurrencies(repository)
        ..selectCompany('company-1');
      await pumpEventQueue();
      expect(repository.loads, 0);
      currencies
        ..ensureLoaded()
        ..ensureLoaded();
      await pumpEventQueue();
      currencies.ensureLoaded();
      expect(repository.loads, 1);
      expect(currencies.catalog?.defaultCurrency?.code, 'EGP');
    });

    // A slow reply for the first company must not label the second one.
    test('ignore a reply that outlived its company', () async {
      final repository = _SlowCurrencyRepository();
      final currencies = CompanyCurrencies(repository)
        ..selectCompany('company-1')
        ..ensureLoaded()
        ..selectCompany('company-2')
        ..ensureLoaded();
      repository.replies.last.complete(_catalog(sarId));
      await pumpEventQueue();
      repository.replies.first.complete(_catalog(egpId));
      await pumpEventQueue();
      expect(currencies.catalog?.defaultCurrencyId, sarId);

      currencies.selectCompany(null);
      expect(currencies.catalog, isNull);
      currencies.ensureLoaded();
      expect(repository.replies, hasLength(2));
    });

    // Rebuilds after a failure do not hammer the server; a return to the app
    // asks again at once, but only for labels a screen already needed.
    test('rest after a failure and load again after a refresh', () async {
      final repository = FakeCurrencyRepository()..error = Exception('offline');
      final currencies = CompanyCurrencies(repository)
        ..selectCompany('company-1');
      await currencies.refresh();
      expect(repository.loads, 0);
      currencies.ensureLoaded();
      await pumpEventQueue();
      currencies.ensureLoaded();
      expect(repository.loads, 1);
      expect(currencies.catalog, isNull);

      repository.error = null;
      await currencies.refresh();
      expect(repository.loads, 2);
      expect(currencies.catalog?.defaultCurrencyId, egpId);
    });

    // The first treasury can move an empty company from EGP to another currency.
    test('follow a changed default and survive a failed refresh', () async {
      final repository = FakeCurrencyRepository();
      final currencies = CompanyCurrencies(repository)
        ..selectCompany('company-1')
        ..ensureLoaded();
      await pumpEventQueue();
      repository.defaultCurrencyId = sarId;
      await currencies.refresh();
      expect(currencies.catalog?.defaultCurrencyId, sarId);
      repository.error = Exception('offline');
      await currencies.refresh();
      expect(currencies.catalog?.defaultCurrencyId, sarId);
    });

    // A record's own currency wins; an unknown one keeps its code and is never
    // replaced by the company's.
    testWidgets('prefer the record, then the company, and never guess', (
      tester,
    ) async {
      late List<String> labels;
      final app = Builder(
        builder: (context) {
          labels = [
            CompanyCurrencyScope.labelOf(context),
            CompanyCurrencyScope.labelOf(context, currencyId: egpId),
            CompanyCurrencyScope.labelOf(
              context,
              currencyId: 'unknown',
              currencyCode: 'JOD',
            ),
          ];
          return const SizedBox.shrink();
        },
      );
      await tester.pumpWidget(app);
      expect(labels, ['', '', 'JOD']);

      final currencies = companyCurrencies(defaultCurrencyId: sarId);
      await tester.pumpWidget(
        CompanyCurrencyScope(currencies: currencies, child: app),
      );
      await tester.pumpAndSettle();
      expect(labels, ['ر.س', 'ج.م', 'JOD']);

      currencies.selectCompany(null);
      await tester.pump();
      expect(labels, ['', '', 'JOD']);
    });

    // Custody amounts carry no currency of their own.
    testWidgets('a Saudi company reads its custody in riyals', (tester) async {
      await tester.pumpWidget(
        withCompanyCurrency(
          _app(
            const SingleChildScrollView(child: RequestSummary(item: _request)),
          ),
          defaultCurrencyId: sarId,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1,250.50 ر.س'), findsNWidgets(2));
      expect(find.textContaining('ج.م'), findsNothing);
    });
  });

  // Repayment compares IDs, so equal labels alone never match.
  test('a loan is repaid only from treasuries in its currency', () {
    final loan = IntercompanyLoan.fromJson(const {
      'id': 'loan-1',
      'principalCurrencyId': sarId,
      'principalCurrencyCode': 'SAR',
    });
    IntercompanyTreasuryOption treasury(String? currencyId, String code) =>
        IntercompanyTreasuryOption.fromJson({
          'id': 'treasury-1',
          'currencyId': currencyId,
          'currencyCode': code,
        });
    expect(loan.isRepayableFrom(treasury(sarId, 'SAR')), isTrue);
    expect(loan.isRepayableFrom(treasury(egpId, 'SAR')), isFalse);
    expect(loan.isRepayableFrom(treasury(null, 'SAR')), isFalse);
    final unknown = IntercompanyLoan.fromJson(const {'id': 'loan-2'});
    expect(unknown.isRepayableFrom(treasury(null, '')), isFalse);
  });

  group('purchase order form', () {
    // A new order starts on the company's own currency and sends only its ID.
    testWidgets('starts on SAR for a Saudi company', (tester) async {
      final server = _Server();
      await _openOrders(tester, server);
      await tester.tap(find.text('أمر جديد'));
      await tester.pumpAndSettle();
      expect(_currencyField(tester).value, sarId);

      await _fillOrder(tester);
      expect(find.text('2,501.50 SAR'), findsNWidgets(2));
      expect(find.textContaining('EGP'), findsNothing);
      await tester.tap(find.text('حفظ الأمر'));
      await tester.pumpAndSettle();

      final body = server.bodyOf('POST', '/api/scm/purchase-orders');
      expect(body['currencyId'], sarId);
      expect(body.keys, isNot(contains('currencyCode')));
    });

    // The user's choice is what is saved and shown beside the total.
    testWidgets('saves an explicitly chosen currency', (tester) async {
      final server = _Server();
      await _openOrders(tester, server);
      await tester.tap(find.text('أمر جديد'));
      await tester.pumpAndSettle();
      expect(_currencyField(tester).options.map((option) => option.label), [
        'EGP',
        'SAR',
        'USD',
      ]);
      _currencyField(tester).onChanged(usdId);
      await tester.pumpAndSettle();
      await _fillOrder(tester);
      expect(find.text('2,501.50 USD'), findsNWidgets(2));
      await tester.tap(find.text('حفظ الأمر'));
      await tester.pumpAndSettle();
      expect(
        server.bodyOf('POST', '/api/scm/purchase-orders')['currencyId'],
        usdId,
      );
    });

    // Editing keeps the draft's currency, even one no longer offered.
    testWidgets('keeps the currency of an edited draft', (tester) async {
      final server = _Server();
      await _openOrders(tester, server);
      await tester.tap(find.textContaining('PO-1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تعديل'));
      await tester.pumpAndSettle();
      expect(_currencyField(tester).value, gbpId);
      await tester.tap(find.text('حفظ التعديلات'));
      await tester.pumpAndSettle();
      final body = server.bodyOf('PUT', '/api/scm/purchase-orders/order-1');
      expect(body['currencyId'], gbpId);
      expect(body.keys, isNot(contains('currencyCode')));
    });

    // Without the catalog nothing is guessed: saving waits, entries stay, and
    // the retry fills in the default.
    testWidgets('waits for a retry when the currencies fail', (tester) async {
      final server = _Server()..currenciesFail = true;
      await _openOrders(tester, server);
      await tester.tap(find.text('أمر جديد'));
      await tester.pumpAndSettle();
      expect(find.text('تعذر تحميل العملات'), findsOneWidget);
      expect(_currencyField(tester).value, isNull);
      expect(_currencyField(tester).enabled, isFalse);
      await _fillOrder(tester);
      await tester.tap(find.text('حفظ الأمر'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(server.sent.where((request) => request.method == 'POST'), isEmpty);

      server.currenciesFail = false;
      await tester.ensureVisible(find.text('إعادة المحاولة'));
      await tester.tap(find.text('إعادة المحاولة'));
      await tester.pumpAndSettle();
      expect(find.text('تعذر تحميل العملات'), findsNothing);
      expect(_currencyField(tester).value, sarId);
      expect(find.text('2,501.50 SAR'), findsNWidgets(2));
    });

    // A cash invoice has no currency of its own, so its form asks for none.
    testWidgets('a cash invoice opens without the currencies', (tester) async {
      final server = _Server()..currenciesFail = true;
      await _openOrders(tester, server, kind: ScmDocumentKind.cashPurchases);
      await tester.tap(find.text('فاتورة جديدة'));
      await tester.pumpAndSettle();
      expect(find.text('حفظ الفاتورة'), findsOneWidget);
      expect(
        server.sent.map((request) => request.path),
        isNot(contains('/api/currencies')),
      );
    });
  });

  // A quotation is recorded in the estimate's currency by ID.
  testWidgets('a new quotation sends the currency of its estimate', (
    tester,
  ) async {
    _usePhone(tester);
    final server = _Server();
    await tester.pumpWidget(
      _app(
        QuotationItemScreen(
          scm: ScmRepository(server.client),
          itemId: 'item-1',
          initialType: QuotationType.contractor,
          permissions: const {'SCM_QUOTATIONS_MANAGE'},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('عرض مقاول'));
    await tester.pumpAndSettle();
    await _choose(tester, 'المقاول *');
    await _enter(tester, 'الفئة', '80.25');
    expect(find.text('40,125.00 SAR'), findsWidgets);
    await tester.tap(find.text('حفظ مسودة'));
    await tester.pumpAndSettle();
    final body = server.bodyOf('POST', '/api/scm/quotations/contractors');
    expect(body['currencyId'], sarId);
    expect(body.keys, isNot(contains('currencyCode')));
  });
}

const _request = CustodyRequestItem(
  id: 'request-1',
  requesterName: 'أحمد محمد',
  centerName: 'مشروع الرياض',
  amount: '1250.50',
  description: null,
  createdAt: '2026-12-20T10:00:00Z',
  status: 'PENDING',
  reviewerName: null,
  reviewedAt: null,
  reviewReason: null,
);

// A catalog whose company works in [defaultCurrencyId].
CurrencyCatalog _catalog(String defaultCurrencyId) => CurrencyCatalog.fromJson(
  currencyCatalogJson(defaultCurrencyId: defaultCurrencyId),
);

// Shows a screen in the app's theme, right to left on every route.
Widget _app(Widget screen) => MaterialApp(
  theme: AppTheme.light(),
  builder: (_, page) =>
      Directionality(textDirection: TextDirection.rtl, child: page!),
  home: Scaffold(body: SafeArea(child: screen)),
);

// A tall phone, so the whole form is laid out.
void _usePhone(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 2000);
  addTearDown(tester.view.reset);
}

// Opens the document list of a buyer who may create and edit [kind].
Future<void> _openOrders(
  WidgetTester tester,
  _Server server, {
  ScmDocumentKind kind = ScmDocumentKind.orders,
}) async {
  _usePhone(tester);
  await tester.pumpWidget(
    _app(
      ScmDocumentsScreen(
        repository: ScmRepository(server.client),
        kind: kind,
        permissions: const {
          'SCM_ORDERS_MANAGE',
          'SCM_CASH_PURCHASES_CREATE',
          'CUSTODY_EXPENSE_CREATE',
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
}

// The dropdown with [label].
AppSelect<String> _select(WidgetTester tester, String label) =>
    tester.widget<AppSelect<String>>(
      find.byWidgetPredicate(
        (widget) => widget is AppSelect<String> && widget.label == label,
      ),
    );

// The order's currency dropdown.
AppSelect<String> _currencyField(WidgetTester tester) =>
    _select(tester, 'العملة *');

// Picks the first option of the dropdown with [label].
Future<void> _choose(WidgetTester tester, String label) async {
  final select = _select(tester, label);
  select.onChanged(select.options.first.value);
  await tester.pumpAndSettle();
}

// Types into the field with [label].
Future<void> _enter(WidgetTester tester, String label, String value) async {
  final field = find.byWidgetPredicate(
    (widget) => widget is AppTextField && widget.label == label,
  );
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

// One line of 2 × 1,250.75, so the order is worth 2,501.50.
Future<void> _fillOrder(WidgetTester tester) async {
  await _choose(tester, 'المخزن *');
  await tester.tap(find.text('إضافة بند'));
  await tester.pumpAndSettle();
  await _choose(tester, 'الخامة *');
  await _enter(tester, 'الكمية *', '2');
  await _enter(tester, 'سعر الوحدة *', '1250.75');
  await tester.tap(find.text('حفظ البند'));
  await tester.pumpAndSettle();
}

// Leaves every request open until the test answers it.
class _SlowCurrencyRepository extends FakeCurrencyRepository {
  final replies = <Completer<CurrencyCatalog>>[];

  // Hands the test the next reply to complete.
  @override
  Future<CurrencyCatalog> catalog() {
    final reply = Completer<CurrencyCatalog>();
    replies.add(reply);
    return reply.future;
  }
}

// A Saudi company's server at the transport boundary; records what is sent.
class _Server {
  _Server() {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
    client = ApiClient(dio: dio, cookieJar: CookieJar())
      ..companyId = 'company-1';
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          sent.add(options);
          await hold;
          final failed = options.path == '/api/currencies' && currenciesFail;
          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: failed ? 503 : 200,
              data: failed
                  ? {'message': 'تعذر تحميل العملات'}
                  : _reply(options.path.split('?').first, options.method),
            ),
          );
        },
      ),
    );
  }

  late final ApiClient client;
  final sent = <RequestOptions>[];
  Future<void>? hold;
  bool currenciesFail = false;

  // The JSON of the only [method] request to [path].
  Map<String, dynamic> bodyOf(String method, String path) =>
      sent
              .singleWhere(
                (request) => request.method == method && request.path == path,
              )
              .data
          as Map<String, dynamic>;

  // Answers each route with the smallest valid server shape.
  Object _reply(String path, String method) => switch (path) {
    '/api/auth/csrf' => {'headerName': 'X-CSRF', 'token': 'token'},
    '/api/currencies' => currencyCatalogJson(defaultCurrencyId: sarId),
    '/api/scm/options' => {
      'warehouses': [
        {'id': 'warehouse-1', 'name': 'مخزن الرياض'},
      ],
      'materials': [
        {
          'id': 'material-1',
          'code': 'MAT-01',
          'name': 'أسمنت',
          'units': [
            {'id': 'unit-1', 'name': 'طن'},
          ],
        },
      ],
    },
    '/api/scm/purchase-orders' when method == 'GET' => {
      'items': [_orderJson],
      'total': 1,
    },
    '/api/scm/cash-purchases' => {'items': <Object>[], 'total': 0},
    '/api/scm/quotations/items/item-1' => {
      'estimate': {
        'id': 'estimate-1',
        'projectName': 'فيلا الرياض',
        'costCenter': {'id': 'centre-1', 'name': 'فيلا الرياض'},
        'currencyId': sarId,
        'currencyCode': 'SAR',
      },
      'item': {
        'id': 'item-1',
        'description': 'محارة داخلية',
        'unit': {'id': 'm2', 'name': 'م²'},
        'quantity': 500,
        'totalCost': '42750.00',
      },
    },
    '/api/scm/quotations/options' => {
      'contractors': [
        {'id': 'contractor-1', 'name': 'مقاول أ'},
      ],
      'units': [
        {'id': 'm2', 'name': 'م²'},
      ],
    },
    _ => _orderJson,
  };
}

// A draft order in a currency that is no longer offered.
const _orderJson = <String, dynamic>{
  'id': 'order-1',
  'documentNo': 'PO-1',
  'dateTrx': '2026-12-20',
  'status': 'DRAFT',
  'warehouse': {'id': 'warehouse-1', 'name': 'مخزن الرياض'},
  'currencyId': gbpId,
  'currencyCode': 'GBP',
  'totalAmount': '100.00',
  'transportCost': '0.00',
  'lines': [
    {
      'id': 'line-1',
      'material': {'id': 'material-1', 'name': 'أسمنت'},
      'unit': {'id': 'unit-1', 'name': 'طن'},
      'quantity': '1',
      'unitPrice': '100.00',
      'lineTotal': '100.00',
    },
  ],
  'version': 3,
};
