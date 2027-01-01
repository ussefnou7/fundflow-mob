import 'dart:async';

import '../../../core/cache/last_seen_cache.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../domain/workflow_models.dart';
import 'approval_document_repository.dart';

class WorkflowRepository {
  const WorkflowRepository(this._client, {LastSeenCache? cache})
    : _cache = cache;

  final ApiClient _client;
  final LastSeenCache? _cache;

  /// The documents read and decided here, through the same company-scoped client.
  ApprovalDocumentRepository get documents =>
      ApprovalDocumentRepository(_client);

  Future<WorkflowInbox> inbox({
    String stage = 'APPROVAL',
    bool all = false,
    int page = 0,
    int size = 20,
  }) async {
    final query = Uri(
      queryParameters: {
        'stage': stage,
        'all': '$all',
        'page': '$page',
        'size': '$size',
      },
    ).query;
    final json = requireMap(await _client.get('/workflow/inbox?$query'));
    // Only the inbox's opening page is read back for the first paint.
    if (page == 0 && stage == 'APPROVAL' && !all) {
      unawaited(_cache?.write('workflow-inbox::$query', json));
    }
    return WorkflowInbox.fromJson(json);
  }

  Future<(WorkflowInbox, DateTime)?> cachedInbox({
    String stage = 'APPROVAL',
    bool all = false,
    int page = 0,
    int size = 20,
  }) async {
    final query = Uri(
      queryParameters: {
        'stage': stage,
        'all': '$all',
        'page': '$page',
        'size': '$size',
      },
    ).query;
    final cached = await _cache?.read('workflow-inbox::$query');
    if (cached?.data case final Map data) {
      return (
        WorkflowInbox.fromJson(Map<String, dynamic>.from(data)),
        cached!.savedAt,
      );
    }
    return null;
  }

  Future<WorkflowInboxCount> count() async => WorkflowInboxCount.fromJson(
    requireMap(await _client.get('/workflow/inbox/count')),
  );

  Future<WorkflowState> state(
    String docType,
    String docId,
  ) async => WorkflowState.fromJson(
    requireMap(
      await _client.get(
        '/workflow/${Uri.encodeComponent(docType)}/${Uri.encodeComponent(docId)}',
      ),
    ),
  );

  Future<WorkflowState> act({
    required String docType,
    required String docId,
    required String action,
    String? comment,
  }) async => WorkflowState.fromJson(
    requireMap(
      await _client.postJson(
        '/workflow/${Uri.encodeComponent(docType)}/${Uri.encodeComponent(docId)}/actions',
        {
          'action': action,
          if (comment?.trim().isNotEmpty == true) 'comment': comment!.trim(),
        },
      ),
    ),
  );
}
