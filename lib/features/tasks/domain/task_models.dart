/// «المهام»: a spoken task one user sets for another, tenant-wide (the same in every company).
class TaskUser {
  const TaskUser({required this.id, this.code, this.name});
  final String id;
  final String? code;
  final String? name;

  String get display => name ?? code ?? '—';

  factory TaskUser.fromJson(Map<dynamic, dynamic> json) => TaskUser(
    id: json['id'].toString(),
    code: json['code'] as String?,
    name: json['name'] as String?,
  );
}

class TaskItem {
  const TaskItem({
    required this.id,
    required this.description,
    required this.assignee,
    required this.responsible,
    required this.createdBy,
    required this.taskDate,
    required this.completed,
    required this.completedAt,
    required this.createdAt,
    required this.canComplete,
    required this.canEdit,
    required this.canReopen,
    required this.version,
  });

  final String id;
  final String description;
  final TaskUser assignee;
  final TaskUser responsible;
  final TaskUser? createdBy;

  /// yyyy-MM-dd
  final String taskDate;
  final bool completed;
  final String? completedAt;
  final String? createdAt;

  /// The signed-in user is the assignee and the task is open.
  final bool canComplete;

  /// The signed-in user is the responsible and the task is open: edit and delete.
  final bool canEdit;

  /// The signed-in user is the responsible and the task is done.
  final bool canReopen;
  final int version;

  factory TaskItem.fromJson(Map<String, dynamic> json) => TaskItem(
    id: json['id'].toString(),
    description: json['description'] as String? ?? '',
    assignee: TaskUser.fromJson(json['assignee'] as Map),
    responsible: TaskUser.fromJson(json['responsible'] as Map),
    createdBy: json['createdBy'] is Map
        ? TaskUser.fromJson(json['createdBy'] as Map)
        : null,
    taskDate: json['taskDate'] as String,
    completed: json['completed'] == true,
    completedAt: json['completedAt'] as String?,
    createdAt: json['createdAt'] as String?,
    canComplete: json['canComplete'] == true,
    canEdit: json['canEdit'] == true,
    canReopen: json['canReopen'] == true,
    version: (json['version'] as num).toInt(),
  );
}
