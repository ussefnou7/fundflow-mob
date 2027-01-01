import 'dart:async';
import 'dart:typed_data';

import '../../../core/cache/last_seen_cache.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../domain/custody_models.dart';

class CustodyRepository {
  const CustodyRepository(this._client, {LastSeenCache? cache})
    : _cache = cache;
  final ApiClient _client;

  /// Loads company-specific choices without granting settings management access.
  Future<DirectionOptions> directionOptions() async =>
      DirectionOptions.fromJson(
        requireMap(await _client.get('/settings/cost-directions/options')),
      );

  final LastSeenCache? _cache;

  Future<DashboardData> dashboard() async => DashboardData.fromJson(
    requireMap(await _client.get('/custody/dashboard')),
  );

  Future<CustodyBalance> balance([String? ownerId]) async {
    final suffix = ownerId == null ? '' : '?ownerId=$ownerId';
    final json = requireMap(await _client.get('/custody/balance$suffix'));
    unawaited(_cache?.write('custody-balance::${ownerId ?? ''}', json));
    return CustodyBalance.fromJson(json);
  }

  /// The last balance and first page of movements saved for this owner, so
  /// the screen opens at once while the fresh copy loads.
  Future<(CustodyBalance, PageData<LedgerItem>?, DateTime)?> cachedOpening(
    String? ownerId,
  ) async {
    final cache = _cache;
    if (cache == null) return null;
    // Both saved copies are read at once; each read is a keystore round trip.
    final (balance, moves) = await (
      cache.read('custody-balance::${ownerId ?? ''}'),
      cache.read('custody-ledger-inspection-net::${ownerId ?? ''}'),
    ).wait;
    if (balance?.data is! Map) return null;
    PageData<LedgerItem>? page;
    if (moves?.data case final Map json) {
      final items = (json['items'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) => LedgerItem.fromLedgerRow(Map<String, dynamic>.from(item)),
          )
          .toList();
      page = PageData(items, (json['total'] as num?)?.toInt() ?? items.length);
    }
    return (
      CustodyBalance.fromJson(Map<String, dynamic>.from(balance!.data as Map)),
      page,
      balance.savedAt,
    );
  }

  /// Every employee's current balance (company custody viewers only).
  Future<List<CompanyCustodyBalance>> balances() async =>
      requireList(await _client.get('/custody/balances'))
          .whereType<Map>()
          .map(
            (row) =>
                CompanyCustodyBalance.fromJson(Map<String, dynamic>.from(row)),
          )
          .toList(growable: false);

  /// Loads custody rows, requesting inspection nets for the detailed ledger.
  Future<PageData<LedgerItem>> ledger({
    String? ownerId,
    bool aggregate = false,
    int page = 0,
    int size = 20,
    ExpenseFilterState filters = const ExpenseFilterState(),
  }) async {
    final query = <String, String>{'page': '$page', 'size': '$size'};
    final selectedOwner = aggregate ? filters.ownerId : ownerId;
    if (selectedOwner != null) query['ownerId'] = selectedOwner;
    if (filters.centerId != null) query['centerId'] = filters.centerId!;
    if (filters.categoryId != null) query['categoryId'] = filters.categoryId!;
    if (filters.status != null) query['status'] = filters.status!;
    if (filters.dateFrom != null) query['dateFrom'] = filters.dateFrom!;
    if (filters.dateTo != null) query['dateTo'] = filters.dateTo!;
    if (aggregate && filters.contractorId != null) {
      query['contractorId'] = filters.contractorId!;
    }
    if (aggregate && filters.settled != null) {
      query['settled'] = '${filters.settled}';
    }
    if (aggregate && filters.isSnag != null) {
      query['isSnag'] = '${filters.isSnag}';
    }
    final path = aggregate ? '/custody/expenses/master' : '/custody/ledger';
    final requestQuery = Uri(
      queryParameters: {
        ...query,
        if (!aggregate) 'includeInspectionNet': 'true',
      },
    ).query;
    final json = requireMap(await _client.get('$path?$requestQuery'));
    // Only the plain opening page is worth keeping for next time.
    if (!aggregate &&
        page == 0 &&
        query.keys.every({'page', 'size', 'ownerId'}.contains)) {
      unawaited(
        _cache?.write('custody-ledger-inspection-net::${ownerId ?? ''}', json),
      );
    }
    final items = (json['items'] as List? ?? const []).map((item) {
      final map = Map<String, dynamic>.from(item as Map);
      return aggregate
          ? LedgerItem.fromExpense(map)
          : LedgerItem.fromLedgerRow(map);
    }).toList();
    return PageData(items, (json['total'] as num?)?.toInt() ?? items.length);
  }

