import 'dart:async';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/features/custody/data/custody_repository.dart';
import 'package:fundflow_mob/features/workflow/data/workflow_repository.dart';
import 'package:fundflow_mob/features/workflow/domain/workflow_models.dart';
import 'package:fundflow_mob/features/workspace/application/workspace_controller.dart';
import 'package:fundflow_mob/features/workspace/data/workspace_repository.dart';
import 'package:fundflow_mob/features/workspace/domain/workspace_context.dart';

void main() {
  test('parses memberships and identifies the active company', () {
    final context = WorkspaceContext.fromJson(_contextJson('company-2'));

    expect(context.memberships, hasLength(2));
    expect(context.activeCompanyId, 'company-2');
    expect(context.companyName, 'شركة النيل');
    expect(context.activeMembership?.roleName, 'مدير مشروع');
    expect(context.permissions, contains('CUSTODY_COMPANY_VIEW'));
  });

  // The own HR screens follow the open company: an employee in one company is none in the other.
  test('reads where the user is an employee, per open company', () {
    Map<String, dynamic> twoCompanies(String active) {
      final json = _contextJson(active);
      final memberships = (json['memberships'] as List)
          .map((m) => Map<String, dynamic>.from(m as Map))
          .toList();
      memberships[0]['employee'] = true;
      memberships[1]['employee'] = false;
      return {...json, 'memberships': memberships};
    }

    expect(
      WorkspaceContext.fromJson(twoCompanies('company-1')).isEmployeeHere,
      isTrue,
    );
    expect(
      WorkspaceContext.fromJson(twoCompanies('company-2')).isEmployeeHere,
      isFalse,
    );
    // An older server without the field keeps the earlier behaviour.
    expect(
      WorkspaceContext.fromJson(_contextJson('company-2')).isEmployeeHere,
      isTrue,
    );
  });

  test(
    'switches the backend company context and publishes the new workspace',
    () async {
      final client = ApiClient(dio: Dio(), cookieJar: CookieJar());
      final repository = _FakeWorkspaceRepository(
        client,
        initial: WorkspaceContext.fromJson(_contextJson('company-1')),
        switched: WorkspaceContext.fromJson(_contextJson('company-2')),
      );
      final controller = WorkspaceController(
        repository: repository,
        custody: CustodyRepository(client),
      );

      await controller.initialize();
      final changed = await controller.selectCompany('company-2');

      expect(changed, isTrue);
      expect(repository.selectedCompanyId, 'company-2');
      expect(controller.context?.activeCompanyId, 'company-2');
      expect(controller.context?.companyName, 'شركة النيل');
      expect(controller.switchingCompany, isFalse);
    },
  );

  test(
    'the shell opens before the approvals count, which fills in later',
    () async {
      final client = ApiClient(dio: Dio(), cookieJar: CookieJar());
      final workflow = _SlowCountWorkflowRepository(client);
      final controller = WorkspaceController(
        repository: _FakeWorkspaceRepository(
          client,
          initial: WorkspaceContext.fromJson(_contextJson('company-1')),
          switched: WorkspaceContext.fromJson(_contextJson('company-2')),
        ),
        custody: CustodyRepository(client),
        workflow: workflow,
      );

      await controller.initialize();
      expect(controller.loading, isFalse);
      expect(controller.context?.activeCompanyId, 'company-1');
      expect(controller.workflowApprovals.total, 0);

      var notified = 0;
      controller.addListener(() => notified++);
      workflow.counts.removeAt(0).complete(const WorkflowInboxCount(count: 3));
      await pumpEventQueue();
      expect(controller.workflowApprovals.total, 3);
      expect(notified, 1);

      // A count still on its way when the company changes belongs to the
      // old company and is dropped.
      await controller.initialize();
      expect(await controller.selectCompany('company-2'), isTrue);
      expect(controller.workflowApprovals.total, 0);
      workflow.counts.removeAt(0).complete(const WorkflowInboxCount(count: 9));
      await pumpEventQueue();
      expect(controller.workflowApprovals.total, 0);
      workflow.counts.removeAt(0).complete(const WorkflowInboxCount(count: 1));
      await pumpEventQueue();
      expect(controller.workflowApprovals.total, 1);
    },
  );

  test('a failed approvals count leaves the badge empty', () async {
    final client = ApiClient(dio: Dio(), cookieJar: CookieJar());
    final workflow = _SlowCountWorkflowRepository(client);
    final controller = WorkspaceController(
      repository: _FakeWorkspaceRepository(
        client,
        initial: WorkspaceContext.fromJson(_contextJson('company-1')),
        switched: WorkspaceContext.fromJson(_contextJson('company-2')),
      ),
      custody: CustodyRepository(client),
      workflow: workflow,
    );

    await controller.initialize();
    workflow.counts.removeAt(0).completeError(StateError('offline'));
    await pumpEventQueue();
    expect(controller.error, isNull);
    expect(controller.workflowApprovals.total, 0);
  });
}

Map<String, dynamic> _contextJson(String activeCompanyId) => {
  'tenant': {'name': 'مجموعة الاختبار', 'theme': 'EVERGREEN'},
  'activeCompanyId': activeCompanyId,
  'platformAdmin': false,
  'memberships': [
    {
      'companyId': 'company-1',
      'companyName': 'شركة العاصمة',
      'holdingName': 'المجموعة',
      'departmentName': 'الحسابات',
      'roleId': 'role-1',
      'roleCode': 'ACCOUNTANT',
      'roleName': 'محاسب',
      'permissionCodes': ['DASHBOARD_VIEW'],
    },
    {
      'companyId': 'company-2',
      'companyName': 'شركة النيل',
      'holdingName': 'المجموعة',
      'departmentName': 'المشروعات',
      'roleId': 'role-2',
      'roleCode': 'PROJECT_MANAGER',
      'roleName': 'مدير مشروع',
      'permissionCodes': ['DASHBOARD_VIEW', 'CUSTODY_COMPANY_VIEW'],
    },
  ],
};

class _FakeWorkspaceRepository extends WorkspaceRepository {
  _FakeWorkspaceRepository(
    super.client, {
    required this.initial,
    required this.switched,
  });

  final WorkspaceContext initial;
  final WorkspaceContext switched;
  String? selectedCompanyId;

  // Returns the first context whichever company the caller asks to validate.
  @override
  Future<WorkspaceContext> load({String? companyId}) async => initial;

  @override
  Future<WorkspaceContext> selectCompany(String companyId) async {
    selectedCompanyId = companyId;
    return switched;
  }
}

class _SlowCountWorkflowRepository extends WorkflowRepository {
  _SlowCountWorkflowRepository(super.client);

  final counts = <Completer<WorkflowInboxCount>>[];

  @override
  Future<WorkflowInboxCount> count() {
    final completer = Completer<WorkflowInboxCount>();
    counts.add(completer);
    return completer.future;
  }
}
