import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/app_value.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_panel.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_stat_card.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/app_toast.dart';
import '../application/face_liveness.dart';
import '../application/punch_sensors.dart';
import '../data/hr_repository.dart';
import '../domain/hr_models.dart';
import 'attendance_punch_card.dart';
import 'face_consent_sheet.dart';
import 'hr_widgets.dart';

/// «الحضور والانصراف»: the employee's punch for today. Every time shown is
/// the server's; the phone's clock is only reported with the punch.
class AttendancePunchScreen extends StatefulWidget {
  const AttendancePunchScreen({
    super.key,
    required this.repository,
    required this.sensors,
    this.onBack,
  });

  final HrRepository repository;
  final PunchSensors sensors;

  /// Back to the screen that opened this one (the attendance log).
  final VoidCallback? onBack;

  @override
  State<AttendancePunchScreen> createState() => _AttendancePunchScreenState();
}

class _AttendancePunchScreenState extends State<AttendancePunchScreen> {
  HrToday? _today;

  /// Today's row of the timesheet; null before any accepted punch.
  HrTimesheetDay? _day;
  PunchFix? _fix;
  String? _error;
  bool _loading = true;
  bool _locating = false;
  bool _punching = false;
  bool _punchInProgress = false;
  bool _enrolling = false;

  /// The employee answered «لا أوافق» to the consent text.
  bool _consentRefused = false;

  /// The consent of a face enrolled before consent was asked is asked once
  /// per visit; once answered or closed, the notice goes.
  bool _consentAsked = false;

