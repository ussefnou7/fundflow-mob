import 'package:flutter/foundation.dart';

import '../../custody/data/custody_repository.dart';
import '../../dashboard/data/dashboard_repository.dart';
import '../../crm/data/crm_repository.dart';
import '../../extracts/data/extract_repository.dart';
import '../../hr/application/punch_sensors.dart';
import '../../hr/data/hr_repository.dart';
import '../../hr/domain/hr_models.dart';
import '../../notifications/data/notification_repository.dart';
import '../../meetings/data/meetings_repository.dart';
import '../../tasks/data/tasks_repository.dart';
import '../../plans/data/plan_repository.dart';
import '../../settings/data/settings_repository.dart';
import '../../scm/data/scm_repository.dart';
import '../../treasury/data/treasury_repository.dart';
import '../../users/data/users_repository.dart';
import '../../workflow/data/workflow_repository.dart';
import '../../workflow/domain/workflow_models.dart';
import '../data/workspace_repository.dart';
import '../domain/workspace_context.dart';

class WorkspaceController extends ChangeNotifier {
  WorkspaceController({
    required this.repository,
    required this.custody,
    this.settings,
    this.extracts,
    this.notifications,
    this.treasury,
    this.scm,
    this.crm,
    this.meetings,
    this.tasks,
    this.plans,
    this.workflow,
    this.users,
    this.dashboard,
    this.hr,
    this.punchSensors,
  });

  WorkspaceController.seeded({
    required this.custody,
    required this.context,
    this.settings,
    this.extracts,
    this.notifications,
    this.treasury,
    this.scm,
    this.crm,
    this.meetings,
    this.tasks,
    this.plans,
    this.workflow,
    this.users,
    this.dashboard,
    this.hr,
    this.punchSensors,
  }) : repository = null;

  final WorkspaceRepository? repository;
  final CustodyRepository custody;
  final SettingsRepository? settings;
  final ExtractRepository? extracts;
  final NotificationRepository? notifications;
  final TreasuryRepository? treasury;
  final ScmRepository? scm;
  final CrmRepository? crm;
  final MeetingsRepository? meetings;
  final TasksRepository? tasks;
  final PlanRepository? plans;
  final WorkflowRepository? workflow;
  final UsersRepository? users;
  final DashboardRepository? dashboard;

  /// The employee's own HR self-service; null in builds without HR.
  final HrRepository? hr;
  final PunchSensors? punchSensors;

  WorkflowInboxCount workflowApprovals = const WorkflowInboxCount();

  /// Whether this user decides on phones or punches here, and how many wait.
  HrApprovalSummary hrApprovals = const HrApprovalSummary();
  WorkspaceContext? context;
  int _generation = 0;
  bool loading = false;
  bool switchingCompany = false;
  String? error;

  Future<void> initialize() async {
    final generation = ++_generation;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final loaded = await repository!.load();
      if (generation != _generation) return;
      context = loaded;
      _loadApprovals(generation);
    } catch (exception) {
      if (generation != _generation) return;
      error = exception.toString().replaceFirst('ApiError: ', '');
    } finally {
      if (generation == _generation) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<bool> selectCompany(String companyId) async {
    if (context?.activeCompanyId == companyId || switchingCompany) return true;
    final generation = ++_generation;
    final source = repository;
    if (source == null) return false;
    switchingCompany = true;
    error = null;
    notifyListeners();
    try {
      final loaded = await source.selectCompany(companyId);
      if (generation != _generation) return false;
      context = loaded;
      // The previous company's count must not show against the new one.
      workflowApprovals = const WorkflowInboxCount();
      hrApprovals = const HrApprovalSummary();
      _loadApprovals(generation);
      return true;
    } catch (exception) {
      if (generation != _generation) return false;
      error = exception.toString().replaceFirst('ApiError: ', '');
      return false;
    } finally {
      if (generation == _generation) {
        switchingCompany = false;
        notifyListeners();
      }
    }
  }

  /// After a decision or a notification: the drawer's count follows.
  Future<void> refreshApprovals() async {
    final counts = await Future.wait<Object>([
      _workflowApprovals(),
      _hrApprovals(),
    ]);
    workflowApprovals = counts[0] as WorkflowInboxCount;
    hrApprovals = counts[1] as HrApprovalSummary;
    notifyListeners();
  }

  void setWorkflowApprovals(WorkflowInboxCount value) {
    workflowApprovals = value;
    notifyListeners();
  }

  /// The drawer's count follows the workspace without holding it up: the
  /// shell opens first and the badge fills in when the count arrives, unless
  /// the workspace has moved on (another company, a sign-out) by then.
  void _loadApprovals(int generation) {
    if (workflow != null) {
      _workflowApprovals().then((value) {
        if (generation != _generation) return;
        workflowApprovals = value;
        notifyListeners();
      });
    }
    if (hr != null) {
      _hrApprovals().then((value) {
        if (generation != _generation) return;
        hrApprovals = value;
        notifyListeners();
      });
    }
  }

  /// Nothing to approve when it cannot tell: «موافقات الحضور» stays hidden.
  Future<HrApprovalSummary> _hrApprovals() async {
    try {
      return await hr?.approvalSummary() ?? const HrApprovalSummary();
    } catch (_) {
      return const HrApprovalSummary();
    }
  }

  Future<WorkflowInboxCount> _workflowApprovals() async {
    try {
      return await workflow?.count() ?? const WorkflowInboxCount();
    } catch (_) {
      return const WorkflowInboxCount();
    }
  }

  void reset() {
    _generation++;
    workflowApprovals = const WorkflowInboxCount();
    hrApprovals = const HrApprovalSummary();
    loading = false;
    context = null;
    error = null;
    switchingCompany = false;
    notifyListeners();
  }
}
