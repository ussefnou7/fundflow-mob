import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../domain/task_models.dart';

class TasksRepository {
  const TasksRepository(this._client);
  final ApiClient _client;

  /// Newest first. [date] one day only; [userId] one user's tasks (TASKS_MANAGE only).
  Future<List<TaskItem>> list({String? date, String? userId}) async {
    final query = Uri(
      queryParameters: {
        if (date != null && date.isNotEmpty) 'date': date,
        if (userId != null && userId.isNotEmpty) 'userId': userId,
      },
    ).query;
    return requireList(
          await _client.get('/tasks${query.isEmpty ? '' : '?$query'}'),
        )
        .whereType<Map>()
        .map((e) => TaskItem.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  /// Every active user of the tenant (TASKS_MANAGE only).
  /// One task on its own (GET /api/tasks/{id}).
  Future<TaskItem> task(String id) async =>
      TaskItem.fromJson(requireMap(await _client.get('/tasks/$id')));

  Future<List<TaskUser>> assignees() async => requireList(
    await _client.get('/tasks/assignees'),
  ).whereType<Map>().map(TaskUser.fromJson).toList(growable: false);

  Future<TaskItem> create({
    required String description,
    required String assigneeId,
    String? responsibleId,
    required String taskDate,
  }) async => TaskItem.fromJson(
    requireMap(
      await _client.postJson('/tasks', {
        'description': description.trim(),
        'assigneeId': assigneeId,
        'responsibleId': responsibleId,
        'taskDate': taskDate,
      }),
    ),
  );

  Future<TaskItem> update(
    TaskItem task, {
    required String description,
    required String assigneeId,
    String? responsibleId,
    required String taskDate,
  }) async => TaskItem.fromJson(
    requireMap(
      await _client.putJson('/tasks/${task.id}', {
        'description': description.trim(),
        'assigneeId': assigneeId,
        'responsibleId': responsibleId,
        'taskDate': taskDate,
        'version': task.version,
      }),
    ),
  );

  Future<TaskItem> complete(TaskItem task) async => TaskItem.fromJson(
    requireMap(
      await _client.postJson('/tasks/${task.id}/complete', {
        'version': task.version,
      }),
    ),
  );

  Future<TaskItem> reopen(TaskItem task) async => TaskItem.fromJson(
    requireMap(
      await _client.postJson('/tasks/${task.id}/reopen', {
        'version': task.version,
      }),
    ),
  );

  Future<void> delete(TaskItem task) async {
    final response = await _client.delete(
      '/tasks/${task.id}?version=${task.version}',
    );
    final status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) throw ApiError.fromResponse(response);
  }
}