  /// The punch the employee chose; null follows the expected next one.
  String? _type;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _load();
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final today = await widget.repository.today(
        installationId: widget.sensors.installationId,
      );
      final day = await _dayOf(today);
      if (!mounted) return;
      setState(() {
        _today = today;
        _day = day;
        _type = null;
      });
      if (today.needsPlace && _fix == null) unawaited(_locate());
    } catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// The summary is extra: without it the screen still punches.
  Future<HrTimesheetDay?> _dayOf(HrToday today) async {
    final date = DateTime.tryParse(today.dateTrx);
    if (date == null) return null;
    try {
      final days = await widget.repository.timesheet(from: date, to: date);
      return days.where((d) => d.workDate == today.dateTrx).firstOrNull;
    } catch (_) {
      return null;
    }
  }

  Future<PunchFix> _locate() async {
    setState(() => _locating = true);
    final fix = await widget.sensors.locate();
    if (mounted) {
      setState(() {
        _fix = fix;
        _locating = false;
      });
    }
    return fix;
  }

  /// Finds the allowed place nearest to the phone.
  PunchRange? _range(HrToday today, PunchFix? fix) {
    if (fix == null || !fix.located || today.places.isEmpty) return null;
    PunchRange? best;
    for (final place in today.places) {
      final distance = _distanceM(fix.lat!, fix.lng!, place.lat, place.lng);
      if (best == null || distance < best.distanceM) {
        best = PunchRange(place: place, distanceM: distance);
      }
    }
    return best;
  }

  String _punchType(HrToday today) => _type ?? today.nextPunch;

  Future<void> _punch() async {
    final today = _today;
    if (today == null || _punchInProgress || _locating || _enrolling) return;
    final punchType = _punchType(today);
    _punchInProgress = true;
    try {
      // Enrol before the first punch; cancelling or failing enrolment sends no punch.
      if (today.selfieRequired && !today.faceEnrolled) {
        if (!today.faceAvailable) {
          throw StateError(
            'خدمة بصمة الوجه غير متاحة حاليًا؛ تواصل مع الموارد البشرية',
          );
        }
        if (!today.mayEnrolFace) {
          throw StateError(
            'يجب ربط هذا الهاتف واعتماده قبل تسجيل الوجه لهذه الوردية',
          );
        }
        if (!await _enrol() || !mounted) return;
      }
      final current = _today ?? today;
      final fix = await _locate();
      final range = _range(today, fix);
      String? note;
      final doubtful =
          fix.mocked || (today.needsPlace && (range == null || !range.inside));
      if (doubtful) {
        if (!mounted) return;
        note = await showAppSheet<String>(
          context,
          builder: (context) =>
              _ConfirmSheet(punchType: punchType, fix: fix, range: range),
        );
        if (note == null) return;
      }
      var input = PunchInput(
        punchType: punchType,
        installationId: widget.sensors.installationId,
        // The phone's own clock, so the server can flag a skewed one.
        deviceTime: DateTime.now(),
        lat: fix.lat,
        lng: fix.lng,
        gpsAccuracyM: fix.accuracyM,
        mockLocation: fix.mocked,
        note: note,
      );
      if (current.takesSelfie) {
        // The server draws the action and checks its photo beside the front one.
        final challenge = current.faceAvailable
            ? await widget.repository.faceChallenge()
            : null;
        if (!mounted) return;
        final face = await widget.sensors.captureFace(
          context,
          action: challenge?.action,
        );
        if (face == null || !mounted) return;
        if (face.problem != null) throw StateError(face.problem!);
        if (face.path == null || !face.livenessOk) {
          throw StateError('يجب إكمال التحقق من الوجه لتسجيل البصمة');
        }
        input = input.withSelfie(
          face.path,
          livenessOk: face.livenessOk,
          actionPath: challenge == null
              ? null
              : face.of(poseFor(challenge.action)),
          challengeId: challenge?.id,
        );
      }
      // Busy only once the employee has committed, never behind the sheet.
      setState(() => _punching = true);
      final punch = await widget.repository.punch(input);
      if (!mounted) return;
      final label = punch.punchType == 'IN' ? 'الحضور' : 'الانصراف';
      showAppToast(
        context,
        punch.status == 'PENDING'
            ? 'تم تسجيل $label ${hrClock(punch.punchedAt)} · بانتظار موافقة مديرك'
            : 'تم تسجيل $label ${hrClock(punch.punchedAt)}',
        tone: punch.status == 'PENDING' ? AppTone.info : AppTone.success,
      );
      await _load();
    } catch (error) {
      if (mounted) showAppToast(context, _message(error), tone: AppTone.danger);
    } finally {
      _punchInProgress = false;
      if (mounted) setState(() => _punching = false);
    }
  }

  /// The consent text, then three photos after one live check; the server
  /// keeps the face from then. No photo is taken before the consent.
  Future<bool> _enrol() async {
    if (_enrolling) return false;
    setState(() => _enrolling = true);
    try {
      if (_today?.faceConsentRequired == true && !await _consent()) {
        return false;
      }
      if (!mounted) return false;
      final face = await widget.sensors.captureFace(context, enrol: true);
      if (face == null || !mounted) return false;
      if (face.problem != null) throw StateError(face.problem!);
      if (face.paths.isEmpty || !face.livenessOk) return false;
      Future<void> send() => widget.repository.enrolFace(
        photoPaths: face.paths,
        installationId: widget.sensors.installationId,
        livenessOk: face.livenessOk,
      );
      try {
        await send();
      } on HrApiError catch (error) {
        // A server that asks for the consent the day's answer did not: the
        // photos have not left the phone, so they go once it is given.
        if (error.code != 'FACE_CONSENT_REQUIRED' || !mounted) rethrow;
        if (!await _consent()) return false;
        await send();
      }
      if (!mounted) return false;
      showAppToast(context, 'تم تسجيل الوجه بنجاح');
      await _load();
      return mounted && _today?.faceEnrolled == true;
    } catch (error) {
      if (mounted) showAppToast(context, _message(error), tone: AppTone.danger);
      return false;
    } finally {
      if (mounted) setState(() => _enrolling = false);
    }
  }

  /// Shows the consent text; true once the employee stands by it.
  Future<bool> _consent() async {
    final answer = await askFaceConsent(
      context,
      repository: widget.repository,
      installationId: widget.sensors.installationId,
    );
    if (!mounted) return false;
    setState(() {
      _consentAsked = true;
      _consentRefused = answer == FaceConsentAnswer.refused;
    });
    return answer == FaceConsentAnswer.agreed;
  }

  /// A face enrolled before consent was asked: the punch goes on meanwhile.
  Future<void> _askPendingConsent() async {
    try {
      if (await _consent() && mounted) {
        showAppToast(context, 'تم تسجيل الموافقة على بصمة الوجه');
        await _load();
      }
    } catch (error) {
      if (mounted) showAppToast(context, _message(error), tone: AppTone.danger);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = _today;
    final now = widget.repository.clock.now();
    final notices = today == null
        ? const <Widget>[]
        : <Widget>[
            ?_notice(today),
            if (today.faceConsentPending && !_consentAsked)
              AppNotice(
                title: 'الموافقة على بصمة الوجه',
                message:
                    'سُجّل الوجه قبل العمل بالموافقة على استخدامه. يلزم الاطلاع على نص الموافقة والرد عليه؛ تسجيل البصمة متاح في الأثناء.',
                icon: LucideIcons.fileCheck,
                tone: AppTone.info,
                action: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: AppPrimaryButton(
                    label: 'عرض النص',
                    icon: LucideIcons.fileText,
                    expand: false,
                    onPressed: _punching ? null : _askPendingConsent,
                  ),
                ),
              ),
            if (_consentRefused && !today.faceEnrolled)
              const AppNotice(
                title: faceConsentRefusedTitle,
                message: faceConsentRefusedMessage,
                icon: LucideIcons.scanFace,
                tone: AppTone.warning,
              ),
            if (today.mayEnrolFace)
              AppNotice(
                title: 'تسجيل الوجه',
                message:
                    'مرة واحدة: ثلاث صور لوجهك تُطابق عليها بصماتك على الخادم.',
                icon: LucideIcons.scanFace,
                tone: AppTone.brand,
                action: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: AppPrimaryButton(
                    label: 'تسجيل',
                    icon: LucideIcons.scanFace,
                    expand: false,
                    onPressed: _enrolling || _punching
                        ? null
                        : () async {
                            await _enrol();
                          },
                  ),
                ),
              ),
          ];
    return AppScreen(
      title: 'الحضور والانصراف',
      subtitle: now == null
          ? 'حسب توقيت الخادم'
          : '${hrWeekday(now)} ${two(now.day)} ${hrMonths[now.month - 1]} ${now.year}',
      onBack: widget.onBack,
      onRefresh: () async {
        _fix = null;
        await _load();
      },
      error: today == null ? _error : null,
      onRetry: _load,
      notice: notices.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, notice) in notices.indexed) ...[
                  if (i > 0) const SizedBox(height: AppSpace.xs),
                  notice,
                ],
              ],
            ),
      hero: today == null
          ? (_error == null ? const PunchCardPlaceholder() : null)
          : PunchCard(
              today: today,
              now: now,
              punchType: _punchType(today),
              wait: _punching || _enrolling
                  ? PunchCardWait.sending
                  : _locating
                  ? PunchCardWait.locating
                  : PunchCardWait.none,
              fix: _fix,
              range: _range(today, _fix),
              onPunch: _canPunch(today) && !_enrolling ? _punch : null,
              onType: _canPunch(today) && !_punching && !_locating
                  ? (type) => setState(() => _type = type)
                  : null,
              onRefreshPlace: _locating ? null : _locate,
            ),
      body: today == null
          ? const []
          : [
              _DayDetails(
                today: today,
                day: _day,
                pending: today.punches
                    .where((p) => p.status == 'PENDING')
                    .toList(),
              ),
              const SizedBox(height: AppSpace.xl),
            ],
    );
  }

  /// Any phone punches; one that is not the account's waits for the manager.
  /// Only the bound phone HR revoked is refused.
  bool _canPunch(HrToday today) =>
      !_loading && today.status == 'ACTIVE' && !_revokedHere(today);

  bool _revokedHere(HrToday today) =>
      today.deviceStatus == 'REVOKED' && today.onBoundPhone == true;

  /// What stops or holds this phone's punches, if anything.
  Widget? _notice(HrToday today) {
    final (tone, icon, title, message) = switch (today) {
      _ when today.status != 'ACTIVE' => (
        AppTone.danger,
        LucideIcons.userX,
        'لا يمكن تسجيل البصمة',
        'حالتك الوظيفية: ${employeeStatusLabel(today.status)}.',
      ),
      _ when _revokedHere(today) => (
        AppTone.danger,
        LucideIcons.smartphone,
        'تم إلغاء اعتماد هذا الجهاز',
        'سجّل الدخول بكلمة المرور واربط الجهاز بحسابك من جديد.',
      ),
      _ when today.bindingRequested => (
        AppTone.info,
        LucideIcons.hourglass,
        'طلب ربط هذا الجهاز بانتظار موافقة مديرك',
        'يمكنك تسجيل الحضور والانصراف؛ تبقى البصمات معلقة حتى الموافقة على ربط الجهاز.',
      ),
      _ when today.onBoundPhone == false => (
        AppTone.warning,
        LucideIcons.smartphone,
        'هذا الجهاز غير مربوط بحسابك',
        'البصمة منه تُرسَل لمديرك المباشر للموافقة. لربطه بحسابك سجّل الدخول بكلمة المرور واختر «ربط الجهاز بحسابي».',
      ),
      _ when today.deviceStatus == 'PENDING' => (
        AppTone.info,
        LucideIcons.hourglass,
        'الجهاز بانتظار الاعتماد',
        'يمكنك تسجيل البصمات؛ تبقى معلقة حتى اعتماد الجهاز.',
      ),
      _ => (null, null, null, null),
    };
    if (tone == null) return null;
    return AppNotice(title: title, message: message!, icon: icon!, tone: tone);
  }
}