  Future<ExpenseFilters> expenseFilters({String? ownerId}) async {
    final suffix = ownerId == null
        ? ''
        : '?${Uri(queryParameters: {'ownerId': ownerId}).query}';
    return ExpenseFilters.fromJson(
      requireMap(await _client.get('/custody/expenses/filters$suffix')),
    );
  }

  /// Whether the active company takes custody invoices only from the cash
  /// invoice («الفاتورة النقدية»); readable by custody entry and review.
  Future<bool> cashInvoiceRequired() async {
    final json = requireMap(
      await _client.get('/settings/financial/cash-invoice'),
    );
    return json['cashInvoiceRequired'] == true;
  }

  Future<ExpenseOptions> expenseOptions({String? ownerId}) async {
    final suffix = ownerId == null
        ? ''
        : '?${Uri(queryParameters: {'ownerId': ownerId}).query}';
    return ExpenseOptions.fromJson(
      requireMap(await _client.get('/custody/options$suffix')),
    );
  }

  /// The categories [centerId] offers a custody expense, for entry and review.
  Future<List<ExpenseReference>> expenseCategories(String centerId) async =>
      offeredCategories(
        requireList(
          await _client.get('/custody/expenses/categories?centerId=$centerId'),
        ),
      );

  Future<LedgerItem> expense(String id) async => LedgerItem.fromExpense(
    requireMap(await _client.get('/custody/expenses/$id')),
  );

  Future<Uint8List> invoiceBytes(String id) async {
    final response = await _client.getBytes('/custody/invoices/$id');
    if (response.statusCode != 200 || response.data == null) {
      throw ApiError.fromResponse(response);
    }
    return Uint8List.fromList(response.data!);
  }

  /// Sends the label selected during review alongside the existing category.
  Future<LedgerItem> editExpense({
    required String? costDirectionId,
    required LedgerItem expense,
    required String categoryId,
    required String description,
  }) async => LedgerItem.fromExpense(
    requireMap(
      await _client.putJson('/custody/expenses/${expense.id}', {
        'centerId': expense.centerId,
        'categoryId': categoryId,
        'description': description.trim(),
        'costDirectionId': costDirectionId,
        'version': expense.version,
      }),
    ),
  );

  Future<LedgerItem> rejectExpense({
    required LedgerItem expense,
    String reason = '',
  }) async => LedgerItem.fromExpense(
    requireMap(
      await _client.postJson('/custody/expenses/${expense.id}/review', {
        'decision': 'REJECTED',
        'reason': reason.trim(),
        'version': expense.version,
      }),
    ),
  );

  Future<LedgerItem> correctExpense({
    required LedgerItem expense,
    required String amount,
    required String entryDate,
    required String reason,
  }) async => LedgerItem.fromExpense(
    requireMap(
      await _client.postJson('/custody/expenses/${expense.id}/correction', {
        'amount': amount,
        'entryDate': entryDate,
        'reason': reason.trim(),
        'version': expense.version,
      }),
    ),
  );

