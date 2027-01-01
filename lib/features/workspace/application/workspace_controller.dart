import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/currency/company_currencies.dart';
import '../../../core/network/api_client.dart';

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
import '../../workorders/data/work_orders_repository.dart';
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
  /// Starts without a company; [initialize] loads the memberships.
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
    this.workOrders,
    this.plans,
    this.workflow,
    this.users,
    this.dashboard,
    this.hr,
    this.punchSensors,
    this.currencies,
  });

  /// Opens on a ready [context] without a server, for tests.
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
    this.workOrders,
    this.plans,
    this.workflow,
    this.users,
    this.dashboard,
    this.hr,
    this.punchSensors,
    this.currencies,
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

  /// «أوامر العمل» and «المراحل»; shown only by the WORK_ORDER_* permissions.
  final WorkOrdersRepository? workOrders;
  final PlanRepository? plans;
  final WorkflowRepository? workflow;
  final UsersRepository? users;
  final DashboardRepository? dashboard;

  /// The employee's own HR self-service; null in builds without HR.
  final HrRepository? hr;
  final PunchSensors? punchSensors;

  /// Labels amounts in the open company's currency; null shows no unit.
  final CompanyCurrencies? currencies;

  WorkflowInboxCount workflowApprovals = const WorkflowInboxCount();

  /// Whether this user decides on phones or punches here, and how many wait.
  HrApprovalSummary hrApprovals = const HrApprovalSummary();
  WorkspaceContext? context;
  int _generation = 0;
  bool loading = false;
  bool switchingCompany = false;
  String? error;

  /// Why the server refused the previous company; shown with the company
  /// choice until the user explicitly picks a company again.
  String? companyBlockedMessage;

  /// Loads the memberships without a company. A sole membership opens at
  /// once, except after a refusal, which always waits for an explicit choice.
  /// Approval counts load only after the company is published.
  Future<void> initialize() async {
    final generation = ++_generation;
    final source = repository!;
    loading = true;
    error = null;
    notifyListeners();
    try {
      var loaded = await source.load();
      if (generation != _generation) return;
      if (loaded.memberships.length == 1 && companyBlockedMessage == null) {
        loaded = await source.selectCompany(
          loaded.memberships.single.companyId,
        );
        if (generation != _generation) return;
      }
      context = loaded;
    } catch (exception) {
      if (generation != _generation) return;
      error = exception.toString().replaceFirst('ApiError: ', '');
    } finally {
      if (generation == _generation) {
        loading = false;
        notifyListeners();
        if (error == null && context?.activeCompanyId != null) {
          _loadApprovals(generation);
        }
      }
    }
  }

  /// Reloads permissions and memberships for the company this workspace
  /// already chose. A refusal blocks the workspace through the API client;
  /// other failures keep the current workspace.
  Future<void> reloadContext() async {
    final companyId = context?.activeCompanyId;
    final source = repository;
    if (companyId == null || source == null || switchingCompany) return;
    final generation = _generation;
    try {
      final loaded = await source.load(companyId: companyId);
      if (generation != _generation || loaded.activeCompanyId != companyId) {
        return;
      }
      context = loaded;
      notifyListeners();
    } catch (_) {}
  }

  /// Hides the refused company's workspace at once, drops its pending results
  /// and reloads the memberships without choosing one, even if one remains.
  void blockCompany(String code) {
    // Selection can fail before the first company has been published.
    if (context?.activeCompanyId == null && !loading && !switchingCompany) {
      return;
    }
    companyBlockedMessage =
        companyAccessMessages[code] ??
        companyAccessMessages['COMPANY_REQUIRED'];
    context = null;
    switchingCompany = false;
    workflowApprovals = const WorkflowInboxCount();
    hrApprovals = const HrApprovalSummary();
    unawaited(initialize());
  }

  /// Opens the chosen company in this workspace only and clears any refusal
  /// notice; badges load after the API and cache follow the new company.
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
      companyBlockedMessage = null;
      // The previous company's count must not show against the new one.
      workflowApprovals = const WorkflowInboxCount();
      hrApprovals = const HrApprovalSummary();
      return true;
    } catch (exception) {
      if (generation != _generation) return false;
      error = exception.toString().replaceFirst('ApiError: ', '');
      return false;
    } finally {
      if (generation == _generation) {
        switchingCompany = false;
        notifyListeners();
        if (error == null && generation == _generation) {
          _loadApprovals(generation);
        }
      }
    }
  }

  /// After a decision or a notification: the drawer's count follows.
  Future<void> refreshApprovals() async {
    if (context?.activeCompanyId == null) return;
    final generation = _generation;
    final counts = await Future.wait<Object>([
      _workflowApprovals(),
      _hrApprovals(),
    ]);
    if (generation != _generation) return;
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

  /// Forgets the workspace, its company choice and any refusal on sign-out.
  void reset() {
    _generation++;
    workflowApprovals = const WorkflowInboxCount();
    hrApprovals = const HrApprovalSummary();
    loading = false;
    context = null;
    error = null;
    companyBlockedMessage = null;
    switchingCompany = false;
    notifyListeners();
  }
}
