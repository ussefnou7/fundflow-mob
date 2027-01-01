import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/widgets/tavros_logo.dart';
import '../../../core/widgets/monetizer_loader.dart';
import '../../../core/format/arabic_search.dart';
import '../../../core/navigation/app_record_back.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_edge_back.dart';
import '../../../core/widgets/public_links.dart';
import '../../auth/application/auth_controller.dart';
import '../../custody/presentation/custody_screen.dart';
import '../../custody/presentation/custody_request_screen.dart';
import '../../custody/presentation/aggregate_custody_screen.dart';
import '../../custody/presentation/custody_widgets.dart';
import '../../crm/presentation/follow_ups_today_screen.dart';
import '../../crm/presentation/inspection_dashboard_screen.dart';
import '../../dashboard/presentation/dashboard_screen.dart';
import '../../crm/presentation/inspections_screen.dart';
import '../../crm/presentation/leads_screen.dart';
import '../../extracts/presentation/contractor_extract_screen.dart';
import '../../extracts/presentation/extract_settings_screen.dart';
import '../../hr/presentation/attendance_log_screen.dart';
import '../../hr/presentation/employee_profile_screen.dart';
import '../../hr/presentation/hr_dashboard_screen.dart';
import '../../hr/presentation/hr_payslips_screen.dart';
import '../../hr/presentation/hr_requests_screen.dart';
import '../../notifications/data/notification_repository.dart';
import '../../notifications/application/push_notification_service.dart';
import '../../notifications/domain/notification_models.dart';
import '../../notifications/presentation/notification_sheet.dart';
import '../../meetings/presentation/meetings_screen.dart';
import '../../tasks/presentation/tasks_screen.dart';
import '../../workorders/presentation/phases_screen.dart';
import '../../workorders/presentation/work_orders_screen.dart';
import '../../plans/domain/plan_models.dart';
import '../../plans/presentation/plans_screen.dart';
import '../../settings/domain/settings_models.dart';
import '../../settings/presentation/reference_settings_screen.dart';
import '../../scm/domain/scm_models.dart';
import '../../scm/presentation/scm_materials_screen.dart';
import '../../scm/presentation/scm_quotations_screen.dart';
import '../../scm/presentation/scm_screens.dart';
import '../../treasury/presentation/contractor_payments_screen.dart';
import '../../treasury/presentation/treasury_screen.dart';
import '../../users/presentation/users_screen.dart';
import '../../workflow/presentation/approvals_screen.dart';
import '../application/workspace_controller.dart';
import '../domain/workspace_context.dart';
import '../../../core/navigation/app_page_route.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/theme/app_text.dart';
import '../../crm/presentation/inspection_detail_screen.dart';
import '../../crm/presentation/lead_file_screen.dart';
import '../../custody/presentation/custody_ledger.dart';
import '../../custody/presentation/custody_requests_transfers.dart';

class WorkspaceShell extends StatefulWidget {
  const WorkspaceShell({
    super.key,
    required this.auth,
    required this.workspace,
    this.pushNotifications,
  });
  final AuthController auth;
  final WorkspaceController workspace;
  final PushNotificationService? pushNotifications;

  @override
  State<WorkspaceShell> createState() => _WorkspaceShellState();
}

