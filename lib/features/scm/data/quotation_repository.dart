import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../domain/quotation_models.dart';
import '../domain/scm_models.dart';

/// The quotations on estimate items (`/scm/quotations`), as both the buyer and the approver use them.
class QuotationRepository {
  const QuotationRepository(this._client);

  final ApiClient _client;

  static const _base = '/scm/quotations';

  /// Approved estimates with a cost centre, the only ones quotations can be recorded on.
  Future<List<QuotableEstimate>> estimates() async =>
      requireList(await _client.get('$_base/estimates'))
          .whereType<Map>()
          .map(
            (item) =>
                QuotableEstimate.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(growable: false);

  /// One estimate's items with their actual cost and where their quotations stand.
  Future<QuotationBoard> board(String estimateId) async =>
      QuotationBoard.fromJson(
        requireMap(await _client.get('$_base/estimates/$estimateId')),
      );

  /// One item with every quotation recorded on it.
  Future<ItemQuotations> item(String estimateItemId) async =>
      ItemQuotations.fromJson(
        requireMap(await _client.get('$_base/items/$estimateItemId')),
      );

  /// One quotation, used to find its item when an approval opens it.
  Future<Quotation> quotation(QuotationType type, String id) async =>
      Quotation.fromJson(
        type,
        requireMap(await _client.get('$_base/${type.path}/$id')),
      );

  /// The contractors and units the quotation forms offer.
  Future<QuotationOptions> options() async => QuotationOptions.fromJson(
    requireMap(await _client.get('$_base/options')),
  );

  /// Creates a draft quotation of [type], or updates the draft [id] when given.
  Future<Quotation> save({
    required QuotationType type,
    String? id,
    int? version,
    required String estimateItemId,
    required String date,
    required String partyId,
    String? validUntil,
    required String currencyCode,
    String? notes,
    required List<Map<String, dynamic>> lines,
  }) async {
    final body = {
      'estimateItemId': estimateItemId,
      'dateTrx': date,
      type == QuotationType.material ? 'supplierId' : 'contractorId': partyId,
      'validUntil': ?validUntil,
      'currencyCode': currencyCode,
      if (notes?.trim().isNotEmpty == true) 'notes': notes!.trim(),
      'lines': lines,
      'version': ?version,
    };
    final response = id == null
        ? await _client.postJson('$_base/${type.path}', body)
        : await _client.putJson('$_base/${type.path}/$id', body);
    return Quotation.fromJson(type, requireMap(response));
  }

  /// Sends a draft into its approval chain.
  Future<Quotation> submit(Quotation quotation) async => Quotation.fromJson(
    quotation.type,
    requireMap(
      await _client.postJson(
        '$_base/${quotation.type.path}/${quotation.id}/submit',
        {'version': quotation.version},
      ),
    ),
  );

  /// Cancels a draft with its reason; the row stays with the reason.
  Future<Quotation> cancel(Quotation quotation, String reason) async =>
      Quotation.fromJson(
        quotation.type,
        requireMap(
          await _client.postJson(
            '$_base/${quotation.type.path}/${quotation.id}/cancel',
            {'version': quotation.version, 'reason': reason},
          ),
        ),
      );

  /// Drafts the purchase order of an approved material quotation, in the centre's warehouse unless [warehouseId] is given.
  Future<ScmDocumentDetail> draftPurchaseOrder(
    Quotation quotation, {
    String? warehouseId,
  }) async => ScmDocumentDetail.fromJson(
    requireMap(
      await _client.postJson(
        '$_base/materials/${quotation.id}/purchase-order',
        {'version': quotation.version, 'warehouseId': ?warehouseId},
      ),
    ),
  );
}