int _distanceM(double lat1, double lng1, double lat2, double lng2) {
  const earth = 6371000.0;
  double rad(double deg) => deg * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.pow(math.sin(dLng / 2), 2);
  return (earth * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))).round();
}

/// What the punch card does not say about today: the hours the timesheet
/// worked out, lateness, overtime and the punches still held for approval,
/// which count only once approved. Shows nothing on an ordinary day.
class _DayDetails extends StatelessWidget {
  const _DayDetails({
    required this.today,
    required this.day,
    required this.pending,
  });

  final HrToday today;
  final HrTimesheetDay? day;
  final List<HrPunch> pending;

  /// The day's results worth a card of their own.
  List<(String, String, AppTone)> _figures(HrTimesheetDay day) {
    final finished = day.checkIn != null && day.checkOut != null;
    return [
      // The card already shows the time between the two punches.
      if (finished && day.workedMinutes != today.elapsedMinutes)
        ('ساعات العمل', hrDuration(day.workedMinutes), AppTone.brand),
      if (day.lateMinutes > 0)
        ('التأخير', hrDuration(day.lateMinutes), AppTone.warning),
      if (day.earlyLeaveMinutes > 0)
        ('الانصراف المبكر', hrDuration(day.earlyLeaveMinutes), AppTone.warning),
      if (day.permissionMinutes > 0)
        ('الإذن', hrDuration(day.permissionMinutes), AppTone.info),
      if (day.overtimeMinutes > 0)
        ('الإضافي', hrDuration(day.overtimeMinutes), AppTone.success),
    ];
  }

