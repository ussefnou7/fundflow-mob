import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../domain/plan_models.dart';

class PlanRepository {
  const PlanRepository(this._client);

  final ApiClient _client;

  Future<List<ProjectPlan>> plans(String? status) async => parsePlans(
    requireList(
      await _client.get(status == null ? '/plans' : '/plans?status=$status'),
    ),
    ProjectPlan.fromJson,
  );

  Future<PlanDetails> details(String id) async =>
      PlanDetails.fromJson(requireMap(await _client.get('/plans/$id/metrics')));

  Future<List<PlanItem>> reviewQueue() async => parsePlans(
    requireList(await _client.get('/plans/review-queue')),
    PlanItem.fromJson,
  );

  Future<PlanOptions> options() async =>
      PlanOptions.fromJson(requireMap(await _client.get('/plans/options')));

  Future<String> create(PlanJson fields) async {
    final result = await _post('', fields);
    return (result['plan'] as PlanJson)['id'] as String;
  }

  Future<void> update(String id, PlanJson fields) => _patch('/$id', fields);

  Future<void> saveTemplate(String id, String name) =>
      _post('/$id/save-as-template', {'name': name});

  Future<void> saveSection(
    String planId,
    PlanSection? section,
    PlanJson fields,
  ) => section == null
      ? _post('/$planId/sections', fields)
      : _patch('/sections/${section.id}', {
          ...fields,
          'version': section.version,
        });

  Future<void> saveItem(String sectionId, PlanItem? item, PlanJson fields) =>
      item == null
      ? _post('/sections/$sectionId/items', fields)
      : _patch('/items/${item.id}', {...fields, 'version': item.version});

  Future<void> assign(String path, String field, String? id, int version) =>
      _patch(path, {field: id, 'version': version});

  Future<void> step(
    PlanItem item,
    String action, [
    PlanJson fields = const {},
  ]) =>
      _post('/items/${item.id}/$action', {...fields, 'version': item.version});

  Future<PlanJson> _post(String path, PlanJson fields) async =>
      requireMap(await _client.postJson('/plans$path', fields));

  Future<void> _patch(String path, PlanJson fields) async {
    requireMap(await _client.patchJson('/plans$path', fields));
  }
}