class _WorkspaceShellState extends State<WorkspaceShell>
    with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final List<String> _pageHistory = [];
  final _recordBack = AppRecordBackController();

  /// Holds the menu's pages with the detail pages pushed over them, all under
  /// the company bar.
  final _pagesNavigator = GlobalKey<NavigatorState>();
  final _heroes = MaterialApp.createMaterialHeroController();
  late final _detailPages = _DetailPageObserver(_onDetailPagesChanged);
  final Map<String, Widget> _pageCache = {};
  int _index = 0;
  String? _selectedOwner;
  CustodyTab _custodyTab = CustodyTab.moves;
  int _notificationCount = 0;
  NotificationTarget? _pendingTarget;
  PushEvent? _pendingPushEvent;
  OverlayEntry? _foregroundNotification;
  Timer? _foregroundNotificationTimer;

  /// Loads the memberships once and starts listening for refused companies.
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.workspace.addListener(_followCompany);
    _recordBack.addListener(_onOpenRecordChanged);
    if (widget.workspace.context == null && !widget.workspace.loading) {
      widget.workspace.initialize();
    }
    widget.pushNotifications?.addListener(_onPushEvent);
    _followCompany();
  }

  /// Stops the workspace, push and lifecycle listeners.
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.workspace.removeListener(_followCompany);
    widget.pushNotifications?.removeListener(_onPushEvent);
    _dismissForegroundNotification();
    _recordBack.dispose();
    _heroes.dispose();
    super.dispose();
  }

  /// Lets back and the edge swipe follow the record just opened or closed.
  void _onOpenRecordChanged() {
    if (mounted) setState(() {});
  }

  bool get _detailOpen => _pagesNavigator.currentState?.canPop() ?? false;

  /// Rebuilds after the push or pop ends, so back and the drawer follow it.
  void _onDetailPagesChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  /// True when the page on top holds unsaved entries; its own question about
  /// leaving is shown, and the move that was asked for must not go on.
  bool _askedAboutUnsavedPage() {
    final navigator = _pagesNavigator.currentState;
    if (navigator == null || !navigator.canPop()) return false;
    Route<Object?>? top;
    navigator.popUntil((route) {
      top = route;
      return true;
    });
    if (top?.popDisposition != RoutePopDisposition.doNotPop) return false;
    unawaited(navigator.maybePop());
    return true;
  }

  /// Returns from the detail pages to the menu's page under them.
  void _closeDetailPages() =>
      _pagesNavigator.currentState?.popUntil((route) => route.isFirst);

  bool _companyRefused = false;
  String? _notificationCompany;

  /// Starts inbox work only after selection and hides all open forms on access loss.
  void _followCompany() {
    final company = widget.workspace.context?.activeCompanyId;
    if (_notificationCompany != company) {
      _notificationCompany = company;
      _notificationCount = 0;
      _pageCache.clear();
      _pendingTarget = null;
      _closeDetailPages();
      if (company != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _notificationCompany != company) return;
          _loadNotifications();
          _onPushEvent();
          widget.pushNotifications?.bindAuthenticatedUser();
        });
      }
    }
    final refused = widget.workspace.companyBlockedMessage != null;
    if (refused && !_companyRefused && mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      _dismissForegroundNotification();
      setState(() {
        _pageCache.clear();
        _index = 0;
        _pageHistory.clear();
        _selectedOwner = null;
      });
    }
    _companyRefused = refused;
  }

  /// On return to the app, refreshes counts, the chosen company's context and
  /// any currency labels in use, so revoked access, changed permissions or a
  /// changed company currency show without a restart.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadNotifications();
      unawaited(widget.workspace.refreshApprovals());
      unawaited(widget.workspace.reloadContext());
      unawaited(widget.workspace.currencies?.refresh());
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.workspace,
      builder: (context, _) {
        final choiceContext = widget.workspace.context;
        if (widget.workspace.companyBlockedMessage != null ||
            (choiceContext?.needsCompanyChoice ?? false)) {
          return _CompanyChoiceScreen(
            workspace: widget.workspace,
            onSelected: _selectCompany,
            onLogout: widget.auth.submitting
                ? null
                : () => unawaited(_logout()),
          );
        }
        if (widget.workspace.loading && widget.workspace.context == null) {
          return const Scaffold(body: Center(child: MonetizerLoader()));
        }
        if (widget.workspace.error != null &&
            widget.workspace.context == null) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.xl),
                child: MessagePanel(
                  message: widget.workspace.error!,
                  onRetry: widget.workspace.initialize,
                ),
              ),
            ),
          );
        }
        final workspace = widget.workspace.context!;
        final pendingPushEvent = _pendingPushEvent;
        if (pendingPushEvent != null) {
          _pendingPushEvent = null;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _openPushEvent(pendingPushEvent);
          });
        }
        // The follow-up board is deliberately the first destination whenever
        // the signed-in user can access it.
        final pages = <_ShellPage>[];
        if (workspace.permissions.contains('DASHBOARD_VIEW') &&
            widget.workspace.dashboard != null) {
          pages.add(
            _ShellPage(
              'لوحة المتابعة',
              LucideIcons.layoutDashboard,
              () => DashboardScreen(
                repository: widget.workspace.dashboard!,
                onOpen: (label) => _selectPage(pages, label),
              ),
            ),
          );
        }
        // Not a manager: the same name, the employee's own board.
        if (!workspace.permissions.contains('DASHBOARD_VIEW') &&
            widget.workspace.dashboard != null) {
          pages.add(
            _ShellPage(
              'لوحة المتابعة',
              LucideIcons.layoutDashboard,
              () => MyBoardScreen(
                repository: widget.workspace.dashboard!,
                onOpen: (label) => _selectPage(pages, label),
                reviewLabel: plansLabel,
              ),
            ),
          );
        }
        final approvals = widget.workspace.workflowApprovals;
        if (widget.workspace.workflow != null &&
            (approvals.approver || approvals.total > 0)) {
          pages.add(
            _ShellPage(
              'طلبات الموافقة',
              LucideIcons.inbox,
              () => ApprovalsScreen(
                repository: widget.workspace.workflow!,
                permissions: workspace.permissions,
                currentUserId: widget.auth.user!.id,
                scm: widget.workspace.scm,
                extracts: widget.workspace.extracts,
                onCountChanged: widget.workspace.setWorkflowApprovals,
                onOpenPage: (label) {
                  if (!pages.any((page) => page.label == label)) return false;
                  _selectPage(pages, label);
                  return true;
                },
              ),
              count: widget.workspace.workflowApprovals.count,
            ),
          );
        }
        // Employee self-service: each screen acts on the user's own record only,
        // and only in the company where the user is an employee; a member who is
        // an employee elsewhere gets no punch, payslips or new requests here.
        final hr = widget.workspace.hr;
        final sensors = widget.workspace.punchSensors;
        final hrApprovals = widget.workspace.hrApprovals;
        final employeeHere = workspace.isEmployeeHere;
        final canPunch =
            employeeHere &&
            workspace.permissions.contains('HR_ATTENDANCE_PUNCH');
        final canAsk =
            employeeHere &&
            workspace.permissions.contains('HR_REQUESTS_CREATE');
        final canReviewAttendance = workspace.permissions.contains(
          'HR_ATTENDANCE_REVIEW',
        );
        final canReviewRequests = workspace.permissions.contains(
          'HR_REQUESTS_APPROVE',
        );
        final canViewPayroll = workspace.permissions.contains(
          'HR_PAYROLL_VIEW',
        );
        final managesHr =
            hrApprovals.decides ||
            canReviewAttendance ||
            canReviewRequests ||
            canViewPayroll;
        if (hr != null && managesHr) {
          pages.add(
            _ShellPage(
              'لوحة الموارد البشرية',
              LucideIcons.usersRound,
              () => HrDashboardScreen(
                repository: hr,
                companyWideAttendance: canReviewAttendance,
                companyWideRequests: canReviewRequests,
                canViewPayroll: canViewPayroll,
              ),
            ),
          );
        }
        if (hr != null && sensors != null && canPunch) {
          pages.add(
            _ShellPage(
              'الحضور',
              LucideIcons.fingerprint,
              () => AttendanceLogScreen(
                repository: hr,
                sensors: sensors,
                showTeam: managesHr,
                companyWide: canReviewAttendance,
                showApprovals: hrApprovals.decides,
                onApprovalsChanged: widget.workspace.refreshApprovals,
              ),
              count: hrApprovals.waiting,
            ),
          );
        }
        if (hr != null && (canAsk || managesHr)) {
          pages.add(
            _ShellPage(
              'الطلبات',
              LucideIcons.fileText,
              () => HrRequestsScreen(
                repository: hr,
                canCreate: canAsk,
                showTeam: managesHr,
                companyWide: canReviewRequests,
              ),
            ),
          );
        }
        if (hr != null && (canPunch || canAsk)) {
          pages.add(
            _ShellPage(
              'قسائم المرتب',
              LucideIcons.receiptText,
              () => HrPayslipsScreen(repository: hr),
            ),
          );
          pages.add(
            _ShellPage(
              'ملف الموظف',
              LucideIcons.idCard,
              () => EmployeeProfileScreen(
                repository: hr,
                installationId: sensors?.installationId,
              ),
            ),
          );
        }
        // Everyone has «المهام»: what is set for them is theirs to see; the same in every company.
        if (widget.workspace.tasks != null) {
          pages.add(
            _ShellPage(
              'المهام',
              LucideIcons.listTodo,
              () => TasksScreen(
                repository: widget.workspace.tasks!,
                canCreate: workspace.permissions.contains('TASKS_MANAGE'),
              ),
            ),
          );
        }
        final planAccess = PlanAccess(
          workspace.permissions,
          widget.auth.user!.id,
        );
        final planRepository = widget.workspace.plans;
        if (planRepository != null && planAccess.canView) {
          pages.add(
            _ShellPage(
              plansLabel,
              LucideIcons.clipboardList,
              () => PlansScreen(repository: planRepository, access: planAccess),
            ),
          );
        }
        // «أوامر العمل» for whoever reads or runs orders (an order's manager holds
        // WORK_ORDER_ASSIGNED and sees the orders they manage); «المراحل» for the responsible.
        final workOrders = widget.workspace.workOrders;
        final workOrderPermissions = workspace.permissions;
        if (workOrders != null &&
            (workOrderPermissions.contains('WORK_ORDER_VIEW') ||
                workOrderPermissions.contains('WORK_ORDER_MANAGE') ||
                workOrderPermissions.contains('WORK_ORDER_ASSIGNED'))) {
          pages.add(
            _ShellPage(
              'أوامر العمل',
              LucideIcons.clipboardCheck,
              () => WorkOrdersScreen(
                repository: workOrders,
                viewerId: widget.auth.user?.id,
                canCreate: workOrderPermissions.contains('WORK_ORDER_MANAGE'),
              ),
            ),
          );
        }
        if (workOrders != null &&
            workOrderPermissions.contains('WORK_ORDER_ASSIGNED')) {
          pages.add(
            _ShellPage(
              'المراحل',
              LucideIcons.listChecks,
              () => PhasesScreen(repository: workOrders),
            ),
          );
        }
        if (workspace.permissions.contains('CUSTODY_SELF_VIEW') ||
            workspace.permissions.contains('CUSTODY_COMPANY_VIEW')) {
          pages.add(
            _ShellPage(
              'العهدة',
              LucideIcons.wallet,
              () => CustodyScreen(
                key: ValueKey('$_selectedOwner-$_custodyTab'),
                repository: widget.workspace.custody,
                ownerId: _selectedOwner ?? widget.auth.user!.id,
                currentUserId: widget.auth.user!.id,
                permissions: workspace.permissions,
                initialTab: _custodyTab,
              ),
            ),
          );
        }
        // Employees follow their own requests and transfers inside «العهدة»;
        // this screen is the company-wide review queue for managers.
        // As on the web: viewers see every request, creators their own.
        if (workspace.permissions.contains('CUSTODY_REQUEST_VIEW') ||
            workspace.permissions.contains('CUSTODY_REQUEST_CREATE')) {
          pages.add(
            _ShellPage(
              'طلبات العهدة',
              LucideIcons.clipboardPlus,
              () => CustodyRequestScreen(
                repository: widget.workspace.custody,
                permissions: workspace.permissions,
                treasury: widget.workspace.treasury,
                workflow: widget.workspace.workflow,
              ),
            ),
          );
        }
        if (workspace.permissions.contains('CUSTODY_COMPANY_VIEW')) {
          pages.add(
            _ShellPage(
              'مُجمّع العُهد',
              LucideIcons.layers,
              () => AggregateCustodyScreen(
                repository: widget.workspace.custody,
                currentUserId: widget.auth.user!.id,
                permissions: workspace.permissions,
              ),
            ),
          );
        }
        if (workspace.permissions.contains('SETTINGS_VIEW') &&
            widget.workspace.settings != null) {
          pages.add(
            _ShellPage(
              SettingsSection.costCenters.title,
              SettingsSection.costCenters.icon,
              () => ReferenceSettingsScreen(
                repository: widget.workspace.settings!,
                section: SettingsSection.costCenters,
                canManage: workspace.permissions.contains('SETTINGS_MANAGE'),
                canOpenCenter: workspace.permissions.contains(
                  'CONTRACTOR_EXTRACT_APPROVE',
                ),
                canViewContract: workspace.permissions.contains(
                  'CLIENT_CONTRACT_VIEW',
                ),
                extracts:
                    workspace.permissions.contains('CONTRACTOR_EXTRACT_VIEW')
                    ? widget.workspace.extracts
                    : null,
                workflow: widget.workspace.workflow,
                canCreateClientPayment: workspace.permissions.contains(
                  'CONTRACTOR_EXTRACT_CREATE',
                ),
              ),
            ),
          );
        }
        if (workspace.permissions.contains('TREASURY_VIEW') &&
            widget.workspace.treasury != null) {
          pages.add(
            _ShellPage(
              'الخزن',
              LucideIcons.landmark,
              () => TreasuryScreen(
                repository: widget.workspace.treasury!,
                custody: widget.workspace.custody,
                permissions: workspace.permissions,
                workflow: widget.workspace.workflow,
              ),
            ),
          );
          // Read with the treasury permission, but it lists contractors' payments.
          if (workspace.usesAnyModule(const ['CONTRACTORS'])) {
            pages.add(
              _ShellPage(
                'دفعات المقاولين',
                LucideIcons.handCoins,
                () => ContractorPaymentsScreen(
                  repository: widget.workspace.treasury!,
                  permissions: workspace.permissions,
                  workflow: widget.workspace.workflow,
                ),
              ),
            );
          }
        }
        if (workspace.permissions.contains('CONTRACTOR_EXTRACT_VIEW') &&
            widget.workspace.extracts != null) {
          pages.add(
            _ShellPage(
              'المستخلصات',
              LucideIcons.fileSpreadsheet,
              () => ContractorExtractScreen(
                repository: widget.workspace.extracts!,
                permissions: workspace.permissions,
                workflow: widget.workspace.workflow,
              ),
            ),
          );
        }
        final crm = widget.workspace.crm;
        if (crm != null) {
          if (workspace.permissions.contains('CRM_INSPECTION_DASHBOARD')) {
            pages.add(
              _ShellPage(
                'لوحة المعاينات',
                LucideIcons.chartNoAxesCombined,
                () => InspectionDashboardScreen(
                  repository: crm,
                  permissions: workspace.permissions,
                  onOpenAll: () => _selectPage(pages, 'المعاينات'),
                ),
              ),
            );
          }
          if (workspace.permissions.contains('CRM_INSPECTION_OWN') ||
              workspace.permissions.contains('CRM_INSPECTION_MANAGE') ||
              workspace.permissions.contains('CRM_LEAD_VIEW')) {
            pages.add(
              _ShellPage(
                'المعاينات',
                LucideIcons.mapPinned,
                () => InspectionsScreen(
                  repository: crm,
                  permissions: workspace.permissions,
                ),
              ),
            );
          }
          if (workspace.permissions.contains('CRM_LEAD_VIEW') ||
              workspace.permissions.contains('CRM_LEAD_MANAGE')) {
            pages.add(
              _ShellPage(
                'متابعات اليوم',
                LucideIcons.clock3,
                () => FollowUpsTodayScreen(
                  repository: crm,
                  permissions: workspace.permissions,
                ),
              ),
            );
            pages.add(
              _ShellPage(
                'العملاء',
                LucideIcons.contact,
                () => LeadsScreen(
                  repository: crm,
                  permissions: workspace.permissions,
                  meetings: widget.workspace.meetings,
                ),
              ),
            );
          }
        }
        // Open to every invitee of a company that uses the module, as on the web.
        if (widget.workspace.meetings != null &&
            workspace.usesAnyModule(const ['CRM'])) {
          pages.add(
            _ShellPage(
              'الاجتماعات',
              LucideIcons.calendarCheck,
              () => MeetingsScreen(repository: widget.workspace.meetings!),
            ),
          );
        }
        final scm = widget.workspace.scm;
        if (scm != null) {
          final managesScm = workspace.permissions.contains(
            'SCM_SETTINGS_MANAGE',
          );
          final managesMaterials = workspace.permissions.contains(
            'MATERIALS_MANAGE',
          );
          // The materials catalog serves estimation and purchasing only.
          final catalogAccess =
              workspace.usesAnyModule(const ['ESTIMATION', 'SCM']) &&
              (managesScm ||
                  managesMaterials ||
                  workspace.permissions.contains('SETTINGS_VIEW') ||
                  workspace.permissions.contains('ESTIMATION_VIEW') ||
                  workspace.permissions.contains('ESTIMATION_MANAGE'));
          final hasScm = workspace.permissions.any(
            (permission) => permission.startsWith('SCM_'),
          );
          if (catalogAccess || hasScm) {
            pages.add(
              _ShellPage(
                'الخامات',
                LucideIcons.packageOpen,
                () => ScmMaterialsScreen(
                  repository: scm,
                  canManage: catalogAccess && managesMaterials,
                  catalogAccess: catalogAccess,
                ),
              ),
            );
          }
          if (QuotationAccess(workspace.permissions).read) {
            pages.add(
              _ShellPage(
                'عروض الأسعار',
                LucideIcons.fileSpreadsheet,
                () => ScmQuotationEstimatesScreen(
                  scm: scm,
                  permissions: workspace.permissions,
                  currentUserId: widget.auth.user!.id,
                  workflow: widget.workspace.workflow,
                ),
              ),
            );
          }
          if (workspace.permissions.contains('SCM_REQUESTS_CREATE') ||
              workspace.permissions.contains('SCM_REQUESTS_VIEW') ||
              workspace.permissions.contains('SCM_REQUESTS_APPROVE')) {
            pages.add(
              _ShellPage(
                'طلبات الشراء',
                LucideIcons.clipboardList,
                () => ScmDocumentsScreen(
                  repository: scm,
                  kind: ScmDocumentKind.requests,
                  permissions: workspace.permissions,
                  currentUserId: widget.auth.user!.id,
                  workflow: widget.workspace.workflow,
                ),
              ),
            );
          }
          if (workspace.permissions.contains('SCM_ORDERS_VIEW') ||
              workspace.permissions.contains('SCM_ORDERS_MANAGE') ||
              workspace.permissions.contains('SCM_ORDERS_APPROVE')) {
            pages.add(
              _ShellPage(
                'أوامر الشراء',
                LucideIcons.fileCheck2,
                () => ScmDocumentsScreen(
                  repository: scm,
                  kind: ScmDocumentKind.orders,
                  permissions: workspace.permissions,
                  currentUserId: widget.auth.user!.id,
                  workflow: widget.workspace.workflow,
                ),
              ),
            );
          }
          if (workspace.permissions.contains('SCM_RECEIPTS_RECEIVE') ||
              workspace.permissions.contains('SCM_RECEIPTS_VIEW')) {
            pages.add(
              _ShellPage(
                'أوامر الاستلام',
                LucideIcons.packageCheck,
                () => ScmDocumentsScreen(
                  repository: scm,
                  kind: ScmDocumentKind.receipts,
                  permissions: workspace.permissions,
                  currentUserId: widget.auth.user!.id,
                  workflow: widget.workspace.workflow,
                ),
              ),
            );
          }
          if (workspace.permissions.contains('SCM_CASH_PURCHASES_CREATE') ||
              workspace.permissions.contains('SCM_CASH_PURCHASES_VIEW')) {
            pages.add(
              _ShellPage(
                'الفواتير النقدية',
                LucideIcons.receiptText,
                () => ScmDocumentsScreen(
                  repository: scm,
                  kind: ScmDocumentKind.cashPurchases,
                  permissions: workspace.permissions,
                  currentUserId: widget.auth.user!.id,
                  workflow: widget.workspace.workflow,
                ),
              ),
            );
          }
          if (workspace.permissions.contains('SCM_STOCK_VIEW')) {
            pages.add(
              _ShellPage(
                'أرصدة المخازن',
                LucideIcons.boxes,
                () => ScmStockScreen(repository: scm),
              ),
            );
          }
          if (workspace.permissions.contains('SCM_SETTINGS_MANAGE')) {
            pages.add(
              _ShellPage(
                'المخازن',
                LucideIcons.warehouse,
                () => ScmDirectoryScreen(
                  repository: scm,
                  kind: ScmDirectoryKind.warehouses,
                  // Its form picks a cost centre, read with SETTINGS_VIEW.
                  canAdd: workspace.permissions.contains('SETTINGS_VIEW'),
                ),
              ),
            );
          }
          final managesSuppliers = workspace.permissions.contains(
            'SCM_SUPPLIERS_MANAGE',
          );
          if (managesSuppliers ||
              workspace.permissions.contains('SCM_ORDERS_VIEW') ||
              workspace.permissions.contains('SCM_ORDERS_MANAGE') ||
              workspace.permissions.contains('SCM_ORDERS_APPROVE')) {
            pages.add(
              _ShellPage(
                'الموردون',
                LucideIcons.truck,
                () => ScmDirectoryScreen(
                  repository: scm,
                  kind: ScmDirectoryKind.suppliers,
                  canAdd: managesSuppliers,
                ),
              ),
            );
          }
        }
        if (widget.workspace.settings != null) {
          // Each list opens where its module is on, for settings readers and its own manager.
          final settingsLists = [
            (
              section: SettingsSection.expenseCategories,
              modules: const ['FINANCE'],
              manage: const ['FINANCE_SETTINGS_MANAGE'],
            ),
            (
              section: SettingsSection.units,
              modules: null,
              manage: const ['SETTINGS_MANAGE', 'MATERIALS_MANAGE'],
            ),
            (
              section: SettingsSection.contractors,
              modules: const ['CONTRACTORS'],
              manage: const ['CONTRACTORS_MANAGE'],
            ),
          ];
          for (final list in settingsLists) {
            final section = list.section;
            final listModules = list.modules;
            final canManage = list.manage.any(workspace.permissions.contains);
            final opens =
                (listModules == null || workspace.usesAnyModule(listModules)) &&
                (canManage || workspace.permissions.contains('SETTINGS_VIEW'));
            if (!opens) continue;
            pages.add(
              _ShellPage(
                section.title,
                section.icon,
                () => ReferenceSettingsScreen(
                  repository: widget.workspace.settings!,
                  section: section,
                  canManage: canManage,
                  canOpenCenter: workspace.permissions.contains(
                    'CONTRACTOR_EXTRACT_APPROVE',
                  ),
                  canViewContract: workspace.permissions.contains(
                    'CLIENT_CONTRACT_VIEW',
                  ),
                ),
              ),
            );
          }
        }
        // The company's extract line types and operation switches.
        final extracts = widget.workspace.extracts;
        final managesExtractSettings = workspace.permissions.contains(
          'CONTRACTORS_SETTINGS_MANAGE',
        );
        if (extracts != null &&
            workspace.usesAnyModule(const ['CONTRACTORS']) &&
            (managesExtractSettings ||
                workspace.permissions.contains('SETTINGS_VIEW'))) {
          pages.add(
            _ShellPage(
              'إعدادات المستخلصات',
              LucideIcons.slidersHorizontal,
              () => ExtractSettingsScreen(
                key: ValueKey('extract-settings-${workspace.activeCompanyId}'),
                repository: extracts,
                canManage: managesExtractSettings,
              ),
            ),
          );
        }
        final users = widget.workspace.users;
        if (users != null && workspace.permissions.contains('USERS_VIEW')) {
          final activeRole = workspace.memberships
              .where(
                (membership) =>
                    membership.companyId == workspace.activeCompanyId,
              )
              .firstOrNull
              ?.roleCode;
          pages.add(
            _ShellPage(
              'المستخدمون',
              LucideIcons.usersRound,
              () => UsersScreen(
                key: ValueKey('users-${workspace.activeCompanyId}'),
                repository: users,
                currentUserId: widget.auth.user!.id,
                currentRoleCode: activeRole,
                activeCompanyId: workspace.activeCompanyId,
                canManage: workspace.permissions.contains('USERS_MANAGE'),
                permissions: workspace.permissions,
              ),
            ),
          );
        }
        _arrange(pages);
        if (pages.isEmpty) {
          return const Scaffold(
            body: Center(child: Text('لا توجد شاشات متاحة لهذا المستخدم')),
          );
        }
        if (_index >= pages.length) {
          _index = 0;
          _pageHistory.clear();
        }
        final pendingTarget = _pendingTarget;
        if (pendingTarget != null) {
          _pendingTarget = null;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _openTarget(pendingTarget, pages);
          });
        }
        final detailOpen = _detailOpen;
        final canGoBack =
            detailOpen || _recordBack.hasOpenRecord || _pageHistory.isNotEmpty;
        return PopScope<Object?>(
          canPop: !canGoBack,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            final scaffold = _scaffoldKey.currentState;
            if (scaffold?.isDrawerOpen ?? false) {
              scaffold!.closeDrawer();
              return;
            }
            _goBack(pages);
          },
          child: Scaffold(
            key: _scaffoldKey,
            // Keep the wide table viewport stable in landscape. Scrollable pages
            // add the keyboard inset themselves so focused fields remain reachable.
            resizeToAvoidBottomInset: false,
            // On inner destinations the leading edge belongs to back. The
            // menu button remains available for opening the drawer.
            drawerEnableOpenDragGesture: !canGoBack,
            drawer: _WorkspaceDrawer(
              workspace: workspace,
              userName: widget.auth.user!.name,
              pages: pages,
              selectedIndex: _index,
              onSelectPage: (index) {
                // Close through the scaffold, never Navigator.pop: a second
                // tap while the drawer is closing would pop the whole shell.
                _scaffoldKey.currentState?.closeDrawer();
                _selectPageAt(pages, index);
              },
              onLogout: widget.auth.submitting
                  ? null
                  : () {
                      _scaffoldKey.currentState?.closeDrawer();
                      unawaited(_logout());
                    },
            ),
            body: AppEdgeBack(
              // A detail page has its route's own swipe.
              enabled: canGoBack && !detailOpen,
              onBack: () => _goBack(pages),
              child: SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    // The bar stays on every page, detail pages included.
                    Builder(
                      builder: (headerContext) => _CompanyHeader(
                        workspace: workspace,
                        switching: widget.workspace.switchingCompany,
                        notificationCount: _notificationCount,
                        onOpenMenu: () =>
                            Scaffold.of(headerContext).openDrawer(),
                        notificationRepository: widget.workspace.notifications,
                        pushNotifications: widget.pushNotifications,
                        onNotificationSelected: (notification) =>
                            _handleNotification(notification, pages),
                        onNotificationCountChanged: (count) {
                          if (mounted) {
                            setState(() => _notificationCount = count);
                          }
                        },
                        onSelectCompany: workspace.memberships.length > 1
                            ? _selectCompany
                            : null,
                      ),
                    ),
                    Expanded(
                      child: AppRecordBackScope(
                        controller: _recordBack,
                        child: HeroControllerScope(
                          controller: _heroes,
                          child: Navigator(
                            key: _pagesNavigator,
                            observers: [_detailPages],
                            onDidRemovePage: (_) {},
                            pages: [
                              MaterialPage<void>(
                                key: const ValueKey('workspace-pages'),
                                child: SafeArea(
                                  top: false,
                                  child: IndexedStack(
                                    index: _index,
                                    children: [
                                      for (var i = 0; i < pages.length; i++)
                                        if (i == _index ||
                                            _pageCache.containsKey(
                                              _pageCacheKey(
                                                workspace,
                                                pages[i],
                                              ),
                                            ))
                                          // Hidden pages keep their state but stop
                                          // their loaders and animations.
                                          TickerMode(
                                            enabled: i == _index,
                                            child: _cachedPage(
                                              workspace,
                                              pages[i],
                                            ),
                                          )
                                        else
                                          const SizedBox.shrink(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  String _pageCacheKey(WorkspaceContext workspace, _ShellPage page) {
    final custodyContext = page.label == 'العهدة'
        ? '::${_selectedOwner ?? widget.auth.user!.id}::${_custodyTab.name}'
        : '';
    final planPermissions = page.label == plansLabel
        ? (workspace.permissions
                  .where((code) => code.startsWith('PROJECT_PLAN_'))
                  .toList()
                ..sort())
              .join(',')
        : '';
    return '${workspace.activeCompanyId}::${page.label}$custodyContext$planPermissions';
  }

  Widget _cachedPage(WorkspaceContext workspace, _ShellPage page) {
    final key = _pageCacheKey(workspace, page);
    return _pageCache.putIfAbsent(
      key,
      () => KeyedSubtree(key: ValueKey(key), child: page.builder()),
    );
  }

  /// The menu's order, the same as the web sidebar's (agreed 23 Dec 2026):
  /// the board, the tasks, the approvals inbox, then custody, finance,
  /// contractors and extracts, projects, purchasing, HR, clients and
  /// inspections, and settings. Reference screens close each group. A page
  /// left out keeps the order it was built in, after the listed ones. Without
  /// the board the employee's own attendance comes first, since it is what
  /// they open the app for.
  static const _leading = [
    'لوحة المتابعة',
    'المهام',
    'طلبات الموافقة',
    'العهدة',
    'طلبات العهدة',
    'مُجمّع العُهد',
    'الخزن',
    'مراكز التكلفة',
    'المقاولون',
    'المستخلصات',
    'دفعات المقاولين',
    plansLabel,
    'أوامر العمل',
    'المراحل',
    'طلبات الشراء',
    'أوامر الشراء',
    'أوامر الاستلام',
    'الفواتير النقدية',
    'أرصدة المخازن',
    'المخازن',
    'الموردون',
    'الخامات',
    'لوحة الموارد البشرية',
    'الحضور',
    'الطلبات',
    'قسائم المرتب',
    'ملف الموظف',
    'لوحة المعاينات',
    'المعاينات',
    'متابعات اليوم',
    'العملاء',
    'الاجتماعات',
    'المستخدمون',
    'بنود الصرف',
    'وحدات القياس',
    'إعدادات المستخلصات',
  ];

  static void _arrange(List<_ShellPage> pages) {
    int rank(_ShellPage page) {
      final at = _leading.indexOf(page.label);
      return at < 0 ? _leading.length : at;
    }

    final built = List.of(pages);
    // A stable sort: pages outside the list keep the order they were built in.
    final sorted = [for (final (i, page) in built.indexed) (i, page)]
      ..sort((a, b) {
        final byRank = rank(a.$2).compareTo(rank(b.$2));
        return byRank != 0 ? byRank : a.$1.compareTo(b.$1);
      });
    pages
      ..clear()
      ..addAll(sorted.map((entry) => entry.$2));
    if (pages.isNotEmpty && pages.first.label != 'لوحة المتابعة') {
      final attendance = pages.indexWhere((p) => p.label == 'الحضور');
      if (attendance > 0) pages.insert(0, pages.removeAt(attendance));
    }
  }

  void _selectPage(List<_ShellPage> pages, String label) {
    final index = pages.indexWhere((page) => page.label == label);
    if (index >= 0) _selectPageAt(pages, index);
  }

  void _selectPageAt(List<_ShellPage> pages, int index) {
    if (_askedAboutUnsavedPage()) return;
    _closeDetailPages();
    if (index == _index) return;
    setState(() {
      final currentLabel = pages[_index].label;
      if (_pageHistory.lastOrNull != currentLabel) {
        _pageHistory.add(currentLabel);
      }
      _index = index;
      if (pages[index].label != 'العهدة') _selectedOwner = null;
      _custodyTab = CustodyTab.moves;
    });
  }

  /// Leaves the detail page on top, then the record open inside the page, then
  /// the page itself.
  void _goBack(List<_ShellPage> pages) {
    if (_detailOpen) {
      unawaited(_pagesNavigator.currentState!.maybePop());
      return;
    }
    if (_recordBack.closeLatest()) return;
    _navigateBack(pages);
  }

  void _navigateBack(List<_ShellPage> pages) {
    while (_pageHistory.isNotEmpty) {
      final label = _pageHistory.removeLast();
      final index = pages.indexWhere((page) => page.label == label);
      if (index < 0 || index == _index) continue;
      setState(() {
        _index = index;
        if (pages[index].label != 'العهدة') _selectedOwner = null;
        _custodyTab = CustodyTab.moves;
      });
      return;
    }
  }

  /// Signs out from the drawer or the company choice, unbinding push first.
  Future<void> _logout() async {
    final push = widget.pushNotifications;
    final auth = widget.auth;
    final workspace = widget.workspace;
    final unbind = push?.unbindAuthenticatedUser();
    final logout = auth.logout();
    workspace.reset();
    await Future.wait<void>([?unbind, logout]);
  }

  /// Opens the chosen company with fresh pages; a refusal stays on screen.
  Future<void> _selectCompany(String companyId) async {
    if (!mounted || _askedAboutUnsavedPage()) return;
    final changed = await widget.workspace.selectCompany(companyId);
    if (!mounted) return;
    if (changed) {
      setState(() {
        _pageCache.clear();
        _index = 0;
        _pageHistory.clear();
        _selectedOwner = null;
      });
      return;
    }
    showAppToast(
      context,
      widget.workspace.error ?? 'تعذر تغيير الشركة. حاول مرة أخرى.',
      tone: AppTone.danger,
    );
  }

  // Ignore counts that arrive after the tab has lost or changed its company.
  Future<void> _loadNotifications() async {
    final company = _notificationCompany;
    if (company == null) return;
    final repository = widget.workspace.notifications;
    if (repository == null) return;
    try {
      final inbox = await repository.inbox(size: 1);
      if (mounted && _notificationCompany == company) {
        setState(() => _notificationCount = inbox.unreadCount);
      }
    } catch (_) {}
  }

  // Keep notifications pending while the user is selecting an available company.
  void _onPushEvent() {
    if (_notificationCompany == null) return;
    final event = widget.pushNotifications?.takeEvent();
    if (event == null || !mounted) return;
    _loadNotifications();
    unawaited(widget.workspace.refreshApprovals());
    if (event.opened) {
      _openPushEvent(event);
      return;
    }
    _showForegroundNotification(event);
  }

  void _showForegroundNotification(PushEvent event) {
    _dismissForegroundNotification();
    final overlay = Overlay.of(context, rootOverlay: true);
    final top = MediaQuery.viewPaddingOf(context).top + 62;
    final companyName = event.companyName?.trim();
    final prefix = companyName == null || companyName.isEmpty
        ? null
        : '$companyName — ';
    final title = prefix != null && event.title.startsWith(prefix)
        ? event.title.substring(prefix.length)
        : event.title;

    _foregroundNotification = OverlayEntry(
      builder: (overlayContext) => Positioned(
        top: top,
        left: 12,
        right: 12,
        child: SafeArea(
          top: false,
          child: Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: AppMotion.duration(overlayContext, AppMotion.enter),
              curve: AppMotion.curve,
              builder: (context, value, child) => Opacity(
                opacity: value,
                child: Transform.translate(
                  offset: Offset(0, -18 * (1 - value)),
                  child: child,
                ),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Material(
                    color: Colors.white,
                    elevation: 16,
                    shadowColor: Colors.black.withValues(alpha: .22),
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        _dismissForegroundNotification();
                        _openPushEvent(event);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(AppSpace.sm),
                        decoration: BoxDecoration(
                          border: Border.all(color: context.tokens.line),
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: context.tokens.brandTint,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.md,
                                ),
                              ),
                              child: Icon(
                                LucideIcons.bell,
                                size: 19,
                                color: context.tokens.brand,
                              ),
                            ),
                            const SizedBox(width: AppSpace.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (companyName != null &&
                                      companyName.isNotEmpty)
                                    Text(
                                      companyName,
                                      style: TextStyle(
                                        color: context.tokens.brand,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  if (event.message.isNotEmpty)
                                    Text(
                                      event.message,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: context.tokens.muted,
                                        fontSize: 12,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'إغلاق',
                              visualDensity: VisualDensity.compact,
                              onPressed: _dismissForegroundNotification,
                              icon: const Icon(LucideIcons.x, size: 17),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(_foregroundNotification!);
    // Long enough to read a line, short enough not to be in the way.
    _foregroundNotificationTimer = Timer(
      const Duration(seconds: 3),
      _dismissForegroundNotification,
    );
  }

  void _dismissForegroundNotification() {
    _foregroundNotificationTimer?.cancel();
    _foregroundNotificationTimer = null;
    _foregroundNotification?.remove();
    _foregroundNotification = null;
  }

  Future<void> _openPushEvent(PushEvent event) async {
    if (widget.workspace.context == null) {
      _pendingPushEvent = event;
      return;
    }
    if (!await _switchToNotificationCompany(event.companyId)) return;
    if (mounted) setState(() => _pendingTarget = event.target);
  }

  Future<bool> _switchToNotificationCompany(String? companyId) async {
    if (companyId == null || companyId.isEmpty) return true;
    final workspaceContext = widget.workspace.context;
    if (workspaceContext?.activeCompanyId == companyId) return true;
    if (_askedAboutUnsavedPage()) return false;
    final membership = workspaceContext?.memberships.any(
      (item) => item.companyId == companyId,
    );
    if (membership != true) {
      if (mounted) {
        showAppToast(
          context,
          'لم تعد لديك صلاحية الوصول إلى شركة هذا الإشعار.',
          tone: AppTone.danger,
        );
      }
      return false;
    }
    final switched = await widget.workspace.selectCompany(companyId);
    if (!switched && mounted) {
      showAppToast(
        context,
        widget.workspace.error ?? 'تعذر فتح شركة هذا الإشعار.',
        tone: AppTone.danger,
      );
    }
    return switched;
  }

  /// Opens what the notification is about: the record itself where the app
  /// can fetch it, else its page.
  void _openTarget(NotificationTarget target, List<_ShellPage> pages) {
    if (_askedAboutUnsavedPage()) return;
    _closeDetailPages();
    if (!_openRecord(target, pages)) {
      _openPushKind(target.kind, pages, planId: target.planId);
    }
  }

  bool _hasPage(List<_ShellPage> pages, String label) =>
      pages.any((page) => page.label == label);

  bool _openRecord(NotificationTarget target, List<_ShellPage> pages) {
    final workspace = widget.workspace;
    final context = workspace.context;
    final user = widget.auth.user;
    if (context == null || user == null) return false;
    final type = target.targetType;
    final id = target.targetId;

    // A decision waiting on this user: its approval sheet.
    if (target.kind == 'WORKFLOW_PENDING' &&
        type != null &&
        id != null &&
        _hasPage(pages, 'طلبات الموافقة')) {
      _selectPage(pages, 'طلبات الموافقة');
      openApproval(type, id, title: target.message);
      return true;
    }

    // A purchasing document: its page, with the document open.
    final scmKind = switch (type) {
      'PURCHASE_REQUEST' => ScmDocumentKind.requests,
      'PURCHASE_ORDER' => ScmDocumentKind.orders,
      'RECEIPT' => ScmDocumentKind.receipts,
      'CASH_PURCHASE' => ScmDocumentKind.cashPurchases,
      _ => null,
    };
    if (scmKind != null && id != null && workspace.scm != null) {
      final label = switch (scmKind) {
        ScmDocumentKind.requests => 'طلبات الشراء',
        ScmDocumentKind.orders => 'أوامر الشراء',
        ScmDocumentKind.receipts => 'أوامر الاستلام',
        ScmDocumentKind.cashPurchases => 'الفواتير النقدية',
      };
      if (!_hasPage(pages, label)) return false;
      _selectPage(pages, label);
      showScmDocumentDetail(
        _pagesNavigator.currentContext!,
        repository: workspace.scm!,
        kind: scmKind,
        id: id,
        documentNo: '',
        permissions: context.permissions,
        currentUserId: user.id,
        workflow: workspace.workflow,
      );
      return true;
    }

    // A work order: its page inside «أوامر العمل».
    if (type == 'WORK_ORDER' && id != null && _hasPage(pages, 'أوامر العمل')) {
      _selectPage(pages, 'أوامر العمل');
      focusWorkOrder(id);
      return true;
    }

    // A phase: the responsible's «المراحل» with the phase's sheet; the manager's notices
    // about a phase carry no order id, so they open the orders list.
    if (type == 'WORK_ORDER_PHASE' && id != null) {
      const managerKinds = {
        'WORK_ORDER_PHASE_STARTED',
        'WORK_ORDER_PHASE_DELIVERED',
      };
      final toResponsible =
          !managerKinds.contains(target.kind) && _hasPage(pages, 'المراحل');
      if (toResponsible) {
        _selectPage(pages, 'المراحل');
        focusPhase(id);
        return true;
      }
      if (_hasPage(pages, 'أوامر العمل')) {
        _selectPage(pages, 'أوامر العمل');
        return true;
      }
    }

    // An inspection or a lead: its own page.
    final crm = workspace.crm;
    if (crm != null && id != null && type == 'CRM_INSPECTION') {
      _pagesNavigator.currentState!.push(
        AppPageRoute(
          builder: (_) => InspectionDetailScreen(
            repository: crm,
            id: id,
            permissions: context.permissions,
          ),
        ),
      );
      return true;
    }
    if (crm != null && id != null && type == 'CRM_LEAD') {
      _pagesNavigator.currentState!.push(
        AppPageRoute(
          builder: (_) => LeadFileScreen(
            repository: crm,
            id: id,
            permissions: context.permissions,
            meetings: workspace.meetings,
          ),
        ),
      );
      return true;
    }

    // A contractor extract (or its measurements): opened in place.
    final extractId =
        target.contractorExtractId ??
        (type == 'CONTRACTOR_EXTRACT' ? id : null);
    if (extractId != null && _hasPage(pages, 'المستخلصات')) {
      _selectPage(pages, 'المستخلصات');
      focusExtract(extractId);
      return true;
    }

    // A custody expense: its page, then the expense's details.
    final expenseId = target.expenseId;
    if (expenseId != null) {
      _openPushKind(target.kind, pages);
      unawaited(_showExpense(expenseId, user.id));
      return true;
    }

    // A custody request: its page, then the request's sheet.
    final requestId = target.custodyRequestId;
    if (requestId != null) {
      _openPushKind(target.kind, pages);
      unawaited(
        _showRecord(
          () => workspace.custody.request(requestId),
          (item) => showRequestDetail(this.context, item),
        ),
      );
      return true;
    }

    // A treasury movement: the treasury page, then the movement's sheet.
    final operationId = target.operationId;
    if (operationId != null && _hasPage(pages, 'الخزن')) {
      _selectPage(pages, 'الخزن');
      focusMovement(operationId);
      return true;
    }

    // A task: the tasks page, then the task in a sheet with its actions.
    if (type == 'TASK' && id != null && _hasPage(pages, 'المهام')) {
      _selectPage(pages, 'المهام');
      focusTask(id);
      return true;
    }

    // A meeting: its sheet, over the meetings page when the user has it.
    final meetings = workspace.meetings;
    if (type == 'MEETING' && id != null && meetings != null) {
      if (_hasPage(pages, 'الاجتماعات')) _selectPage(pages, 'الاجتماعات');
      unawaited(
        _showRecord(
          () => meetings.meeting(id),
          (meeting) => showMeetingDetail(this.context, meeting),
        ),
      );
      return true;
    }
    return false;
  }

  /// Fetches one record and opens its sheet; a failure says why.
  Future<void> _showRecord<T>(
    Future<T> Function() fetch,
    Future<void> Function(T record) show,
  ) async {
    try {
      final record = await fetch();
      if (mounted) await show(record);
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
    }
  }

  Future<void> _showExpense(String id, String viewerId) async {
    try {
      final item = await widget.workspace.custody.expense(id);
      if (!mounted) return;
      await showLedgerDetail(
        context,
        item: item,
        repository: widget.workspace.custody,
        viewerId: viewerId,
      );
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
    }
  }

  void _openPushKind(String kind, List<_ShellPage> pages, {String? planId}) {
    if (kind.startsWith('PLAN_')) {
      final workspace = widget.workspace.context;
      final repository = widget.workspace.plans;
      final user = widget.auth.user;
      if (workspace == null || repository == null || user == null) return;
      final access = PlanAccess(workspace.permissions, user.id);
      if (!access.canView) return;
      _selectPage(pages, plansLabel);
      if (planId != null) {
        openPlan(context, repository: repository, access: access, id: planId);
      }
    } else if (kind == 'CUSTODY_REQUESTED' ||
        kind.startsWith('CUSTODY_REQUEST_')) {
      if (kind == 'CUSTODY_REQUESTED' &&
          pages.any((page) => page.label == 'طلبات العهدة')) {
        _selectPage(pages, 'طلبات العهدة');
      } else {
        setState(() => _custodyTab = CustodyTab.requests);
        _selectPage(pages, 'العهدة');
      }
    } else if (kind.startsWith('CUSTODY_TRANSFER_')) {
      setState(() => _custodyTab = CustodyTab.transfers);
      _selectPage(pages, 'العهدة');
    } else if (kind.startsWith('TREASURY_') || kind == 'CUSTODY_RETURNED') {
      _selectPage(pages, 'الخزن');
    } else if (kind.startsWith('CONTRACTOR_EXTRACT_')) {
      _selectPage(pages, 'المستخلصات');
    } else if (kind.startsWith('HR_REQUEST_')) {
      _selectPage(pages, 'الطلبات');
    } else if (kind.startsWith('HR_')) {
      // Punches, phones, overtime, the face and the site watch: «الحضور»,
      // whose «موافقات الحضور» tab holds what waits for a decision.
      if (kind.endsWith('_PENDING')) {
        unawaited(widget.workspace.refreshApprovals());
      }
      _selectPage(pages, 'الحضور');
    } else if (kind.startsWith('TASK_')) {
      _selectPage(pages, 'المهام');
    } else if (kind == 'WORK_ORDER_MANAGER_ASSIGNED' ||
        kind == 'WORK_ORDER_PHASE_STARTED' ||
        kind == 'WORK_ORDER_PHASE_DELIVERED') {
      _selectPage(pages, 'أوامر العمل');
    } else if (kind.startsWith('WORK_ORDER_')) {
      final hasPhases = pages.any((page) => page.label == 'المراحل');
      _selectPage(pages, hasPhases ? 'المراحل' : 'أوامر العمل');
    } else if (kind.startsWith('WORKFLOW_')) {
      _selectPage(pages, 'طلبات الموافقة');
    } else if (kind.startsWith('MEETING_')) {
      _selectPage(pages, 'الاجتماعات');
    } else if (kind.startsWith('CRM_INSPECTION_')) {
      _selectPage(pages, 'المعاينات');
    } else if (kind == 'CRM_FOLLOW_UP_DUE') {
      _selectPage(pages, 'متابعات اليوم');
    } else if (kind.startsWith('EXPENSE_') ||
        kind == 'SETTLED_EXPENSE_REJECTED' ||
        kind == 'SETTLED_EXPENSE_EDITED') {
      final hasAggregate = pages.any((page) => page.label == 'مُجمّع العُهد');
      _selectPage(pages, hasAggregate ? 'مُجمّع العُهد' : 'العهدة');
    }
  }

  Future<bool> _handleNotification(
    AppNotification notification,
    List<_ShellPage> pages,
  ) async {
    if (!await _switchToNotificationCompany(notification.companyId)) {
      return false;
    }
    if (!mounted) return false;
    if (widget.workspace.context?.activeCompanyId != notification.companyId) {
      return false;
    }
    if (notification.kind.startsWith('PLAN_') &&
        (widget.workspace.plans == null ||
            !PlanAccess(
              widget.workspace.context!.permissions,
              widget.auth.user!.id,
            ).canView)) {
      return false;
    }
    setState(() => _pendingTarget = notification.target);
    return true;
  }
}

/// Tells the shell when a detail page opens over its pages or closes.
class _DetailPageObserver extends NavigatorObserver {
  _DetailPageObserver(this.onChanged);

  final VoidCallback onChanged;

  /// A detail page opened.
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onChanged();

  /// A detail page closed, by back or by the swipe.
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onChanged();

  /// A detail page under another one was dropped.
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onChanged();
}

class _HeaderControl extends StatelessWidget {
  const _HeaderControl({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.badge = 0,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final int badge;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          IconButton(
            onPressed: onPressed,
            style: IconButton.styleFrom(
              foregroundColor: context.tokens.ink,
              backgroundColor: Colors.white,
              minimumSize: const Size(44, 44),
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: context.tokens.line),
              ),
            ),
            icon: Icon(icon, size: 21),
          ),
          if (badge > 0)
            Positioned(
              top: 4,
              left: 5,
              child: Container(
                constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppTokens.danger,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.2),
                ),
                child: Text(
                  badge > 99 ? '99+' : '$badge',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 8,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ShellPage {
  const _ShellPage(this.label, this.icon, this.builder, {this.count = 0});
  final String label;
  final IconData icon;
  final Widget Function() builder;

  /// What waits on this screen, shown beside it in the drawer.
  final int count;
}

class _CompanyHeader extends StatefulWidget {
  const _CompanyHeader({
    required this.workspace,
    required this.switching,
    required this.notificationCount,
    required this.onOpenMenu,
    required this.notificationRepository,
    this.pushNotifications,
    required this.onNotificationSelected,
    required this.onNotificationCountChanged,
    required this.onSelectCompany,
  });

  final WorkspaceContext workspace;
  final bool switching;
  final int notificationCount;
  final VoidCallback onOpenMenu;
  final NotificationRepository? notificationRepository;
  final PushNotificationService? pushNotifications;
  final NotificationSelection onNotificationSelected;
  final ValueChanged<int> onNotificationCountChanged;
  final ValueChanged<String>? onSelectCompany;

  @override
  State<_CompanyHeader> createState() => _CompanyHeaderState();
}

class _CompanyHeaderState extends State<_CompanyHeader> {
  final LayerLink _companyLink = LayerLink();
  final LayerLink _notificationLink = LayerLink();
  OverlayEntry? _companyOverlay;
  OverlayEntry? _notificationOverlay;

  @override
  void didUpdateWidget(covariant _CompanyHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspace.activeCompanyId !=
            widget.workspace.activeCompanyId ||
        widget.switching) {
      _closeCompanies();
    }
  }

  @override
  void dispose() {
    _closeCompanies(notify: false);
    _closeNotifications(notify: false);
    super.dispose();
  }

  void _toggleCompanies() {
    if (_companyOverlay != null) {
      _closeCompanies();
      return;
    }
    if (widget.onSelectCompany == null || widget.switching) return;
    _closeNotifications();
    final width = math.min(MediaQuery.sizeOf(context).width - 24, 340.0);
    _companyOverlay = OverlayEntry(
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _closeCompanies,
              ),
            ),
            CompositedTransformFollower(
              link: _companyLink,
              showWhenUnlinked: false,
              targetAnchor: Alignment.bottomCenter,
              followerAnchor: Alignment.topCenter,
              offset: const Offset(0, 5),
              child: SizedBox(
                width: width,
                child: _CompanyMenu(
                  workspace: widget.workspace,
                  onSelected: (companyId) {
                    _closeCompanies();
                    if (companyId != widget.workspace.activeCompanyId) {
                      widget.onSelectCompany?.call(companyId);
                    }
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
    Overlay.of(context).insert(_companyOverlay!);
    setState(() {});
  }

  void _closeCompanies({bool notify = true}) {
    _companyOverlay?.remove();
    _companyOverlay = null;
    if (notify && mounted) setState(() {});
  }

  void _toggleNotifications() {
    if (_notificationOverlay != null) {
      _closeNotifications();
      return;
    }
    final repository = widget.notificationRepository;
    if (repository == null) return;
    _closeCompanies();
    final screen = MediaQuery.sizeOf(context);
    final width = math.min(screen.width - 24, 390.0);
    final height = math.min(screen.height - 90, 530.0);
    _notificationOverlay = OverlayEntry(
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _closeNotifications,
              ),
            ),
            CompositedTransformFollower(
              link: _notificationLink,
              showWhenUnlinked: false,
              targetAnchor: Alignment.bottomLeft,
              followerAnchor: Alignment.topLeft,
              offset: const Offset(0, 6),
              child: SizedBox(
                width: width,
                height: height,
                child: NotificationSheet(
                  repository: repository,
                  push: widget.pushNotifications,
                  embedded: true,
                  onClose: _closeNotifications,
                  onCountChanged: widget.onNotificationCountChanged,
                  onSelected: (notification) async {
                    final opened = await widget.onNotificationSelected(
                      notification,
                    );
                    if (opened) _closeNotifications();
                    return opened;
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
    Overlay.of(context).insert(_notificationOverlay!);
    setState(() {});
  }

  void _closeNotifications({bool notify = true}) {
    _notificationOverlay?.remove();
    _notificationOverlay = null;
    if (notify && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final name = widget.workspace.companyName;
    return Material(
      color: tokens.canvas,
      shape: Border(bottom: BorderSide(color: tokens.line)),
      child: SizedBox(
        width: double.infinity,
        height: 64,
        child: Stack(
          alignment: Alignment.center,
          children: [
            PositionedDirectional(
              start: 12,
              child: _HeaderControl(
                tooltip: 'فتح القائمة',
                icon: LucideIcons.menu,
                onPressed: widget.onOpenMenu,
              ),
            ),
            PositionedDirectional(
              end: 12,
              child: CompositedTransformTarget(
                link: _notificationLink,
                child: _HeaderControl(
                  tooltip: 'الإشعارات',
                  icon: LucideIcons.bell,
                  badge: widget.notificationCount,
                  onPressed: _toggleNotifications,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 64, end: 64),
              child: widget.switching
                  ? SizedBox(width: 20, height: 20, child: MonetizerLoader())
                  : CompositedTransformTarget(
                      link: _companyLink,
                      child: Material(
                        color: Colors.transparent,
                        child: SizedBox(
                          height: 50,
                          child: InkWell(
                            onTap: widget.onSelectCompany == null
                                ? null
                                : _toggleCompanies,
                            borderRadius: BorderRadius.circular(14),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 34,
                                    height: 34,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: tokens.brandStrong,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(
                                      LucideIcons.building2,
                                      key: ValueKey('company-header-icon'),
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                  ),
                                  const SizedBox(width: 9),
                                  Flexible(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'الشركة الحالية',
                                          style: TextStyle(
                                            color: tokens.muted,
                                            fontSize: 10.5,
                                            height: 1.3,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Flexible(
                                              child: Text(
                                                name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: tokens.ink,
                                                  fontSize: 14,
                                                  height: 1.35,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                            if (widget.onSelectCompany !=
                                                null) ...[
                                              const SizedBox(width: 4),
                                              Icon(
                                                LucideIcons.chevronDown,
                                                color: tokens.muted,
                                                size: 15,
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WorkspaceDrawer extends StatefulWidget {
  const _WorkspaceDrawer({
    required this.workspace,
    required this.userName,
    required this.pages,
    required this.selectedIndex,
    required this.onSelectPage,
    required this.onLogout,
  });

  final WorkspaceContext workspace;
  final String userName;
  final List<_ShellPage> pages;
  final int selectedIndex;
  final ValueChanged<int> onSelectPage;
  final VoidCallback? onLogout;

  @override
  State<_WorkspaceDrawer> createState() => _WorkspaceDrawerState();
}

class _WorkspaceDrawerState extends State<_WorkspaceDrawer> {
  double _swipe = 0;
  bool _swipeClosed = false;
  static const _settingsLabels = {
    'المستخدمون',
    'بنود الصرف',
    'وحدات القياس',
    'إعدادات المستخلصات',
  };
  static const _projectLabels = {plansLabel};
  static const _workOrderLabels = {'أوامر العمل', 'المراحل'};
  static const _custodyLabels = {'العهدة', 'طلبات العهدة', 'مُجمّع العُهد'};
  static const _hrLabels = {
    'لوحة الموارد البشرية',
    'الحضور',
    'الطلبات',
    'قسائم المرتب',
    'ملف الموظف',
  };
  static const _financeLabels = {'الخزن', 'مراكز التكلفة'};
  static const _contractingLabels = {
    'المقاولون',
    'المستخلصات',
    'دفعات المقاولين',
  };
  static const _scmLabels = {
    'الخامات',
    'عروض الأسعار',
    'طلبات الشراء',
    'أوامر الشراء',
    'أوامر الاستلام',
    'الفواتير النقدية',
    'أرصدة المخازن',
    'المخازن',
    'الموردون',
  };
  static const _crmLabels = {
    'لوحة المعاينات',
    'المعاينات',
    'متابعات اليوم',
    'العملاء',
    'الاجتماعات',
  };
  String? _openGroup;
  String _query = '';

  String? _groupFor(String label) {
    if (_hrLabels.contains(label)) return 'hr';
    if (_custodyLabels.contains(label)) return 'custody';
    if (_financeLabels.contains(label)) return 'finance';
    if (_contractingLabels.contains(label)) return 'contracting';
    if (_scmLabels.contains(label)) return 'scm';
    if (_crmLabels.contains(label)) return 'crm';
    if (_projectLabels.contains(label)) return 'projects';
    if (_workOrderLabels.contains(label)) return 'workorders';
    if (_settingsLabels.contains(label)) return 'settings';
    return null;
  }

  /// The pages by group, or the ones matching the search.
  List<Widget> _buildMenu(BuildContext context) {
    final colors = _DrawerColors.of(context);
    final query = normalizeArabic(_query);
    if (query.isNotEmpty) {
      final matches = [
        for (var index = 0; index < widget.pages.length; index++)
          if (normalizeArabic(widget.pages[index].label).contains(query)) index,
      ];
      if (matches.isEmpty) {
        return [
          Padding(
            padding: const EdgeInsets.all(AppSpace.lg),
            child: Text(
              'لا يوجد قسم بهذا الاسم',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted),
            ),
          ),
        ];
      }
      return [
        for (final index in matches) ...[
          _pageTile(context, index),
          const SizedBox(height: 4),
        ],
      ];
    }
    final children = <Widget>[];
    final emittedGroups = <String>{};
    for (var index = 0; index < widget.pages.length; index++) {
      final page = widget.pages[index];
      final group = _groupFor(page.label);
      if (group == null) {
        children.add(_pageTile(context, index));
        children.add(const SizedBox(height: 4));
        continue;
      }
      if (!emittedGroups.add(group)) continue;

      final groupIndexes = <int>[
        for (var itemIndex = 0; itemIndex < widget.pages.length; itemIndex++)
          if (_groupFor(widget.pages[itemIndex].label) == group) itemIndex,
      ];
      final (label, subtitle, icon) = switch (group) {
        'finance' => ('المالية', 'الخزن ومراكز التكلفة', LucideIcons.landmark),
        'contracting' => (
          'المقاولون والمستخلصات',
          'المستخلصات والدفعات',
          LucideIcons.handshake,
        ),
        'scm' => (
          'المشتريات والمخازن',
          'الشراء والمخازن والخامات',
          LucideIcons.packageSearch,
        ),
        'crm' => (
          'العملاء والمعاينات',
          'المعاينات والمتابعة',
          LucideIcons.contact,
        ),
        'projects' => (
          'إدارة المشاريع',
          'خطط تنفيذ المشاريع',
          LucideIcons.briefcase,
        ),
        'workorders' => (
          'متابعة أوامر العمل',
          'أوامر العمل ومراحلها',
          LucideIcons.clipboardCheck,
        ),
        'settings' => ('الإعدادات', 'البيانات الأساسية', LucideIcons.settings),
        'hr' => (
          'الموارد البشرية',
          'الحضور والطلبات والمرتبات',
          LucideIcons.users,
        ),
        _ => ('العهد', 'إدارة العهد', LucideIcons.wallet),
      };
      final expanded = _openGroup == group;
      children.add(const SizedBox(height: AppSpace.xs));
      children.add(
        _DrawerGroupHeader(
          label: label,
          subtitle: subtitle,
          icon: icon,
          expanded: expanded,
          onTap: () => setState(() {
            _openGroup = expanded ? null : group;
          }),
        ),
      );
      children.add(
        AnimatedSize(
          duration: AppMotion.duration(context, AppMotion.expand),
          curve: AppMotion.curve,
          alignment: Alignment.topCenter,
          child: expanded
              ? Padding(
                  padding: const EdgeInsets.only(right: 8, top: 2),
                  child: Column(
                    children: [
                      for (final itemIndex in groupIndexes) ...[
                        _pageTile(context, itemIndex),
                        const SizedBox(height: 4),
                      ],
                    ],
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      );
    }
    return children;
  }

  /// One page row; the open page is lit in gold on a raised brown surface.
  Widget _pageTile(BuildContext context, int index) {
    final colors = _DrawerColors.of(context);
    final page = widget.pages[index];
    final selected = index == widget.selectedIndex;
    return Material(
      color: selected ? colors.selected : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () => widget.onSelectPage(index),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: selected ? _DrawerColors.gold : colors.surface,
                  borderRadius: BorderRadius.circular(11),
                  border: selected ? null : Border.all(color: colors.line),
                ),
                child: Icon(
                  page.icon,
                  size: 18,
                  color: selected ? colors.background : _DrawerColors.text,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  page.label,
                  style: TextStyle(
                    color: selected
                        ? _DrawerColors.selectedText
                        : _DrawerColors.text,
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
              ),
              if (page.count > 0)
                Container(
                  constraints: const BoxConstraints(minWidth: 22),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppTokens.warning,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${page.count}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Shows the tenant navigation beneath the Tavros mark, all on the dark shade of the theme.
  @override
  Widget build(BuildContext context) {
    final colors = _DrawerColors.of(context);
    final workspace = widget.workspace;
    final userName = widget.userName;
    final onLogout = widget.onLogout;
    final membership = workspace.activeMembership;
    // One short swipe toward the edge closes the menu; it never stops half
    // way. This detector wins the drag before the scaffold's own one, which
    // would follow the finger and settle back open on a short swipe.
    final closeSign = Directionality.of(context) == TextDirection.rtl ? 1 : -1;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      // Count the swipe from where the finger landed, slop included.
      dragStartBehavior: DragStartBehavior.down,
      onHorizontalDragStart: (_) {
        _swipe = 0;
        _swipeClosed = false;
      },
      onHorizontalDragUpdate: (details) {
        if (_swipeClosed) return;
        _swipe += details.delta.dx * closeSign;
        if (_swipe > 16) {
          _swipeClosed = true;
          Scaffold.maybeOf(context)?.closeDrawer();
        }
      },
      onHorizontalDragEnd: (details) {
        if (_swipeClosed) return;
        if ((details.primaryVelocity ?? 0) * closeSign > 200) {
          _swipeClosed = true;
          Scaffold.maybeOf(context)?.closeDrawer();
        }
      },
      // The whole menu is dark up to the top edge, so the phone's clock and icons turn light.
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
        ),
        child: Drawer(
          width: (MediaQuery.sizeOf(context).width * .82)
              .clamp(270, 320)
              .toDouble(),
          backgroundColor: colors.background,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.horizontal(left: Radius.circular(28)),
          ),
          child: SafeArea(
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 14, 20, 12),
                  child: TavrosLogo(
                    key: ValueKey('sidebar-app-logo'),
                    width: 132,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Theme(
                    data: colors.fieldTheme(context),
                    child: AppTextField(
                      label: '',
                      hint: 'ابحث عن قسم…',
                      prefixIcon: LucideIcons.search,
                      textInputAction: TextInputAction.search,
                      onChanged: (value) => setState(() => _query = value),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    children: _buildMenu(context),
                  ),
                ),
                Container(
                  margin: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: colors.line),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: colors.selected,
                        foregroundColor: _DrawerColors.gold,
                        child: Text(
                          userName.trim().isEmpty ? '؟' : userName[0],
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              userName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: _DrawerColors.text,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (membership?.roleName != null)
                              Text(
                                membership!.roleName!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: colors.muted,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'تسجيل الخروج',
                        onPressed: onLogout,
                        color: _DrawerColors.logout,
                        icon: const Icon(LucideIcons.logOut, size: 19),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: PublicLinks(color: colors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The menu's own colours, the same as the web sidebar: the dark shade of the tenant's theme with
/// light text, so the gold logo stays clear in every theme.
class _DrawerColors {
  /// Mixes white into the background for the raised surfaces, lines and quiet text.
  _DrawerColors._(this.background)
    : surface = _lighter(background, .07),
      selected = _lighter(background, .14),
      line = _lighter(background, .20),
      muted = _lighter(background, .76);

  /// Reads the active theme. Pink's own dark shade is too light behind gold, so it goes deeper.
  factory _DrawerColors.of(BuildContext context) {
    final themeDark = context.tokens.brandStrong;
    final tooLightForGold = themeDark.computeLuminance() > .06;
    return _DrawerColors._(tooLightForGold ? _deepPink : themeDark);
  }

  static const _deepPink = Color(0xFF6C2646);
  static const text = Color(0xFFFAF8F5);
  static const gold = Color(0xFFDEC184);
  static const selectedText = Color(0xFFF7E7C7);
  // The usual danger red is too dark to read on the menu.
  static const logout = Color(0xFFFF9C8F);

  final Color background;
  final Color surface;
  final Color selected;
  final Color line;
  final Color muted;

  /// Blends the given share of white over a colour.
  static Color _lighter(Color color, double white) =>
      Color.alphaBlend(Colors.white.withValues(alpha: white), color);

  /// Recolours the shared search field for the dark menu without changing the field itself.
  ThemeData fieldTheme(BuildContext context) {
    final theme = Theme.of(context);
    // An outlined box of the shared shape in the given colour.
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      borderSide: BorderSide(color: color),
    );
    return theme.copyWith(
      extensions: [context.tokens.copyWith(ink: text, muted: muted)],
      textSelectionTheme: const TextSelectionThemeData(cursorColor: gold),
      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
        fillColor: surface,
        hintStyle: TextStyle(color: muted),
        enabledBorder: border(line),
        focusedBorder: border(gold),
      ),
    );
  }
}

class _DrawerGroupHeader extends StatelessWidget {
  const _DrawerGroupHeader({
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.expanded,
    required this.onTap,
  });
  final String label;
  final String subtitle;
  final IconData icon;
  final bool expanded;
  final VoidCallback onTap;

  /// A group title that opens and closes its pages.
  @override
  Widget build(BuildContext context) {
    final colors = _DrawerColors.of(context);
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
          child: Row(
            children: [
              Icon(icon, color: colors.muted, size: 17),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: _DrawerColors.text,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: colors.muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedRotation(
                turns: expanded ? 0 : -.25,
                duration: AppMotion.duration(context, AppMotion.expand),
                child: Icon(
                  LucideIcons.chevronDown,
                  color: colors.muted,
                  size: 17,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompanyMenu extends StatefulWidget {
  const _CompanyMenu({required this.workspace, required this.onSelected});

  final WorkspaceContext workspace;
  final ValueChanged<String> onSelected;

  @override
  State<_CompanyMenu> createState() => _CompanyMenuState();
}

class _CompanyMenuState extends State<_CompanyMenu> {
  static const _itemHeight = 58.0;
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final memberships = widget.workspace.memberships;
    final visibleRows = math.min(memberships.length, 5);
    final height =
        (visibleRows * _itemHeight) + math.max(0, visibleRows - 1).toDouble();
    return Material(
      color: Colors.white,
      elevation: 14,
      shadowColor: context.tokens.brandStrong.withValues(alpha: .24),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(color: context.tokens.line),
      ),
      child: SizedBox(
        height: height,
        child: Scrollbar(
          controller: _scrollController,
          thumbVisibility: memberships.length > 5,
          child: ListView.separated(
            controller: _scrollController,
            padding: EdgeInsets.zero,
            itemCount: memberships.length,
            separatorBuilder: (_, _) => Divider(
              height: 1,
              indent: 12,
              endIndent: 12,
              color: context.tokens.line,
            ),
            itemBuilder: (context, index) {
              final membership = memberships[index];
              final selected =
                  membership.companyId == widget.workspace.activeCompanyId;
              return SizedBox(
                height: _itemHeight,
                child: InkWell(
                  onTap: () => widget.onSelected(membership.companyId),
                  child: Container(
                    color: selected
                        ? context.tokens.brandTint.withValues(alpha: .4)
                        : null,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.building2,
                          size: 19,
                          color: context.tokens.brandStrong,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                membership.companyName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                ),
                              ),
                              if (membership.subtitle != null)
                                Text(
                                  membership.subtitle!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: context.tokens.muted,
                                    fontSize: 10.5,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (selected)
                          Icon(
                            LucideIcons.check,
                            color: context.tokens.brand,
                            size: 18,
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The workspace before a company is open: the refusal notice, the user's
/// companies to pick from, or no access when there are none. Logout stays
/// available in every state.
class _CompanyChoiceScreen extends StatelessWidget {
  const _CompanyChoiceScreen({
    required this.workspace,
    required this.onSelected,
    required this.onLogout,
  });

  final WorkspaceController workspace;
  final ValueChanged<String> onSelected;
  final VoidCallback? onLogout;

  /// Shows the refusal first, then the state of the membership list.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final refusal = workspace.companyBlockedMessage;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpace.xl),
          children: [
            Text('اختيار الشركة', style: context.text.screenTitle),
            const SizedBox(height: 14),
            if (refusal != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTokens.warningTint,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(
                    color: AppTokens.warning.withValues(alpha: .4),
                  ),
                ),
                child: Text(refusal, style: context.text.body),
              ),
              const SizedBox(height: 14),
            ],
            _membershipChoice(context, tokens),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: onLogout,
              icon: const Icon(LucideIcons.logOut, size: 18),
              label: const Text('تسجيل الخروج'),
            ),
          ],
        ),
      ),
    );
  }

  /// A loader while memberships refresh, a retry on failure, no access for
  /// an account without companies, otherwise one row per company.
  Widget _membershipChoice(BuildContext context, AppTokens tokens) {
    final memberships = workspace.context?.memberships;
    if (workspace.loading || workspace.switchingCompany) {
      return const Center(child: MonetizerLoader());
    }
    if (memberships == null) {
      return MessagePanel(
        message: workspace.error ?? 'تعذر تحميل الشركات المتاحة.',
        onRetry: workspace.initialize,
      );
    }
    if (memberships.isEmpty) {
      return Text(
        'لا توجد شركة متاحة لحسابك. تواصل مع مسؤول النظام.',
        style: context.text.body,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('اختر الشركة التي تريد العمل عليها.', style: context.text.caption),
        const SizedBox(height: 8),
        for (final membership in memberships)
          Card(
            child: ListTile(
              leading: Icon(LucideIcons.building2, color: tokens.brandStrong),
              title: Text(membership.companyName),
              subtitle: membership.subtitle == null
                  ? null
                  : Text(membership.subtitle!),
              onTap: () => onSelected(membership.companyId),
            ),
          ),
      ],
    );
  }
}
