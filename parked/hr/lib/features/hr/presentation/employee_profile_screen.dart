import 'package:flutter/material.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_table.dart';
import '../data/hr_repository.dart';
import '../domain/hr_models.dart';
import 'hr_widgets.dart';

/// «ملف الموظف»: the employee's own file, read only; HR edits it on the web.
class EmployeeProfileScreen extends StatefulWidget {
  const EmployeeProfileScreen({super.key, required this.repository});
  final HrRepository repository;

  @override
  State<EmployeeProfileScreen> createState() => _EmployeeProfileScreenState();
}

class _EmployeeProfileScreenState extends State<EmployeeProfileScreen> {
  HrEmployeeProfile? _profile;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final profile = await widget.repository.profile();
      if (mounted) setState(() => _profile = profile);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _profile;
    String date(String? value) => value == null ? '—' : hrDate(value);
    String place(HrEmployeeProfile p) => switch (p.attendanceType) {
      'SINGLE' => p.location?.name ?? '—',
      'MULTI' => p.locationSet?.name ?? '—',
      _ => 'غير مقيد بموقع',
    };
    return AppScreen(
      title: 'ملف الموظف',
      subtitle: 'للاطلاع فقط',
      onRefresh: _load,
      error: p == null ? _error : null,
      onRetry: _load,
      body: [
        if (p == null)
          const AppSkeletonList(rows: 3)
        else ...[
          _Identity(profile: p),
          const AppSectionHeader('البيانات الوظيفية'),
          HrFacts(
            rows: [
              ('كود الموظف', p.code),
              ('القسم', p.department?.name ?? '—'),
              ('المسمى الوظيفي', p.jobTitle ?? '—'),
              ('المدير المباشر', p.manager?.name ?? '—'),
              ('تاريخ التعيين', date(p.hireDate)),
              ('نوع العقد', contractTypeLabel(p.contractType)),
              if (p.contractEndDate != null)
                ('نهاية العقد', date(p.contractEndDate)),
              if (p.terminationDate != null)
                ('تاريخ انتهاء الخدمة', date(p.terminationDate)),
              ('الحالة', employeeStatusLabel(p.status)),
            ],
          ),
          const AppSectionHeader('الحضور'),
          HrFacts(
            rows: [
              ('الوردية', p.shift?.name ?? '—'),
              ('طريقة الحضور', attendanceTypeLabel(p.attendanceType)),
              ('موقع العمل', place(p)),
              ('مركز التكلفة', p.costCenter?.name ?? '—'),
            ],
          ),
          const AppSectionHeader('البيانات الشخصية'),
          HrFacts(
            rows: [
              ('الرقم القومي / جواز السفر', p.nationalId ?? '—'),
              ('الهاتف', p.phone ?? '—'),
              ('البريد الإلكتروني', p.email ?? '—'),
              ('تاريخ الميلاد', date(p.birthDate)),
              if (p.username != null) ('اسم المستخدم', p.username!),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          const AppNotice(
            message: 'لتعديل أي بيانات تواصل مع إدارة الموارد البشرية.',
          ),
          const SizedBox(height: AppSpace.xl),
        ],
      ],
    );
  }
}

/// Who the file belongs to: initials, name, job and status, in a plain card
/// (no figure here, so no hero).
class _Identity extends StatelessWidget {
  const _Identity({required this.profile});
  final HrEmployeeProfile profile;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final initials = profile.fullName
        .split(' ')
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part.characters.first)
        .join();
    return Container(
      padding: const EdgeInsets.all(AppSpace.sm),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: tokens.line),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tokens.wash,
              shape: BoxShape.circle,
            ),
            child: Text(
              initials,
              style: context.text.section.copyWith(color: tokens.brandStrong),
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(profile.fullName, style: context.text.section),
                if (profile.jobTitle != null)
                  Text(
                    profile.jobTitle!,
                    style: context.text.label.copyWith(color: tokens.ink),
                  ),
                Text(
                  [
                    profile.code,
                    if (profile.department != null) profile.department!.name,
                  ].join(' · '),
                  style: context.text.caption,
                ),
              ],
            ),
          ),
          AppTag(
            employeeStatusLabel(profile.status),
            tone: profile.status == 'ACTIVE' ? AppTone.success : AppTone.danger,
          ),
        ],
      ),
    );
  }
}
