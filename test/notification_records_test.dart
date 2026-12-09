import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/features/meetings/data/meetings_repository.dart';
import 'package:fundflow_mob/features/meetings/domain/meeting_models.dart';
import 'package:fundflow_mob/features/meetings/presentation/meetings_screen.dart';
import 'package:fundflow_mob/features/tasks/data/tasks_repository.dart';
import 'package:fundflow_mob/features/tasks/domain/task_models.dart';
import 'package:fundflow_mob/features/tasks/presentation/tasks_screen.dart';

ApiClient _client() => ApiClient(dio: Dio(), cookieJar: CookieJar());

TaskItem _task(String id) => TaskItem.fromJson({
  'id': id,
  'description': 'مراجعة كميات الدور الأرضي',
  'assignee': {'id': 'u-1', 'name': 'م. أحمد'},
  'responsible': {'id': 'u-2', 'name': 'م. سارة'},
  'taskDate': '2026-12-09',
  'completed': false,
  'canComplete': true,
  'canEdit': true,
  'canReopen': false,
  'version': 1,
});

class _FakeTasks extends TasksRepository {
  _FakeTasks() : super(_client());
  final asked = <String>[];

  @override
  Future<List<TaskItem>> list({String? date, String? userId}) async => [];

  @override
  Future<TaskItem> task(String id) async {
    asked.add(id);
    return _task(id);
  }
}

final _meeting = Meeting.fromJson({
  'id': 'm-1',
  'ownerType': 'CRM_LEAD',
  'ownerId': 'lead-1',
  'ownerLabel': 'شركة النور',
  'title': 'اجتماع عرض السعر',
  'meetingType': 'ONLINE',
  'startAt': '2026-12-10T10:00:00+02:00',
  'endAt': '2026-12-10T11:00:00+02:00',
  'link': 'https://meet.example/abc',
  'organizer': {'id': 'u-2', 'name': 'م. سارة'},
  'status': 'SCHEDULED',
  'attendees': [
    {'id': 'a-1', 'name': 'أ. خالد'},
  ],
  'version': 1,
});

class _FakeMeetings extends MeetingsRepository {
  _FakeMeetings() : super(_client());

  @override
  Future<List<Meeting>> mine({String? from, String? to}) async => [_meeting];
}

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: Scaffold(body: child),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a task notification opens the task in a sheet', (tester) async {
    final tasks = _FakeTasks();
    await _pump(tester, TasksScreen(repository: tasks, canCreate: false));
    focusTask('t-7');
    await tester.pumpAndSettle();
    expect(tasks.asked, ['t-7']);
    expect(find.text('المهمة'), findsOneWidget);
    expect(find.text('مراجعة كميات الدور الأرضي'), findsWidgets);
  });

  testWidgets('a meeting row opens its details', (tester) async {
    await _pump(tester, MeetingsScreen(repository: _FakeMeetings()));
    await tester.tap(find.text('اجتماع عرض السعر'));
    await tester.pumpAndSettle();
    expect(find.text('الحضور'), findsOneWidget);
    expect(find.text('أ. خالد'), findsOneWidget);
    // In the table row and in the sheet.
    expect(find.text('https://meet.example/abc'), findsNWidgets(2));
  });
}
