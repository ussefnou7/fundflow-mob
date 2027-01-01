import 'dart:typed_data';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../domain/crm_models.dart';

class CrmRepository {
  const CrmRepository(this._client);
  final ApiClient _client;
  Future<CrmInspectionDashboard> inspectionDashboard(
    CrmDashboardPeriod period,
  ) async => CrmInspectionDashboard.fromJson(
    requireMap(
      await _client.get('/crm/inspections/dashboard?period=${period.api}'),
    ),
  );

  Future<CrmPage<CrmLeadSummary>> leads({
    String? q,
    String? status,
    int page = 0,
    int size = 20,
  }) async {
    final query = Uri(
      queryParameters: {
        'page': '$page',
        'size': '$size',
        if (q?.isNotEmpty == true) 'q': q,
        if (status?.isNotEmpty == true) 'status': status,
      },
    ).query;
    final json = requireMap(await _client.get('/crm/leads?$query'));
    return CrmPage(
      items: (json['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => CrmLeadSummary.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false),
      total: (json['total'] as num?)?.toInt() ?? 0,
      page: (json['page'] as num?)?.toInt() ?? page,
      size: (json['size'] as num?)?.toInt() ?? size,
    );
  }

  Future<List<CrmLeadSummary>> dueFollowUps() async =>
      requireList(await _client.get('/crm/leads/due-follow-ups'))
          .whereType<Map>()
          .map((e) => CrmLeadSummary.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false);
  Future<CrmLeadDetail> lead(String id) async =>
      CrmLeadDetail.fromJson(requireMap(await _client.get('/crm/leads/$id')));
  Future<List<CrmRef>> sources() async =>
      requireList(await _client.get('/crm/sources'))
          .whereType<Map>()
          .map((item) => CrmRef.fromJson(item))
          .toList(growable: false);

  /// Who a lead can be given to: salespeople and sales managers only.
  Future<List<CrmRef>> leadOwners() async =>
      requireList(await _client.get('/crm/leads/owners'))
          .whereType<Map>()
          .map((item) => CrmRef.fromJson(item))
          .toList(growable: false);

  Future<List<CrmRef>> inspectionEngineers() async =>
      requireList(await _client.get('/crm/inspections/engineers'))
          .whereType<Map>()
          .map((item) => CrmRef.fromJson(item))
          .toList(growable: false);
  Future<List<CrmRef>> projectTypes({String? includeId}) async =>
      requireList(await _client.get('/crm/project-types'))
          .whereType<Map>()
          .where((item) => item['active'] != false || item['id'] == includeId)
          .map((item) => CrmRef.fromJson(item))
          .toList(growable: false);

  Future<List<CrmFollowUp>> followUps(String leadId) async =>
      requireList(await _client.get('/crm/leads/$leadId/follow-ups'))
          .whereType<Map>()
          .map((item) => CrmFollowUp.fromJson(Map<String, dynamic>.from(item)))
          .toList(growable: false);
  Future<CrmLeadDetail> saveLead({
    CrmLeadDetail? lead,
    required String name,
    required String mobile,
    String? altMobile,
    String? address,
    String? projectTypeId,
    String? notes,
    String? sourceId,
    String? ownerId,
  }) async {
    final body = <String, dynamic>{
      'name': name.trim(),
      'mobile': mobile.trim(),
      'altMobile': altMobile?.trim().isEmpty == true ? null : altMobile?.trim(),
      'address': address?.trim().isEmpty == true ? null : address?.trim(),
      'projectTypeId': projectTypeId?.isEmpty == true
          ? null
          : projectTypeId ?? lead?.projectType?.id,
      'sourceId': sourceId?.isEmpty == true
          ? null
          : sourceId ?? lead?.source?.id,
      'ownerId': ownerId?.isEmpty == true ? null : ownerId ?? lead?.owner?.id,
      'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
      if (lead != null) 'version': lead.version,
    };
    final response = lead == null
        ? await _client.postJson('/crm/leads', body)
        : await _client.putJson('/crm/leads/${lead.id}', body);
    return CrmLeadDetail.fromJson(requireMap(response));
  }

  Future<CrmFollowUp> addFollowUp(
    String leadId, {
    required String channel,
    String? outcome,
    String? note,
    String? nextFollowUpAt,
    String? inspectionId,
  }) async => CrmFollowUp.fromJson(
    requireMap(
      await _client.postJson('/crm/leads/$leadId/follow-ups', {
        'channel': channel,
        'outcome': outcome?.isEmpty == true ? null : outcome,
        'note': note?.trim().isEmpty == true ? null : note?.trim(),
        'nextFollowUpAt': nextFollowUpAt?.isEmpty == true
            ? null
            : nextFollowUpAt,
        'inspectionId': inspectionId?.isEmpty == true ? null : inspectionId,
      }),
    ),
  );
  Future<CrmPage<CrmInspection>> inspections({
    String? from,
    String? to,
    String? status,
    String? engineerId,
    String? leadId,
    int page = 0,
    int size = 20,
  }) async {
    final query = Uri(
      queryParameters: {
        'page': '$page',
        'size': '$size',
        'from': ?from,
        'to': ?to,
        if (status?.isNotEmpty == true) 'status': status,
        if (engineerId?.isNotEmpty == true) 'engineerId': engineerId,
        'leadId': ?leadId,
      },
    ).query;
    final json = requireMap(await _client.get('/crm/inspections?$query'));
    return CrmPage(
      items: (json['items'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => CrmInspection.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false),
      total: (json['total'] as num?)?.toInt() ?? 0,
      page: (json['page'] as num?)?.toInt() ?? page,
      size: (json['size'] as num?)?.toInt() ?? size,
    );
  }

  Future<CrmInspection> uploadInspectionReportPhoto(
    String inspectionId,
    String path,
  ) async => CrmInspection.fromJson(
    requireMap(
      await _client.postFieldsAndFiles(
        '/crm/inspections/$inspectionId/report-photos',
        fields: const {},
        filePartName: 'files',
        filePaths: [path],
      ),
    ),
  );

  Future<Uint8List> inspectionReportPhoto(
    String inspectionId,
    String photoId,
  ) async {
    final response = await _client.getBytes(
      '/crm/inspections/$inspectionId/report-photos/$photoId',
    );
    if (response.statusCode != 200) throw ApiError.fromResponse(response);
    return Uint8List.fromList(response.data!);
  }

  Future<Uint8List?> inspectionReportLogo() async {
    final response = await _client.getBytes('/organization/tenant-logo');
    final data = response.data;
    return response.statusCode == 200 && data != null
        ? Uint8List.fromList(data)
        : null;
  }

  Future<CrmInspection> inspection(String id) async => CrmInspection.fromJson(
    requireMap(await _client.get('/crm/inspections/$id')),
  );
  Future<void> saveInspection({
    required String leadId,
    String? inspectionTypeId,
    required List<String> engineerIds,
    required num agreedPrice,
    required String address,
    required String locationUrl,
    required num? area,
    required num? expectedHours,
    String? scheduledAt,
    CrmInspection? existing,
  }) async {
    final fields = {
      'inspectionTypeId': ?inspectionTypeId,
      'engineerIds': engineerIds,
      'agreedPrice': agreedPrice,
      'address': address.trim().isEmpty ? null : address.trim(),
      'locationUrl': locationUrl.trim().isEmpty ? null : locationUrl.trim(),
      'area': area,
      'expectedHours': expectedHours,
      'notes': existing?.notes,
    };
    if (existing == null) {
      await _client.postJson('/crm/inspections', {
        ...fields,
        'leadId': leadId,
        'scheduledAt': scheduledAt,
      });
    } else {
      await _client.putJson('/crm/inspections/${existing.id}', {
        ...fields,
        'version': existing.version,
      });
    }
  }

  Future<CrmInspection> changeInspectionAppointment(
    CrmInspection item, {
    required String side,
    required String reason,
    String? scheduledAt,
  }) async {
    final action = scheduledAt == null ? 'cancel' : 'reschedule';
    return CrmInspection.fromJson(
      requireMap(
        await _client.postJson('/crm/inspections/${item.id}/$action', {
          'side': side,
          'reason': reason.trim().isEmpty ? null : reason.trim(),
          'version': item.version,
          'scheduledAt': ?scheduledAt,
        }),
      ),
    );
  }

  /// Records the collection; [custodyHolderId] names who received the money when
  /// it is not the signed-in engineer.
  Future<void> collectInspection(
    CrmInspection item,
    num amount, {
    String? custodyHolderId,
  }) async {
    await _client.postJson('/crm/inspections/${item.id}/collect', {
      'amount': amount,
      'version': item.version,
      'custodyHolderId': ?custodyHolderId,
    });
  }

  Future<void> addInspectionExpense(
    String id, {
    required String expenseType,
    required num amount,
    required String note,
  }) async {
    await _client.postJson('/crm/inspections/$id/expenses', {
      'expenseType': expenseType.trim(),
      'amount': amount,
      'note': note.trim().isEmpty ? null : note.trim(),
    });
  }
}