  Future<LedgerItem> setExpenseSnag({
    required LedgerItem expense,
    required bool isSnag,
  }) async => LedgerItem.fromExpense(
    requireMap(
      await _client.postJson('/custody/expenses/${expense.id}/snag', {
        'isSnag': isSnag,
        'version': expense.version,
      }),
    ),
  );

  Future<void> createExpense({
    required String centerId,
    required String categoryId,
    required String amount,
    required String entryDate,
    required String description,
    required String evidenceType,
    String? note,
    String? centerType,
    String? contractorId,
    String? ownerId,
    List<String> invoicePaths = const [],
  }) async {
    final response = await _client.postMultipartFiles(
      '/custody/expenses',
      jsonPartName: 'expense',
      json: {
        'centerId': centerId,
        'categoryId': categoryId,
        'amount': amount,
        'entryDate': entryDate,
        'description': description.trim(),
        'note': note?.trim().isEmpty == true ? null : note?.trim(),
        'centerType': centerType,
        'evidenceType': evidenceType,
        'contractorId': evidenceType == 'CONTRACTOR' ? contractorId : null,
        'ownerId': ownerId,
      },
      filePartName: 'invoices',
      filePaths: invoicePaths,
    );
    requireMap(response);
  }

  Future<List<NamedOption>> requestSites() async =>
      requireList(await _client.get('/custody/requests/sites'))
          .map(
            (item) =>
                NamedOption.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();

  /// One request on its own (GET /api/custody/requests/{id}), for a
  /// notification that points at it.
  Future<CustodyRequestItem> request(String id) async =>
      CustodyRequestItem.fromJson(
        requireMap(await _client.get('/custody/requests/$id')),
      );

  Future<PageData<CustodyRequestItem>> requests({
    int page = 0,
    int size = 20,
    bool unpaid = false,
    bool mine = false,
  }) async {
    final json = requireMap(
      await _client.get(
        '/custody/requests?page=$page&size=$size&unpaid=$unpaid&mine=$mine',
      ),
    );
    final items = (json['items'] as List? ?? const [])
        .map(
          (item) => CustodyRequestItem.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList();
    return PageData(items, (json['total'] as num?)?.toInt() ?? items.length);
  }

  Future<void> createRequest({
    required String centerId,
    required String amount,
    required String description,
  }) async {
    final response = await _client.postJson('/custody/requests', {
      'centerId': centerId,
      'amount': amount,
      'description': description.trim().isEmpty ? null : description.trim(),
    });
    requireMap(response);
  }

  Future<void> reviewRequest({
    required String id,
    required String decision,
    String? reason,
  }) async {
    final response = await _client.postJson('/custody/requests/$id/review', {
      'decision': decision,
      'reason': reason,
    });
    requireMap(response);
  }

  Future<List<NamedOption>> transferRecipients() async =>
      requireList(await _client.get('/custody/transfers/recipients'))
          .map(
            (item) =>
                NamedOption.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();

  Future<PageData<CustodyTransferItem>> transfers({
    int page = 0,
    int size = 20,
    bool pendingOnly = false,
  }) async {
    final json = requireMap(
      await _client.get(
        '/custody/transfers?page=$page&size=$size&pendingOnly=$pendingOnly',
      ),
    );
    final items = (json['items'] as List? ?? const [])
        .map(
          (item) => CustodyTransferItem.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList();
    return PageData(items, (json['total'] as num?)?.toInt() ?? items.length);
  }

  Future<void> createTransfer({
    required String recipientId,
    required String amount,
    required String description,
    required String imagePath,
  }) async {
    final response = await _client.postMultipart(
      '/custody/transfers',
      jsonPartName: 'transfer',
      json: {
        'recipientId': recipientId,
        'amount': amount,
        'description': description.trim().isEmpty ? null : description.trim(),
      },
      filePartName: 'image',
      filePath: imagePath,
    );
    requireMap(response);
  }

  Future<void> receiveTransfer(String id) async {
    requireMap(
      await _client.postJson('/custody/transfers/$id/receive', const {}),
    );
  }
}
