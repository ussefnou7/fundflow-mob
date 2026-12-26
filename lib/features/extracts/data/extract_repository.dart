import 'dart:async';

import '../../../core/cache/last_seen_cache.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_page.dart';
import '../../../core/network/api_error.dart';
import '../../../core/format/exact_decimal.dart';
import '../domain/client_payment_models.dart';
import '../domain/extract_models.dart';

class ExtractRepository {
  const ExtractRepository(this._client, {LastSeenCache? cache})
    : _cache = cache;

  final ApiClient _client;
  final LastSeenCache? _cache;

  Future<ExtractOptions> options() async => ExtractOptions.fromJson(
    requireMap(await _client.get('/contractor-extracts/options')),
  );

  /// Every line type of the active company, stopped ones and the settlement
  /// included (GET /api/settings/extracts/line-types).
  Future<List<ExtractLineType>> lineTypes() async => [
    for (final json in requireList(
      await _client.get('/settings/extracts/line-types'),
    ))
      ExtractLineType.fromJson(json as Map<String, dynamic>),
  ];

  /// Adds a type under one of the fixed behaviours; [billsClient] counts on a
  /// deduction only, the server keeps a work type on the client's side.
  Future<ExtractLineType> createLineType({
    required String code,
    required String name,
    required String behaviour,
    required bool billsClient,
  }) async => ExtractLineType.fromJson(
    requireMap(
      await _client.postJson('/settings/extracts/line-types', {
        'code': code.trim(),
        'name': name.trim(),
        'behaviour': behaviour,
        'billsClient': billsClient,
      }),
    ),
  );

  /// Saves an edit on the version that was read; the behaviour never changes.
  Future<ExtractLineType> updateLineType({
    required ExtractLineType current,
    required String code,
    required String name,
    required bool billsClient,
    required bool active,
  }) async => ExtractLineType.fromJson(
    requireMap(
      await _client.putJson('/settings/extracts/line-types/${current.id}', {
        'code': code.trim(),
        'name': name.trim(),
        'billsClient': billsClient,
        'active': active,
        'version': current.version,
      }),
    ),
  );

  /// The active company's operation switches; version -1 means never saved.
  Future<ExtractOperationSettings> operationSettings() async =>
      ExtractOperationSettings.fromJson(
        requireMap(await _client.get('/settings/extracts/operations')),
      );

  /// Saves the three switches together on the version that was read.
  Future<ExtractOperationSettings> saveOperationSettings(
    ExtractOperationSettings settings,
  ) async => ExtractOperationSettings.fromJson(
    requireMap(
      await _client.putJson('/settings/extracts/operations', {
        'settlementEnabled': settings.settlementEnabled,
        'twoPricesEnabled': settings.twoPricesEnabled,
        'marginCollectedEnabled': settings.marginCollectedEnabled,
        'version': settings.version,
      }),
    ),
  );

  /// One page of extracts, newest first (GET /api/contractor-extracts). The
  /// filters, [waiting] (something to approve), [status] (one approval
  /// status), [paymentState] and the [search] text run on the server, which
  /// leaves the lines out. Only the plain opening page is saved for the next
  /// first paint.
  Future<ApiPage<ContractorExtract>> page({
    String? contractorId,
    String? centerId,
    bool waiting = false,
    String? status,
    String? paymentState,
    String search = '',
    int page = 0,
    int size = 20,
  }) async {
    final query = _pageQuery(
      contractorId: contractorId,
      centerId: centerId,
      waiting: waiting,
      status: status,
      paymentState: paymentState,
      search: search,
      page: page,
      size: size,
    );
    final json = requireMap(
      await _client.get(
        '/contractor-extracts?${Uri(queryParameters: query).query}',
      ),
    );
    final opening =
        page == 0 && query.keys.every({'summary', 'page', 'size'}.contains);
    if (opening) {
      unawaited(
        _cache?.write('extracts::${Uri(queryParameters: query).query}', json),
      );
    }
    return ApiPage.fromJson(json, ContractorExtract.fromJson);
  }

  /// The saved opening page of [size] rows and when it was saved, if any.
  Future<(ApiPage<ContractorExtract>, DateTime)?> cachedOpeningPage({
    int size = 20,
  }) async {
    final query = _pageQuery(page: 0, size: size);
    final cached = await _cache?.read(
      'extracts::${Uri(queryParameters: query).query}',
    );
    if (cached?.data case final Map data) {
      return (
        ApiPage.fromJson(
          Map<String, dynamic>.from(data),
          ContractorExtract.fromJson,
        ),
        cached!.savedAt,
      );
    }
    return null;
  }

  // Builds the list's query string, leaving out the filters that are not set.
  static Map<String, String> _pageQuery({
    String? contractorId,
    String? centerId,
    bool waiting = false,
    String? status,
    String? paymentState,
    String search = '',
    required int page,
    required int size,
  }) => {
    if (contractorId != null && contractorId.isNotEmpty)
      'contractorId': contractorId,
    if (centerId != null && centerId.isNotEmpty) 'centerId': centerId,
    if (waiting) 'waiting': 'true',
    if (status != null && status.isNotEmpty) 'status': status,
    if (paymentState != null && paymentState.isNotEmpty)
      'paymentState': paymentState,
    if (search.trim().isNotEmpty) 'q': search.trim(),
    'summary': 'true',
    'page': '$page',
    'size': '$size',
  };

