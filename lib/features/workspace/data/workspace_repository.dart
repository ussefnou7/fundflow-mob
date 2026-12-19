import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../domain/workspace_context.dart';

class WorkspaceRepository {
  const WorkspaceRepository(this._client);
  final ApiClient _client;

  /// Loads the memberships; the server names [companyId] active only after
  /// validating it, and returns no active company when it is omitted.
  Future<WorkspaceContext> load({String? companyId}) async =>
      WorkspaceContext.fromJson(
        requireMap(
          await _client.get(
            '/organization/context',
            explicitCompanyId: companyId,
          ),
        ),
      );

  /// Validates the membership (204, nothing stored on the server), then loads
  /// the context of that company for this workspace only.
  Future<WorkspaceContext> selectCompany(String companyId) async {
    final response = await _client.postJson('/organization/context/company', {
      'companyId': companyId,
    });
    if (response.statusCode != 204) throw ApiError.fromResponse(response);
    return load(companyId: companyId);
  }
}
