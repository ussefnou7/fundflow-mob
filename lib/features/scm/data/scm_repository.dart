import '../../../core/currency/currency_repository.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../../custody/domain/custody_models.dart';
import '../domain/scm_models.dart';
import 'quotation_repository.dart';

class ScmRepository {
  const ScmRepository(this._client);

  final ApiClient _client;

  /// The quotations on estimate items, through the same company-scoped client.
  QuotationRepository get quotations => QuotationRepository(_client);

  /// The currencies a purchase order can be in, through the same client.
  CurrencyRepository get currencies => CurrencyRepository(_client);

  /// One page of a document type, narrowed on the server by status and
  /// warehouse when given.
  Future<ScmPage<ScmDocumentSummary>> documents(
    ScmDocumentKind kind, {
    int page = 0,
    int size = 20,
    String? status,
    String? warehouseId,
  }) async {
    final query = Uri(
      queryParameters: {
        'page': '$page',
        'size': '$size',
        'status': ?status,
        'warehouseId': ?warehouseId,
      },
    ).query;
    final json = requireMap(await _client.get('${kind.path}?$query'));
    return ScmPage(
      items: (json['items'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) =>
                ScmDocumentSummary.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(growable: false),
      total: (json['total'] as num?)?.toInt() ?? 0,
      page: (json['page'] as num?)?.toInt() ?? page,
      size: (json['size'] as num?)?.toInt() ?? size,
    );
  }

  Future<ScmDocumentDetail> document(ScmDocumentKind kind, String id) async =>
      ScmDocumentDetail.fromJson(
        requireMap(await _client.get('${kind.path}/$id')),
      );

  Future<ScmOptions> options() async =>
      ScmOptions.fromJson(requireMap(await _client.get('/scm/options')));

  Future<List<ScmCatalogMaterial>> materials({
    required bool catalogAccess,
  }) async {
    if (!catalogAccess) {
      final values = await options();
      return values.materials
          .map(ScmCatalogMaterial.fromOption)
          .toList(growable: false);
    }
    return requireList(await _client.get('/settings/materials'))
        .whereType<Map>()
        .map(
          (item) =>
              ScmCatalogMaterial.fromJson(Map<String, dynamic>.from(item)),
        )
        .toList(growable: false);
  }

  /// Every active unit.
  Future<List<ScmRef>> units() => _everyActive('/settings/units');

  /// Every active cost centre of the open company; needs SETTINGS_VIEW.
  Future<List<ScmRef>> costCenters() => _everyActive('/settings/cost-centers');

  /// Reads a settings list to its end; it answers in pages of at most 100.
  Future<List<ScmRef>> _everyActive(String path) async {
    final records = <ScmRef>[];
    for (var page = 0; ; page++) {
      final body = requireMap(
        await _client.get('$path?active=true&page=$page&size=100'),
      );
      final items = (body['items'] as List? ?? const []).whereType<Map>();
      records.addAll(items.map(ScmRef.fromJson));
      final total = (body['total'] as num?)?.toInt() ?? records.length;
      if (items.isEmpty || records.length >= total) return records;
    }
  }

  Future<ScmCatalogMaterial> saveMaterial({
    ScmCatalogMaterial? material,
    required String code,
    required String name,
    required String unitId,
    String? description,
    required bool active,
  }) async {
    final body = {
      'code': code.trim(),
      'name': name.trim(),
      'unitId': unitId,
      if (description?.trim().isNotEmpty == true)
        'description': description!.trim(),
      'active': active,
      if (material != null) 'version': material.version,
    };
    final response = material == null
        ? await _client.postJson('/settings/materials', body)
        : await _client.putJson('/settings/materials/${material.id}', body);
    return ScmCatalogMaterial.fromJson(requireMap(response));
  }

  Future<ScmCatalogMaterial> saveMaterialConversion({
    required ScmCatalogMaterial material,
    ScmMaterialConversion? conversion,
    required String unitId,
    required String conversionToBase,
    String? purchaseIncrement,
    String? notes,
  }) async => ScmCatalogMaterial.fromJson(
    requireMap(
      await _client
          .putJson('/settings/materials/${material.id}/units/$unitId', {
            'conversionToBase': conversionToBase,
            if (purchaseIncrement?.trim().isNotEmpty == true)
              'purchaseIncrement': purchaseIncrement!.trim(),
            if (notes?.trim().isNotEmpty == true) 'notes': notes!.trim(),
            if (conversion != null) 'version': conversion.version,
          }),
    ),
  );

  Future<void> deleteMaterialConversion({
    required ScmCatalogMaterial material,
    required ScmMaterialConversion conversion,
  }) async {
    await _client.delete(
      '/settings/materials/${material.id}/units/${conversion.unit.id}'
      '?version=${conversion.version}',
    );
  }

  Future<ScmDocumentDetail> createRequest({
    required String warehouseId,
    required String date,
    String? needDate,
    String? notes,
    required List<Map<String, dynamic>> lines,
  }) async => ScmDocumentDetail.fromJson(
    requireMap(
      await _client.postJson('/scm/purchase-requests', {
        'warehouseId': warehouseId,
        'dateTrx': date,
        'needDate': ?needDate,
        if (notes?.trim().isNotEmpty == true) 'notes': notes!.trim(),
        'lines': lines,
      }),
    ),
  );

  Future<ScmDocumentDetail> updateRequest({
    required String id,
    required int version,
    required String warehouseId,
    required String date,
    String? needDate,
    String? notes,
    required List<Map<String, dynamic>> lines,
  }) async => ScmDocumentDetail.fromJson(
    requireMap(
      await _client.putJson('/scm/purchase-requests/$id', {
        'version': version,
        'warehouseId': warehouseId,
        'dateTrx': date,
        'needDate': ?needDate,
        if (notes?.trim().isNotEmpty == true) 'notes': notes!.trim(),
        'lines': lines,
      }),
    ),
  );

  Future<ScmDocumentDetail> submitRequest(String id, int version) async =>
      ScmDocumentDetail.fromJson(
        requireMap(
          await _client.postJson('/scm/purchase-requests/$id/submit', {
            'version': version,
          }),
        ),
      );

  /// Saves a draft purchase order in the currency chosen on the form.
  Future<ScmDocumentDetail> createOrder({
    required String warehouseId,
    required String date,
    String? supplierId,
    String? receiverId,
    String? deliveryDate,
    required String currencyId,
    String transportCost = '0',
    String? notes,
    required List<Map<String, dynamic>> lines,
  }) async => ScmDocumentDetail.fromJson(
    requireMap(
      await _client.postJson('/scm/purchase-orders', {
        'warehouseId': warehouseId,
        'dateTrx': date,
        'supplierId': ?supplierId,
        'receiverId': ?receiverId,
        'deliveryDate': ?deliveryDate,
        'currencyId': currencyId,
        'transportCost': transportCost,
        if (notes?.trim().isNotEmpty == true) 'notes': notes!.trim(),
        'lines': lines,
      }),
    ),
  );

  /// Replaces a draft purchase order, refused when [version] is out of date.
  Future<ScmDocumentDetail> updateOrder({
    required String id,
    required int version,
    required String warehouseId,
    required String date,
    String? supplierId,
    String? receiverId,
    String? deliveryDate,
    required String currencyId,
    String transportCost = '0',
    String? notes,
    required List<Map<String, dynamic>> lines,
  }) async => ScmDocumentDetail.fromJson(
    requireMap(
      await _client.putJson('/scm/purchase-orders/$id', {
        'version': version,
        'warehouseId': warehouseId,
        'dateTrx': date,
        'supplierId': ?supplierId,
        'receiverId': ?receiverId,
        'deliveryDate': ?deliveryDate,
        'currencyId': currencyId,
        'transportCost': transportCost,
        if (notes?.trim().isNotEmpty == true) 'notes': notes!.trim(),
        'lines': lines,
      }),
    ),
  );

  Future<ScmDocumentDetail> updateReceipt({
    required String id,
    required int version,
    required String date,
    String? supplierDeliveryNo,
    String? notes,
    required List<Map<String, dynamic>> lines,
  }) async => ScmDocumentDetail.fromJson(
    requireMap(
      await _client.putJson('/scm/receipts/$id', {
        'version': version,
        'dateTrx': date,
        if (supplierDeliveryNo?.trim().isNotEmpty == true)
          'supplierDeliveryNo': supplierDeliveryNo!.trim(),
        if (notes?.trim().isNotEmpty == true) 'notes': notes!.trim(),
        'lines': lines,
      }),
    ),
  );

  /// Rejects a posted cash invoice: its custody line is rejected and its
  /// goods leave the warehouse (POST /api/scm/cash-purchases/{id}/reject).
  Future<void> rejectCashPurchase(String id, String reason) async {
    await _client.postJson('/scm/cash-purchases/$id/reject', {
      'reason': reason,
    });
  }

  /// The categories [centerId] offers a cash invoice: the custody's own list,
  /// since the invoice is paid from the buyer's custody.
  Future<List<ExpenseReference>> cashPurchaseCategories(
    String centerId,
  ) async => offeredCategories(
    requireList(
      await _client.get('/custody/expenses/categories?centerId=$centerId'),
    ),
  );

  Future<ScmDocumentDetail> createCashPurchase({
    required String warehouseId,
    required String date,
    required String categoryId,
    String? supplierId,
    String? supplierName,
    String? invoiceNo,
    String transportCost = '0',
    String? notes,
    required List<Map<String, dynamic>> lines,
    List<String> imagePaths = const [],
  }) async => ScmDocumentDetail.fromJson(
    requireMap(
      await _client.postMultipartFiles(
        '/scm/cash-purchases',
        jsonPartName: 'purchase',
        filePartName: 'images',
        filePaths: imagePaths,
        json: {
          'warehouseId': warehouseId,
          'dateTrx': date,
          'categoryId': categoryId,
          'supplierId': ?supplierId,
          if (supplierName?.trim().isNotEmpty == true)
            'supplierName': supplierName!.trim(),
          if (invoiceNo?.trim().isNotEmpty == true)
            'invoiceNo': invoiceNo!.trim(),
          'transportCost': transportCost,
          if (notes?.trim().isNotEmpty == true) 'notes': notes!.trim(),
          'lines': lines,
        },
      ),
    ),
  );

  Future<ScmDocumentDetail> submitOrder(String id, int version) async =>
      ScmDocumentDetail.fromJson(
        requireMap(
          await _client.postJson('/scm/purchase-orders/$id/submit', {
            'version': version,
          }),
        ),
      );

  Future<ScmDocumentDetail> confirmReceipt(String id, int version) async =>
      ScmDocumentDetail.fromJson(
        requireMap(
          await _client.postJson('/scm/receipts/$id/confirm', {
            'version': version,
          }),
        ),
      );

  Future<List<ScmStockBalance>> stock() async =>
      requireList(await _client.get('/scm/stock'))
          .whereType<Map>()
          .map((item) {
            return ScmStockBalance.fromJson(Map<String, dynamic>.from(item));
          })
          .toList(growable: false);

  /// Adds a supplier to the open company; needs SCM_SUPPLIERS_MANAGE.
  Future<void> createSupplier({
    required String code,
    required String name,
    String contactName = '',
    String phone = '',
    String taxNo = '',
    String commercialNo = '',
    String address = '',
    String notes = '',
  }) async => requireMap(
    await _client.postJson('/scm/suppliers', {
      'code': code.trim(),
      'name': name.trim(),
      'contactName': _orNull(contactName),
      'phone': _orNull(phone),
      'taxNo': _orNull(taxNo),
      'commercialNo': _orNull(commercialNo),
      'address': _orNull(address),
      'notes': _orNull(notes),
    }),
  );

  /// Adds a cost centre's warehouse; needs SCM_SETTINGS_MANAGE. An empty code
  /// or name takes the centre's own.
  Future<void> createWarehouse({
    required String costCenterId,
    String code = '',
    String name = '',
    String? keeperId,
  }) async => requireMap(
    await _client.postJson('/scm/warehouses', {
      'costCenterId': costCenterId,
      'code': _orNull(code),
      'name': _orNull(name),
      'keeperId': keeperId,
    }),
  );

  /// An optional field left blank is sent as empty, not as spaces.
  String? _orNull(String text) => text.trim().isEmpty ? null : text.trim();

  Future<List<ScmDirectoryEntry>> directory(ScmDirectoryKind kind) async {
    final path = kind == ScmDirectoryKind.warehouses
        ? '/scm/warehouses'
        : '/scm/suppliers';
    return requireList(await _client.get(path))
        .whereType<Map>()
        .map(
          (item) =>
              ScmDirectoryEntry.fromJson(Map<String, dynamic>.from(item), kind),
        )
        .toList(growable: false);
  }
}