  Future<ContractorExtract> get(String id) async => ContractorExtract.fromJson(
    requireMap(await _client.get('/contractor-extracts/$id')),
  );

  Future<ContractorExtract> create({
    required String contractorId,
    required String centerId,
    required String extractDate,
    required List<ExtractLineInput> items,
    String? note,
  }) async {
    return ContractorExtract.fromJson(
      requireMap(
        await _client.postJson('/contractor-extracts', {
          'contractorId': contractorId,
          'centerId': centerId,
          'extractDate': extractDate,
          'note': note?.trim().isEmpty == true ? null : note?.trim(),
          'items': items.map((item) => item.toJson()).toList(),
        }),
      ),
    );
  }

  Future<ContractorExtract> update({
    required ContractorExtract extract,
    required String extractDate,
    required List<ExtractLineInput> items,
    String? note,
  }) async => ContractorExtract.fromJson(
    requireMap(
      await _client.putJson('/contractor-extracts/${extract.id}', {
        'contractorId': extract.contractorId,
        'centerId': extract.centerId,
        'extractDate': extractDate,
        'note': note?.trim().isEmpty == true ? null : note?.trim(),
        'items': items.map((item) => item.toJson()).toList(),
        'version': extract.version,
      }),
    ),
  );

  /// Sends the changed completion and quantity of an approved extract's lines
  /// as one measurement; the company's approval setting decides it.
  Future<void> recordMeasurement({
    required String extractId,
    required List<MeasurementLineInput> lines,
  }) async {
    requireList(
      await _client.postJson('/contractor-extracts/$extractId/measurements', {
        'items': [for (final line in lines) line.toJson()],
      }),
    );
  }

  Future<void> reviewMeasurements({
    required String extractId,
    required List<String> ids,
    required String decision,
  }) async {
    requireList(
      await _client.postJson(
        '/contractor-extracts/$extractId/measurements/review',
        {'measurementIds': ids, 'decision': decision},
      ),
    );
  }

  Future<ContractorExtract> addItem({
    required String extractId,
    required AddedExtractItemInput item,
  }) async => ContractorExtract.fromJson(
    requireMap(
      await _client.postJson(
        '/contractor-extracts/$extractId/items',
        item.toJson(),
      ),
    ),
  );

  Future<ContractorExtract> reviewItem({
    required String extractId,
    required String itemId,
    required String decision,
    String? rate,
    String? clientRate,
  }) async => ContractorExtract.fromJson(
    requireMap(
      await _client
          .postJson('/contractor-extracts/$extractId/items/$itemId/review', {
            'decision': decision,
            if (rate != null) 'rate': ExactDecimal.parse(rate).toString(),
            if (clientRate != null)
              'clientRate': ExactDecimal.parse(clientRate).toString(),
          }),
    ),
  );

  Future<ContractorExtract> review({
    required ContractorExtract extract,
    required String decision,
    String? reason,
  }) async => ContractorExtract.fromJson(
    requireMap(
      await _client.postJson('/contractor-extracts/${extract.id}/review', {
        'decision': decision,
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
        'version': extract.version,
      }),
    ),
  );

  /// A project's client payments to its contractors, newest first.
  /// One page of a centre's client payments, newest first
  /// (GET /api/contractor-client-payments); the server pages and counts them.
  Future<ApiPage<ClientPayment>> clientPayments({
    required String centerId,
    int page = 0,
    int size = 20,
  }) async {
    final query = Uri(
      queryParameters: {'centerId': centerId, 'page': '$page', 'size': '$size'},
    ).query;
    return ApiPage.fromJson(
      requireMap(await _client.get('/contractor-client-payments?$query')),
      ClientPayment.fromJson,
    );
  }

  Future<ClientPayment> clientPayment(String id) async =>
      ClientPayment.fromJson(
        requireMap(await _client.get('/contractor-client-payments/$id')),
      );

  /// Records it and sends it into its approval chain.
  Future<ClientPayment> saveClientPayment({
    String? id,
    required String contractorId,
    required String centerId,
    required String paymentDate,
    required String amount,
    required String note,
    String? reference,
    int? version,
  }) async {
    final body = {
      'contractorId': contractorId,
      'centerId': centerId,
      'paymentDate': paymentDate,
      'amount': ExactDecimal.parse(amount).toString(),
      'note': note.trim(),
      'reference': (reference?.trim().isEmpty ?? true)
          ? null
          : reference!.trim(),
      'version': ?version,
    };
    return ClientPayment.fromJson(
      requireMap(
        id == null
            ? await _client.postJson('/contractor-client-payments', body)
            : await _client.putJson('/contractor-client-payments/$id', body),
      ),
    );
  }
}
