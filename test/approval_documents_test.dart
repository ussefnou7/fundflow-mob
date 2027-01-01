import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/features/workflow/data/workflow_repository.dart';
import 'package:fundflow_mob/features/workflow/domain/approval_document.dart';
import 'package:fundflow_mob/features/workflow/presentation/approvals_screen.dart';

// The documents decided from «طلبات الموافقة» show every item before any decision.
void main() {
  setUpAll(_loadFonts);

  // Opens the inbox with one waiting document of the type, then taps it.
  Future<void> openWaiting(
    WidgetTester tester,
    _Server server, {
    required String docType,
    required Set<String> permissions,
    bool settle = true,
  }) async {
    server.docType = docType;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        builder: (context, page) =>
            Directionality(textDirection: TextDirection.rtl, child: page!),
        home: Scaffold(
          body: SafeArea(
            child: ApprovalsScreen(
              repository: server.repository,
              permissions: permissions,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('مستند ينتظر'));
    // Settling would also run a toast to its end.
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  // Lets the toast's timer end so the test closes cleanly.
  Future<void> finishToasts(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  }

  // The invoice reads its price per item and its transport apart from the total.
  testWidgets('supplier invoice shows its items, then is approved', (
    tester,
  ) async {
    final server = _Server();
    await openWaiting(
      tester,
      server,
      docType: 'SUPPLIER_INVOICE',
      permissions: const {'SCM_ORDERS_APPROVE'},
    );
    expect(find.text('شركة النور للتوريدات'), findsOneWidget);
    expect(find.text('INV-7781'), findsOneWidget);
    expect(find.text('أسمنت بورتلاندي'), findsOneWidget);
    expect(find.text('10.5 طن × 4,000.00'), findsOneWidget);
    expect(find.text('42,000.00'), findsOneWidget);
    expect(find.text('500.00'), findsOneWidget);
    expect(find.text('42,500.00'), findsNWidgets(2));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/approval_supplier_invoice_390x844.png'),
    );

    await tester.tap(find.text('موافقة'));
    await tester.pumpAndSettle();
    expect(
      find.text('فاتورة مورد SI-27/0001 بقيمة 42,500.00 ج.م'),
      findsOneWidget,
    );
    await tester.tap(find.text('تأكيد موافقة'));
    await tester.pumpAndSettle();
    expect(server.actions, ['SUPPLIER_INVOICE/doc-1 APPROVE']);
    expect(find.text('طلبات الموافقة'), findsOneWidget);
    await finishToasts(tester);
  });

  // The amount asked for never reads as the invoice's own total.
  testWidgets('supplier payment shows its treasury and the invoice items', (
    tester,
  ) async {
    final server = _Server();
    await openWaiting(
      tester,
      server,
      docType: 'SUPPLIER_INVOICE_PAYMENT',
      permissions: const {'TREASURY_VIEW', 'TREASURY_APPROVE'},
    );
    expect(find.text('مبلغ السداد'), findsOneWidget);
    expect(find.text('10,000.00'), findsNWidgets(2)); // asked for, and pending
    expect(find.text('الخزنة الرئيسية'), findsOneWidget);
    expect(find.text('42,500.00'), findsNWidgets(2)); // owed, and its total
    expect(find.text('بنود الفاتورة (1)'), findsOneWidget);
    expect(find.text('أسمنت بورتلاندي'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/approval_supplier_payment_390x844.png'),
    );
  });

  // Treasury names need their own permission; the payment still reads.
  testWidgets('a payment says when its treasury may not be read', (
    tester,
  ) async {
    final server = _Server();
    await openWaiting(
      tester,
      server,
      docType: 'SUPPLIER_INVOICE_PAYMENT',
      permissions: const {'SCM_ORDERS_VIEW'},
    );
    expect(find.text('غير متاحة لصلاحياتك'), findsOneWidget);
    expect(server.paths, isNot(contains('/api/treasuries')));
    expect(find.text('موافقة'), findsOneWidget);
  });

  // Both warehouses and the project are named beside the priced items.
  testWidgets('internal supply invoice shows where the goods go', (
    tester,
  ) async {
    await openWaiting(
      tester,
      _Server(),
      docType: 'INTERNAL_SUPPLY_INVOICE',
      permissions: const {'SCM_INTERNAL_SUPPLY_VIEW'},
    );
    expect(find.text('مشروع العاصمة'), findsOneWidget);
    expect(find.text('المخزن الرئيسي'), findsOneWidget);
    expect(find.text('مخزن العاصمة'), findsOneWidget);
    expect(find.text('5 طن × 4,200.1234 · الدور الأول'), findsOneWidget);
    expect(find.text('21,000.62'), findsNWidgets(3));
  });

  // The project's own funds sit beside the amount asked for.
  testWidgets('internal supply payment shows what the project can afford', (
    tester,
  ) async {
    await openWaiting(
      tester,
      _Server(),
      docType: 'INTERNAL_SUPPLY_PAYMENT',
      permissions: const {'SCM_INTERNAL_SUPPLY_APPROVE', 'TREASURY_VIEW'},
    );
    expect(find.text('مبلغ السداد'), findsOneWidget);
    expect(find.text('6,000.00'), findsOneWidget);
    expect(find.text('المتاح من وارد المشروع'), findsOneWidget);
    expect(find.text('7,500.00'), findsOneWidget);
    expect(find.text('أسمنت بورتلاندي'), findsOneWidget);
  });

  // Differences lead the list, signed, because approval posts them.
  testWidgets('stock count leads with the differences', (tester) async {
    await openWaiting(
      tester,
      _Server(),
      docType: 'STOCK_COUNT',
      permissions: const {'SCM_STOCK_VIEW'},
    );
    expect(find.text('مخزن العاصمة'), findsOneWidget);
    expect(find.text('2 من 3'), findsOneWidget);
    expect(find.text('-3'), findsOneWidget);
    expect(find.text('+2.5'), findsOneWidget);
    expect(find.text('الدفتري 100 · الفعلي 97'), findsOneWidget);
    final matching = tester.getTopLeft(find.text('رمل')).dy;
    expect(
      tester.getTopLeft(find.text('أسمنت بورتلاندي')).dy,
      lessThan(matching),
    );
    expect(tester.getTopLeft(find.text('حديد 12 مم')).dy, lessThan(matching));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/approval_stock_count_390x844.png'),
    );
  });

  // A deduction keeps its sign, and a lump sum never pretends to have a cost.
  testWidgets('variation order shows each item and the contract value', (
    tester,
  ) async {
    await openWaiting(
      tester,
      _Server(),
      docType: 'VARIATION_ORDER',
      permissions: const {'CLIENT_CONTRACT_VIEW'},
    );
    expect(find.text('تعديل واجهة المبنى'), findsOneWidget);
    expect(find.text('1,000,000.00'), findsOneWidget);
    expect(find.text('أعمال واجهات · 20 م٢ × 500.00 تكلفة'), findsOneWidget);
    expect(find.text('12,500.00'), findsOneWidget);
    expect(find.text('أعمال دهانات · مبلغ شامل'), findsOneWidget);
    expect(find.text('-2,500.00'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/approval_variation_order_390x844.png'),
    );
  });

  // Reading needs its permission: nothing is requested and nothing is decided.
  testWidgets('a document that may not be read is never opened', (
    tester,
  ) async {
    for (final type in ApprovalDocumentType.values) {
      final server = _Server();
      await openWaiting(
        tester,
        server,
        docType: type.code,
        permissions: const {'WORKFLOW_VIEW_ALL'},
        settle: false,
      );
      expect(find.textContaining('لا تملك صلاحية عرض'), findsOneWidget);
      expect(find.text('موافقة'), findsNothing);
      expect(
        server.paths.every((path) => path.contains('/workflow/inbox')),
        isTrue,
      );
      await finishToasts(tester);
      await tester.pumpWidget(const SizedBox());
    }
  });

  // Half a document is not enough to decide on: the invoice behind it failed.
  testWidgets('no decision is offered until the items are loaded', (
    tester,
  ) async {
    final server = _Server(failing: '/api/scm/supplier-invoices/inv-1');
    await openWaiting(
      tester,
      server,
      docType: 'SUPPLIER_INVOICE_PAYMENT',
      permissions: const {'TREASURY_VIEW', 'TREASURY_APPROVE'},
    );
    expect(find.text('موافقة'), findsNothing);
    expect(find.text('بانتظار قرارك'), findsNothing);
    server.failing = null;
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(find.text('أسمنت بورتلاندي'), findsOneWidget);
    expect(find.text('موافقة'), findsOneWidget);
  });

  // Withheld amounts read as withheld, never as zero.
  testWidgets('hidden amounts are said to be hidden', (tester) async {
    await openWaiting(
      tester,
      _Server(hidesAmounts: true),
      docType: 'SUPPLIER_INVOICE',
      permissions: const {'SCM_ORDERS_VIEW'},
    );
    expect(
      find.text('لا تتيح صلاحياتك عرض مبالغ هذا المستند.'),
      findsOneWidget,
    );
    expect(find.text('10.5'), findsOneWidget);
    expect(find.text('الإجمالي'), findsNothing);
    expect(find.text('0.00'), findsNothing);
  });

  // A refusal from the server leaves the document open with its items.
  testWidgets('a refused decision stays on the document', (tester) async {
    final server = _Server(refusesDecision: true);
    await openWaiting(
      tester,
      server,
      docType: 'STOCK_COUNT',
      permissions: const {'SCM_STOCK_VIEW'},
    );
    await tester.tap(find.text('موافقة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأكيد موافقة'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('تغيّر رصيد'), findsOneWidget);
    expect(find.text('رمل'), findsOneWidget);
    expect(server.actions, isEmpty);
    await finishToasts(tester);
  });
}

/// Loads the app's fonts so the goldens show real text.
Future<void> _loadFonts() async {
  final cairo = FontLoader('Cairo')
    ..addFont(rootBundle.load('assets/fonts/Cairo.ttf'));
  final lucide = FontLoader('packages/lucide_icons_flutter/Lucide')
    ..addFont(
      rootBundle.load('packages/lucide_icons_flutter/assets/lucide.ttf'),
    );
  await Future.wait([cairo.load(), lucide.load()]);
}

/// Answers the real endpoints with the server's own field names.
class _Server {
  _Server({
    this.failing,
    this.hidesAmounts = false,
    this.refusesDecision = false,
  });

  /// The path that answers 503.
  String? failing;
  final bool hidesAmounts, refusesDecision;
  String docType = '';
  final List<String> paths = [], actions = [];

  late final repository = WorkflowRepository(
    ApiClient(dio: _dio(), cookieJar: CookieJar()),
  );

  /// A client whose requests never leave the test.
  Dio _dio() => Dio(BaseOptions(baseUrl: 'http://localhost'))
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final (status, data) = _answer(options);
          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: status,
              data: data,
            ),
          );
        },
      ),
    );

  /// Records the request and picks its answer.
  (int, Object) _answer(RequestOptions options) {
    final path = options.uri.path;
    paths.add(path);
    if (path == failing) return (503, const {});
    if (path.endsWith('/actions')) {
      if (refusesDecision) {
        return (409, {'message': 'تغيّر رصيد أو وحدة خامة بعد بدء الجرد.'});
      }
      actions.add(
        '${path.split('/').reversed.skip(1).take(2).toList().reversed.join('/')}'
        ' ${(options.data as Map)['action']}',
      );
      return (200, _state);
    }
    return switch (path) {
      '/api/auth/csrf' => (
        200,
        {'headerName': 'X-CSRF-TOKEN', 'token': 'test-token'},
      ),
      '/api/workflow/inbox' => (200, _inbox),
      '/api/workflow/inbox/count' => (200, {'count': 1, 'approver': true}),
      '/api/scm/supplier-invoices/doc-1' ||
      '/api/scm/supplier-invoices/inv-1' => (200, _supplierInvoice),
      '/api/scm/supplier-invoice-payments/doc-1' => (200, _payment(10000)),
      '/api/scm/internal-supply-invoices/doc-1' ||
      '/api/scm/internal-supply-invoices/inv-1' => (200, _supplyInvoice),
      '/api/scm/internal-supply-payments/doc-1' => (200, _payment(6000)),
      '/api/scm/stock-counts/doc-1' => (200, _stockCount),
      '/api/scm/stock' => (200, _balances),
      '/api/treasuries' => (
        200,
        [
          {'id': 'treasury-1', 'name': 'الخزنة الرئيسية'},
        ],
      ),
      '/api/variation-orders/doc-1' => (200, _variationOrder),
      '/api/client-contracts/contract-1/variation-orders' => (
        200,
        {'originalValue': 1000000.0, 'currentTotal': 1050000.0},
      ),
      _ when path.startsWith('/api/workflow/') => (200, _state),
      _ => (404, const {}),
    };
  }

  Map<String, dynamic> get _inbox => {
    'items': [
      {
        'docType': docType,
        'docTypeName': 'مستند ينتظر',
        'docId': 'doc-1',
        'title': 'وصف المستند',
        'submittedBy': {'id': 'user-1', 'name': 'أحمد حسن'},
        'submittedAt': '2026-12-30T09:00:00Z',
        'waitingSince': '2026-12-30T09:00:00Z',
      },
    ],
    'total': 1,
    'page': 0,
    'size': 20,
  };

  static const _state = {
    'status': 'PENDING',
    'currentStep': 'اعتماد المدير',
    'actions': [
      {'code': 'APPROVE', 'label': 'موافقة', 'commentRequired': false},
      {'code': 'REJECT', 'label': 'رفض', 'commentRequired': true},
    ],
    'steps': [
      {'name': 'اعتماد المدير', 'status': 'CURRENT'},
    ],
  };

  Map<String, dynamic> _payment(double amount) => {
    'id': 'doc-1',
    'invoiceId': 'inv-1',
    'documentNo': 'SP-27/0001',
    'treasuryId': 'treasury-1',
    'paymentDate': '2026-12-31',
    'amount': amount,
    'notes': 'دفعة أولى',
    'status': 'PENDING',
  };

  Map<String, dynamic> get _supplierInvoice => {
    'documentNo': 'SI-27/0001',
    'dateTrx': '2026-12-28',
    'supplierInvoiceNo': 'INV-7781',
    'dueDate': '2027-01-28',
    'supplier': {'id': 's', 'name': 'شركة النور للتوريدات'},
    'costCenter': {'id': 'c', 'name': 'مشروع العاصمة'},
    'warehouse': {'id': 'w', 'name': 'مخزن العاصمة'},
    'status': 'SUBMITTED',
    'currencyCode': 'EGP',
    'totalAmount': hidesAmounts ? null : 42500.0,
    'paidAmount': hidesAmounts ? null : 0.0,
    'pendingAmount': hidesAmounts ? null : 10000.0,
    'outstandingAmount': hidesAmounts ? null : 42500.0,
    'transportCost': hidesAmounts ? null : 500.0,
    'lines': [
      {
        'material': {'id': 'm1', 'name': 'أسمنت بورتلاندي'},
        'unit': {'id': 'u1', 'name': 'طن'},
        'quantity': 10.5,
        'unitPrice': hidesAmounts ? null : 4000.0,
        'lineTotal': hidesAmounts ? null : 42000.0,
      },
    ],
  };

  static const _supplyInvoice = {
    'documentNo': 'IS-27/0001',
    'dateTrx': '2026-12-28',
    'sourceWarehouse': {'id': 'w0', 'name': 'المخزن الرئيسي'},
    'projectWarehouse': {'id': 'w', 'name': 'مخزن العاصمة'},
    'project': {'id': 'c', 'name': 'مشروع العاصمة'},
    'submittedBy': {'id': 'u', 'name': 'أحمد حسن'},
    'status': 'SUBMITTED',
    'currencyCode': 'EGP',
    'totalAmount': 21000.62,
    'paidAmount': 0.0,
    'pendingAmount': 0.0,
    'outstandingAmount': 21000.62,
    'paymentLimit': {'availableAmount': 7500.0},
    'lines': [
      {
        'material': {'id': 'm1', 'name': 'أسمنت بورتلاندي'},
        'unit': {'id': 'u1', 'name': 'طن'},
        'quantity': 5.0,
        'unitPrice': 4200.1234,
        'lineTotal': 21000.62,
        'notes': 'الدور الأول',
      },
    ],
  };

  static const _stockCount = {
    'count': {
      'warehouseId': 'w',
      'documentNo': 'COUNT-27/0001',
      'dateTrx': '2026-12-30',
      'status': 'SUBMITTED',
    },
    'lines': [
      {
        'materialId': 'm3',
        'bookQuantity': '40.000000',
        'actualQuantity': '40.000000',
        'difference': '0.000000',
      },
      {
        'materialId': 'm1',
        'bookQuantity': '100.000000',
        'actualQuantity': '97.000000',
        'difference': '-3.000000',
      },
      {
        'materialId': 'm2',
        'bookQuantity': '10.000000',
        'actualQuantity': '12.500000',
        'difference': '2.500000',
      },
    ],
  };

  static const _balances = [
    {
      'warehouse': {'id': 'w', 'name': 'مخزن العاصمة'},
      'material': {'id': 'm1', 'name': 'أسمنت بورتلاندي'},
      'baseUnit': {'id': 'u1', 'name': 'طن'},
    },
    {
      'warehouse': {'id': 'w', 'name': 'مخزن العاصمة'},
      'material': {'id': 'm2', 'name': 'حديد 12 مم'},
      'baseUnit': {'id': 'u1', 'name': 'طن'},
    },
    {
      'warehouse': {'id': 'w', 'name': 'مخزن العاصمة'},
      'material': {'id': 'm3', 'name': 'رمل'},
      'baseUnit': {'id': 'u2', 'name': 'م٣'},
    },
  ];

  static const _variationOrder = {
    'contractId': 'contract-1',
    'number': 'VO-01',
    'reason': 'تعديل واجهة المبنى',
    'quotationReference': 'Q-55',
    'status': 'PENDING',
    'totalAmount': 10000.0,
    'submittedAt': '2026-12-30T09:00:00Z',
    'submittedByName': 'أحمد حسن',
    'items': [
      {
        'description': 'كسوة حجر',
        'workGroupName': 'أعمال واجهات',
        'pricingMethod': 'DRY_COST',
        'unitName': 'م٢',
        'quantity': 20.0,
        'unitCost': 500.0,
        'saleAmount': 12500.0,
      },
      {
        'description': 'خصم دهان الواجهة',
        'workGroupName': 'أعمال دهانات',
        'pricingMethod': 'LUMP_SUM',
        'saleAmount': -2500.0,
      },
    ],
  };
}
