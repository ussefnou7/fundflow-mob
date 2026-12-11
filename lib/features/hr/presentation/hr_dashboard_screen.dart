import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/app_value.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_stat_card.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/monetizer_loader.dart';
import '../data/hr_repository.dart';
import '../domain/hr_models.dart';

/// The manager/HR landing page: today's team state and the few queues that
/// need action. Detailed administration remains on the web.
class HrDashboardScreen extends StatefulWidget {
  const HrDashboardScreen({
    super.key,
    required this.repository,
    required this.companyWideAttendance,
    required this.companyWideRequests,
    required this.canViewPayroll,
  });

  final HrRepository repository;
  final bool companyWideAttendance;
  final bool companyWideRequests;
  final bool canViewPayroll;

  @override
  State<HrDashboardScreen> createState() => _HrDashboardScreenState();
}

class _HrDashboardScreenState extends State<HrDashboardScreen> {
  List<HrTimesheetDay> _today = const [];
  List<HrRequest> _requests = const [];
  List<HrMissingBasic> _missing = const [];
  List<HrTeamFace> _faces = const [];
  String? _resetting;
  HrApprovalSummary _approvals = const HrApprovalSummary();
  bool _loaded = false;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final now = widget.repository.clock.now() ?? DateTime.now();
      final results = await Future.wait<Object>([
        widget.repository.teamTimesheet(
          from: DateTime(now.year, now.month, now.day),
          to: DateTime(now.year, now.month, now.day),
          companyWide: widget.companyWideAttendance,
        ),
        widget.repository.teamRequests(companyWide: widget.companyWideRequests),
        widget.repository.approvalSummary(),
        // Someone without an employee record manages no one: no faces, not an error.
        widget.repository.teamFaces().catchError((_) => const <HrTeamFace>[]),
        if (widget.canViewPayroll) widget.repository.missingBasic(),
      ]);
      if (!mounted) return;
      setState(() {
        _loaded = true;
        _today = results[0] as List<HrTimesheetDay>;
        _requests = results[1] as List<HrRequest>;
        _approvals = results[2] as HrApprovalSummary;
        _faces = results[3] as List<HrTeamFace>;
        _missing = widget.canViewPayroll
            ? results[4] as List<HrMissingBasic>
            : const [];
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resetFace(HrTeamFace face) async {
    final confirmed = await showAppConfirm(
      context,
      title: 'إعادة ضبط بصمة الوجه',
      message:
          'سيتم حذف بصمة وجه ${face.employee.name}، '
          'وسيُطلب منه تسجيلها من جديد عند البصمة القادمة.',
      confirmLabel: 'إعادة الضبط',
      icon: LucideIcons.rotateCcw,
      danger: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _resetting = face.employee.id);
    try {
      await widget.repository.resetFace(face.employee.id);
      final faces = await widget.repository.teamFaces();
      if (!mounted) return;
      setState(() => _faces = faces);
      showAppToast(context, 'تمت إعادة ضبط بصمة وجه ${face.employee.name}');
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
    } finally {
      if (mounted) setState(() => _resetting = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = _requests.where((item) => item.status == 'PENDING').length;
    final present = _today
        .where(
          (day) =>
              const {'PRESENT', 'MISSION', 'PERMISSION'}.contains(day.status),
        )
        .length;
    final absent = _today.where((day) => day.status == 'ABSENT').length;
    final leave = _today.where((day) => day.status == 'LEAVE').length;
    final people = _today
        .map((day) => day.employee?.id)
        .whereType<String>()
        .toSet()
        .length;
    return AppScreen(
      title: 'لوحة الموارد البشرية',
      subtitle: 'ملخص الفريق والإجراءات المطلوبة اليوم',
      onRefresh: _load,
      error: _error,
      onRetry: _load,
      body: [
        if (!_loaded)
          const AppSkeletonList(rows: 3)
        else ...[
          AppStatGrid(
            stretchLast: true,
            children: [
              AppStatCard(
                label: 'حضور الفريق اليوم',
                value: AppValue.count(present),
                icon: LucideIcons.userCheck,
                caption: 'من $people موظف',
                tone: AppTone.success,
                figureFirst: true,
              ),
              AppStatCard(
                label: 'غياب',
                value: AppValue.count(absent),
                icon: LucideIcons.userX,
                tone: absent > 0 ? AppTone.danger : AppTone.brand,
                figureFirst: true,
              ),
              AppStatCard(
                label: 'إجازات',
                value: AppValue.count(leave),
                icon: LucideIcons.palmtree,
                tone: AppTone.info,
                figureFirst: true,
              ),
              AppStatCard(
                label: 'طلبات للمراجعة',
                value: AppValue.count(pending),
                icon: LucideIcons.clipboardCheck,
                tone: pending > 0 ? AppTone.warning : AppTone.brand,
                figureFirst: true,
              ),
              AppStatCard(
                label: 'أجهزة وبصمات معلّقة',
                value: AppValue.count(_approvals.waiting),
                icon: LucideIcons.fingerprint,
                tone: _approvals.waiting > 0 ? AppTone.warning : AppTone.brand,
                figureFirst: true,
              ),
            ],
          ),
          if (_faces.isNotEmpty) ...[
            const SizedBox(height: AppSpace.md),
            AppTableHeader(title: 'بصمات وجه الفريق', count: _faces.length),
            AppDataTable<HrTeamFace>(
              columns: const [
                AppTableColumn('الموظف', 160),
                AppTableColumn('بصمة الوجه', 110),
                AppTableColumn('إعادة ضبط', 80),
              ],
              rows: _faces,
              loading: _loading,
              cells: (face) => [
                AppTableTitle(
                  title: face.employee.name,
                  subtitle: face.employee.code,
                ),
                AppTag(
                  face.enrolled ? 'مسجلة' : 'غير مسجلة',
                  tone: face.enrolled ? AppTone.success : AppTone.neutral,
                ),
                if (!face.enrolled)
                  const Text('—')
                else if (_resetting == face.employee.id)
                  const SizedBox.square(
                    dimension: 20,
                    child: MonetizerLoader(),
                  )
                else
                  AppEditButton(
                    tooltip: 'إعادة ضبط',
                    icon: LucideIcons.rotateCcw,
                    onPressed: _resetting == null
                        ? () => _resetFace(face)
                        : null,
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
              child: Text(
                'إعادة الضبط تطلب من الموظف تسجيل وجهه من جديد.',
                style: TextStyle(fontSize: 11.5, color: context.tokens.muted),
              ),
            ),
          ],
          if (widget.canViewPayroll) ...[
            const SizedBox(height: AppSpace.md),
            AppTableHeader(title: 'موظفون دون أجر أساسي', count: _missing.length),
            AppDataTable<HrMissingBasic>(
              columns: const [
                AppTableColumn('الموظف', 200),
                AppTableColumn('الكود', 120),
              ],
              rows: _missing,
              loading: _loading,
              cells: (row) => [
                Text(row.fullName),
                Text(row.code, textDirection: TextDirection.ltr),
              ],
              empty: const AppEmptyState(
                icon: LucideIcons.walletCards,
                title: 'بيانات الأجر الأساسي مكتملة',
                message: 'استكمل الأجر الأساسي لكل موظف قبل إعداد الرواتب.',
              ),
            ),
          ],
          const SizedBox(height: AppSpace.xl),
        ],
      ],
    );
  }
}