  /// Lists the results, then the held punches.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final day = this.day;
    final figures = day == null
        ? const <(String, String, AppTone)>[]
        : _figures(day);
    final showDay =
        day != null &&
        (figures.isNotEmpty || day.missingPunch || day.status != 'PRESENT');
    if (!showDay && pending.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSectionHeader('ملخص اليوم'),
        if (showDay) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  day.shift?.name ?? 'الوردية',
                  style: context.text.label,
                ),
              ),
              dayStatusTag(day),
            ],
          ),
          const SizedBox(height: AppSpace.xs),
          AppStatGrid(
            columns: 3,
            children: [
              for (final (label, value, tone) in figures)
                AppStatCard(
                  label: label,
                  value: AppValue.text(value),
                  tone: tone,
                  tintValue: tone != AppTone.brand,
                ),
            ],
          ),
          if (day.overtimeMinutes > day.approvedOvertimeMinutes &&
              day.lines.any(
                (l) => l.lineType == 'OVERTIME' && l.status == 'DRAFT',
              )) ...[
            const SizedBox(height: AppSpace.xs),
            Text(
              'الوقت الإضافي بانتظار موافقة المدير',
              style: context.text.caption,
            ),
          ],
        ],
        if (pending.isNotEmpty) ...[
          if (showDay) const SizedBox(height: AppSpace.sm),
          Container(
            decoration: appPanelDecoration(tokens),
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
            child: Column(
              children: [
                for (final (i, punch) in pending.indexed)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      border: i == 0
                          ? null
                          : Border(top: BorderSide(color: tokens.line)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          punch.punchType == 'IN'
                              ? LucideIcons.logIn
                              : LucideIcons.logOut,
                          size: 17,
                          color: AppTokens.info,
                        ),
                        const SizedBox(width: AppSpace.xs),
                        Expanded(
                          child: Text(
                            '${punchTypeLabel(punch.punchType)} ${hrClock(punch.punchedAt)}',
                            style: context.text.label.copyWith(
                              color: tokens.ink,
                            ),
                          ),
                        ),
                        const AppTag(
                          'معلّقة للمراجعة',
                          tone: AppTone.info,
                          icon: LucideIcons.hourglass,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Shown when the phone is out of range, has no location or reports a fake
/// one. The punch still goes through; the employee may say why.
class _ConfirmSheet extends StatefulWidget {
  const _ConfirmSheet({
    required this.punchType,
    required this.fix,
    required this.range,
  });

  final String punchType;
  final PunchFix fix;
  final PunchRange? range;

  @override
  State<_ConfirmSheet> createState() => _ConfirmSheetState();
}

class _ConfirmSheetState extends State<_ConfirmSheet> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final range = widget.range;
    final reason = widget.fix.mocked
        ? 'الجهاز يُظهر موقعًا غير حقيقي.'
        : !widget.fix.located
        ? widget.fix.problem ?? 'تعذّر تحديد موقعك.'
        : range == null
        ? 'لا توجد مواقع محددة لحضورك.'
        : 'أنت على بعد ${range.distanceM} م من ${range.place.name}، والنطاق المسموح ${range.place.radiusM} م.';
    return AppSheetScaffold(
      title: widget.punchType == 'IN'
          ? 'تأكيد تسجيل الحضور'
          : 'تأكيد تسجيل الانصراف',
      subtitle: 'ستُسجَّل البصمة مع ملاحظة للموارد البشرية',
      footer: AppSheetActions(
        primaryLabel: 'تسجيل البصمة',
        primaryIcon: LucideIcons.fingerprint,
        onPrimary: () => Navigator.pop(context, _note.text.trim()),
        secondaryLabel: 'إلغاء',
        onSecondary: () => Navigator.pop(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppNotice(
            message: reason,
            icon: LucideIcons.triangleAlert,
            tone: AppTone.warning,
          ),
          const SizedBox(height: AppSpace.sm),
          AppTextField(
            label: 'ملاحظة',
            hint: 'اختياري',
            helper: 'مثال: في موقع العميل بتكليف من المدير',
            controller: _note,
            maxLength: 500,
            showCounter: false,
            minLines: 2,
            maxLines: 3,
          ),
        ],
      ),
    );
  }
}

/// What the employee reads: a check that stopped the punch says why, without
/// Dart's "Bad state:" prefix; anything else as it describes itself.
String _message(Object error) =>
    error is StateError ? error.message : error.toString();
