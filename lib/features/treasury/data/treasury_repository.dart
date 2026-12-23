import 'dart:async';

import '../../../core/cache/last_seen_cache.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../domain/treasury_models.dart';
import '../../custody/domain/custody_models.dart';

class TreasuryRepository {
  const TreasuryRepository(this._client, {LastSeenCache? cache})
    : _cache = cache;
  final ApiClient _client;

  /// Loads company-specific choices without granting settings management access.
  Future<DirectionOptions> directionOptions() async =>
      DirectionOptions.fromJson(
        requireMap(await _client.get('/settings/cost-directions/options')),
      );

  final LastSeenCache? _cache;

  Future<List<TreasuryAccount>> list() async {
    final json = requireList(await _client.get('/treasuries'));
    unawaited(_cache?.write('treasuries', json));
    return json
        .map(
          (item) =>
              TreasuryAccount.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
  }

  Future<(List<TreasuryAccount>, DateTime)?> cachedList() async {
    final cached = await _cache?.read('treasuries');
    if (cached?.data case final List data) {
      return (
        data
            .whereType<Map>()
            .map(
              (item) =>
                  TreasuryAccount.fromJson(Map<String, dynamic>.from(item)),
            )
            .toList(growable: false),
        cached!.savedAt,
      );
    }
    return null;
  }

  /// The balance split (GET /api/treasuries/{id}/balances).
  Future<TreasuryBalances> balances(String treasuryId) async =>
      TreasuryBalances.fromJson(
        requireMap(await _client.get('/treasuries/$treasuryId/balances')),
      );

  /// One movement on its own (GET /api/treasuries/movements/{id}), for a
  /// notification that points at it.
  Future<TreasuryMovement> movement(String id) async =>
      TreasuryMovement.fromJson(
        requireMap(await _client.get('/treasuries/movements/$id')),
      );

  Future<TreasuryMovementPage> movements({
    required String treasuryId,
    String status = '',
    int page = 0,
    int size = 20,
  }) async {
    final query = Uri(
      queryParameters: {
        'treasuryId': treasuryId,
        if (status.isNotEmpty) 'status': status,
        'page': '$page',
        'size': '$size',
      },
    ).query;
    final json = requireMap(await _client.get('/treasuries/movements?$query'));
    // Only the plain opening page is read back (the screen's first paint);
    // writing every page and filter only costs keystore round trips.
    if (page == 0 && status.isEmpty) {
      unawaited(_cache?.write('treasury-movements::$query', json));
    }
    return TreasuryMovementPage.fromJson(json);
  }

  /// «دفعات المقاولين»: treasury payments to a contractor, from every
  /// treasury (GET /api/treasuries/movements?contractorPayments=true).
  Future<TreasuryMovementPage> contractorPayments({
    String status = '',
    int page = 0,
    int size = 20,
  }) async {
    final query = Uri(
      queryParameters: {
        'contractorPayments': 'true',
        if (status.isNotEmpty) 'status': status,
        'page': '$page',
        'size': '$size',
      },
    ).query;
    return TreasuryMovementPage.fromJson(
      requireMap(await _client.get('/treasuries/movements?$query')),
    );
  }

  Future<(TreasuryMovementPage, DateTime)?> cachedMovements({
    required String treasuryId,
    String status = '',
    int page = 0,
    int size = 20,
  }) async {
    final query = Uri(
      queryParameters: {
        'treasuryId': treasuryId,
        if (status.isNotEmpty) 'status': status,
        'page': '$page',
        'size': '$size',
      },
    ).query;
    final cached = await _cache?.read('treasury-movements::$query');
    if (cached?.data case final Map data) {
      return (
        TreasuryMovementPage.fromJson(Map<String, dynamic>.from(data)),
        cached!.savedAt,
      );
    }
    return null;
  }

  Future<DirectExpenseOptions> expenseOptions() async =>
      DirectExpenseOptions.fromJson(
        requireMap(await _client.get('/treasuries/expense-options')),
      );

  Future<TreasuryLedgerPage> ledger({
    required String treasuryId,
    String direction = '',
    int page = 0,
    int size = 20,
  }) async {
    final query = Uri(
      queryParameters: {
        if (direction.isNotEmpty) 'direction': direction,
        'page': '$page',
        'size': '$size',
      },
    ).query;
    return TreasuryLedgerPage.fromJson(
      requireMap(
        await _client.get('/financial-accounts/$treasuryId/ledger?$query'),
      ),
    );
  }

  Future<TreasuryLedgerSummary> ledgerSummary({
    required String treasuryId,
  }) async => TreasuryLedgerSummary.fromJson(
    requireMap(
      await _client.get('/financial-accounts/$treasuryId/ledger/summary'),
    ),
  );

  Future<IntercompanyLoanPage> loans({int page = 0, int size = 20}) async {
    final query = Uri(
      queryParameters: {'page': '$page', 'size': '$size'},
    ).query;
    return IntercompanyLoanPage.fromJson(
      requireMap(await _client.get('/intercompany/loans?$query')),
    );
  }

  Future<IntercompanyOptions> intercompanyOptions() async =>
      IntercompanyOptions.fromJson(
        requireMap(await _client.get('/intercompany/options')),
      );

  Future<IntercompanyTransferPage> contributions({
    int page = 0,
    int size = 20,
  }) async {
    final query = Uri(
      queryParameters: {
        'purpose': 'CONTRIBUTION',
        'page': '$page',
        'size': '$size',
      },
    ).query;
    return IntercompanyTransferPage.fromJson(
      requireMap(await _client.get('/intercompany/transfers?$query')),
    );
  }

  /// The first page of the active company's active projects matching [query]
  /// by code or name, for naming the project of a loan it sends. The server
  /// lists only the active company's centres.
  Future<List<({String id, String code, String name})>> loanProjects({
    String query = '',
  }) async {
    final params = Uri(
      queryParameters: {
        'active': 'true',
        'type': 'PROJECT',
        'q': query.trim(),
        'page': '0',
        'size': '20',
      },
    ).query;
    final page = requireMap(
      await _client.get('/settings/cost-centers?$params'),
    );
    return (page['items'] as List? ?? const [])
        .whereType<Map>()
        .map(
          (item) => (
            id: item['id'].toString(),
            code: item['code']?.toString() ?? '',
            name: item['name']?.toString() ?? '',
          ),
        )
        .toList(growable: false);
  }

  /// Records a transfer between two companies. [loanCostCenterId] is the
  /// lender's own project, sent only with a loan payout the lender executes.
  Future<void> createIntercompanyTransfer({
    required String mode,
    required String fromCompanyId,
    required String toCompanyId,
    required String? fromTreasuryId,
    required String toTreasuryId,
    required String? fromAmount,
    required String? toAmount,
    required String purpose,
    required String entryDate,
    required String description,
    String? loanId,
    String? loanCostCenterId,
  }) async {
    requireMap(
      await _client.postJson('/intercompany/transfers', {
        'mode': mode,
        'fromCompanyId': fromCompanyId,
        'toCompanyId': toCompanyId,
        'fromTreasuryId': mode == 'EXECUTE' ? fromTreasuryId : null,
        'toTreasuryId': toTreasuryId,
        'fromAmount': mode == 'EXECUTE' ? fromAmount : null,
        'toAmount': toAmount,
        'purpose': purpose,
        'loanId': purpose == 'LOAN_REPAYMENT' ? loanId : null,
        'entryDate': entryDate,
        'description': description.trim().isEmpty ? null : description.trim(),
        'loanCostCenterId': loanCostCenterId,
      }),
    );
  }

  Future<void> reverseIntercompanyTransfer({
    required String transferId,
    required String entryDate,
    required String reason,
  }) async {
    requireMap(
      await _client.postJson('/intercompany/transfers/$transferId/reverse', {
        'entryDate': entryDate,
        'reason': reason.trim(),
      }),
    );
  }

  Future<void> reverseOperation({
    required String operationId,
    required String entryDate,
    required String reason,
  }) async {
    requireMap(
      await _client.postJson('/treasuries/operations/$operationId/reverse', {
        'entryDate': entryDate,
        'reason': reason.trim(),
      }),
    );
  }

  Future<void> createMovement({
    required String treasuryId,
    required String type,
    required String amount,
    required String entryDate,
    required String description,
    String? method,
    String? recipientId,
    String? destinationTreasuryId,
    String? custodyRequestId,
    String? centerId,
    String? depositKind,
  }) async {
    requireMap(
      await _client.postJson('/treasuries/$treasuryId/movements', {
        'type': type,
        'amount': amount,
        'entryDate': entryDate,
        'description': description.trim().isEmpty ? null : description.trim(),
        'method': type == 'CORRECTION' ? null : method,
        'recipientId': type == 'CUSTODY_FUNDING' ? recipientId : null,
        'destinationTreasuryId': type == 'TREASURY_TRANSFER'
            ? destinationTreasuryId
            : null,
        'custodyRequestId': type == 'CUSTODY_FUNDING' ? custodyRequestId : null,
        'centerId': type == 'DEPOSIT' ? centerId : null,
        'depositKind': type == 'DEPOSIT' ? depositKind : null,
      }),
    );
  }

  /// Lists main categories and children once, with parent names to disambiguate children.
  Future<List<ExpenseReference>> invoiceCategories(String centerId) async {
    final data = requireList(
      await _client.get('/treasuries/expense-categories?centerId=$centerId'),
    );
    final categories = data
        .whereType<Map>()
        .map(
          (item) => ExpenseReference.fromJson(Map<String, dynamic>.from(item)),
        )
        .toList();
    final names = {for (final item in categories) item.id: item.name};
    return [
      for (final item in categories)
        ExpenseReference(
          id: item.id,
          code: item.code,
          name: item.parentId == null
              ? item.name
              : '${names[item.parentId]} / ${item.name}',
        ),
    ];
  }

  /// Contractor payments have no invoice category or reporting direction.
  Future<void> createDirectExpense({
    required String treasuryId,
    required String amount,
    required String entryDate,
    required String description,
    required String method,
    required String centerId,
    String? categoryId,
    String? costDirectionId,
    required String evidenceType,
    String? contractorId,
    List<String> invoicePaths = const [],
  }) async {
    requireMap(
      await _client.postMultipartFiles(
        '/treasuries/$treasuryId/direct-expenses',
        jsonPartName: 'movement',
        json: {
          'amount': amount,
          'entryDate': entryDate,
          'description': description.trim(),
          'method': method,
          'centerId': centerId,
          if (evidenceType == 'INVOICE') 'categoryId': categoryId,
          if (evidenceType == 'INVOICE') 'costDirectionId': costDirectionId,
          'evidenceType': evidenceType,
          'contractorId': evidenceType == 'CONTRACTOR' ? contractorId : null,
        },
        filePartName: 'invoices',
        filePaths: invoicePaths,
      ),
    );
  }

  Future<void> returnFromCustody({
    required String treasuryId,
    required String ownerId,
    required String amount,
    required String entryDate,
    required String description,
    required String method,
  }) async {
    requireMap(
      await _client.postJson('/treasuries/$treasuryId/returns', {
        'ownerId': ownerId,
        'amount': amount,
        'entryDate': entryDate,
        'description': description.trim(),
        'method': method,
      }),
    );
  }

  Future<void> review(
    TreasuryMovement movement,
    String decision, {
    String? reason,
  }) async {
    requireMap(
      await _client.postJson('/treasuries/movements/${movement.id}/review', {
        'decision': decision,
        'version': movement.version,
        'reason': reason?.trim().isEmpty == true ? null : reason?.trim(),
      }),
    );
  }
}
