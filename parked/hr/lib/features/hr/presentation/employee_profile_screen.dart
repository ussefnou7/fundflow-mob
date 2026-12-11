import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_toast.dart';
import '../data/hr_repository.dart';
import '../domain/hr_models.dart';
import 'face_consent_sheet.dart';
import 'hr_widgets.dart';

/// «ملف الموظف»: the employee's own file, read only; HR edits it on the web.
/// Its «بصمة الوجه» section is the employee's own: the consent to the use of
/// their face, given and withdrawn here.
class EmployeeProfileScreen extends StatefulWidget {
  const EmployeeProfileScreen({
    super.key,
    required this.repository,
    this.installationId,
  });
  final HrRepository repository;

  /// The phone a consent given here is recorded from.
  final String? installationId;

  @override
  State<EmployeeProfileScreen> createState() => _EmployeeProfileScreenState();
}

class _EmployeeProfileScreenState extends State<EmployeeProfileScreen> {
  HrEmployeeProfile? _profile;
  Object? _error;

  /// The face and its consent; null while face punch is off or unread.
  (HrFaceStatus, HrFaceConsent)? _face;
  bool _faceBusy = false;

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
    await _loadFace();
  }

  /// The face section is extra: without it the file still shows.
  Future<void> _loadFace() async {
    try {
      final status = await widget.repository.faceStatus();
      final consent = status.available
          ? await widget.repository.faceConsent()
          : null;
      if (!mounted) return;
      setState(() => _face = consent == null ? null : (status, consent));
    } catch (_) {
      if (mounted) setState(() => _face = null);
    }
  }

  Future<void> _giveConsent() async {
    setState(() => _faceBusy = true);
    try {
      final answer = await askFaceConsent(
        context,
        repository: widget.repository,
        installationId: widget.installationId,
      );
      if (!mounted) return;
      if (answer == FaceConsentAnswer.agreed) {
        showAppToast(context, 'تم تسجيل الموافقة على بصمة الوجه');
      } else if (answer == FaceConsentAnswer.refused) {
        showAppToast(context, faceConsentRefusedMessage, tone: AppTone.info);
      }
      await _loadFace();
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
    } finally {
      if (mounted) setState(() => _faceBusy = false);
    }
  }

  Future<void> _withdrawConsent() async {
    final confirmed = await showAppConfirm(
      context,
      title: 'سحب الموافقة على بصمة الوجه',
      message:
          'سيتم حذف بصمة الوجه وصور تسجيلها. للبصمة بالوجه بعد ذلك يلزم '
          'الموافقة من جديد ثم تسجيل الوجه مرة أخرى.',
      confirmLabel: 'سحب الموافقة',
      icon: LucideIcons.scanFace,
      danger: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _faceBusy = true);
    try {
      await widget.repository.withdrawFaceConsent();
      if (!mounted) return;
      showAppToast(context, 'تم سحب الموافقة وحذف بصمة الوجه');
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
    } finally {
      if (mounted) {
        setState(() => _faceBusy = false);
        await _loadFace();
      }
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
          if (_face case (final status, final consent)) ...[
            const AppSectionHeader('بصمة الوجه'),
            _FaceConsentFacts(
              status: status,
              consent: consent,
              busy: _faceBusy,
              onConsent: _giveConsent,
              onWithdraw: _withdrawConsent,
            ),
          ],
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

/// The employee's face and their consent to its use: the consent text while
/// none stands, «سحب الموافقة» while there is a consent or a face to remove
/// (a face enrolled before consent was asked has both).
class _FaceConsentFacts extends StatelessWidget {
  const _FaceConsentFacts({
    required this.status,
    required this.consent,
    required this.busy,
    required this.onConsent,
    required this.onWithdraw,
  });

  final HrFaceStatus status;
  final HrFaceConsent consent;
  final bool busy;
  final Future<void> Function() onConsent;
  final Future<void> Function() onWithdraw;

  static String _day(DateTime? value) => value == null
      ? ''
      : '${two(value.day)}/${two(value.month)}/${value.year}';

  @override
  Widget build(BuildContext context) {
    final standing = consent.consented;
    final withdrawable = standing || status.enrolled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HrFacts(
          rows: [
            ('تسجيل الوجه', status.enrolled ? 'مسجل' : 'غير مسجل'),
            (
              'الموافقة',
              standing
                  ? 'تمت في ${_day(consent.consentedAt)}'
                  : consent.withdrawnAt != null
                  ? 'سُحبت في ${_day(consent.withdrawnAt)}'
                  : 'لم تتم',
            ),
          ],
        ),
        const SizedBox(height: AppSpace.xs),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: AppSpace.xs,
          runSpacing: AppSpace.xs,
          children: [
            if (!standing)
              AppPrimaryButton(
                label: 'الموافقة على بصمة الوجه',
                icon: LucideIcons.fileCheck,
                expand: false,
                onPressed: busy ? null : onConsent,
              ),
            if (withdrawable)
              AppPrimaryButton(
                label: 'سحب الموافقة',
                icon: LucideIcons.fileX,
                danger: true,
                expand: false,
                onPressed: busy ? null : onWithdraw,
              ),
          ],
        ),
      ],
    );
  }
}
