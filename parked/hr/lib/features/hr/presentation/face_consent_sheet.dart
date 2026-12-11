import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/app_error_text.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_sheet.dart';
import '../data/hr_repository.dart';
import '../domain/hr_models.dart';

/// The employee's answer to the consent text.
enum FaceConsentAnswer {
  /// A standing consent to the current text, given now or before.
  agreed,

  /// «لا أوافق»: no face is enrolled.
  refused,

  /// The sheet was closed without an answer.
  closed,
}

/// What the employee is told after «لا أوافق».
const faceConsentRefusedTitle = 'لم تتم الموافقة على بصمة الوجه';
const faceConsentRefusedMessage =
    'لن يُسجَّل الوجه. يلزم الاتفاق مع الموارد البشرية على طريقة حضور أخرى.';

/// Reads the current consent text and, unless the employee already stands by
/// it, shows it in «الموافقة على بصمة الوجه». Nothing about the face is
/// sent before [FaceConsentAnswer.agreed]. Throws when the text cannot be
/// read.
Future<FaceConsentAnswer> askFaceConsent(
  BuildContext context, {
  required HrRepository repository,
  String? installationId,
}) async {
  final consent = await repository.faceConsent();
  if (consent.consented) return FaceConsentAnswer.agreed;
  if (!context.mounted) return FaceConsentAnswer.closed;
  final answer = await showAppSheet<FaceConsentAnswer>(
    context,
    builder: (context) => FaceConsentSheet(
      repository: repository,
      consent: consent,
      installationId: installationId,
    ),
  );
  return answer ?? FaceConsentAnswer.closed;
}

/// «الموافقة على بصمة الوجه»: the server's text as it is, its version, and
/// the two answers. A text that changed meanwhile is read again and shown
/// with a notice, to be agreed to anew.
class FaceConsentSheet extends StatefulWidget {
  const FaceConsentSheet({
    super.key,
    required this.repository,
    required this.consent,
    this.installationId,
  });

  final HrRepository repository;
  final HrFaceConsent consent;
  final String? installationId;

  @override
  State<FaceConsentSheet> createState() => _FaceConsentSheetState();
}

class _FaceConsentSheetState extends State<FaceConsentSheet> {
  late HrFaceConsent _consent = widget.consent;
  bool _busy = false;

  /// Set when the text changed under the employee, or the answer failed.
  (AppTone, String)? _notice;

  Future<void> _agree() async {
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final given = await widget.repository.giveFaceConsent(
        version: _consent.version,
        installationId: widget.installationId,
      );
      if (!mounted) return;
      if (given.consented) {
        Navigator.pop(context, FaceConsentAnswer.agreed);
        return;
      }
      setState(() => _consent = given);
    } on HrApiError catch (error) {
      if (error.code != 'FACE_CONSENT_STALE') {
        if (mounted) setState(() => _notice = (AppTone.danger, error.message));
        return;
      }
      await _reload(error.message);
    } catch (error) {
      if (mounted) {
        setState(() => _notice = (AppTone.danger, appErrorText(error)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The text changed: the new one replaces it, to be read and agreed to.
  Future<void> _reload(String message) async {
    try {
      final fresh = await widget.repository.faceConsent();
      if (!mounted) return;
      if (fresh.consented) {
        Navigator.pop(context, FaceConsentAnswer.agreed);
        return;
      }
      setState(() {
        _consent = fresh;
        _notice = (AppTone.warning, message);
      });
    } catch (error) {
      if (mounted) {
        setState(() => _notice = (AppTone.danger, appErrorText(error)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final notice = _notice;
    return AppSheetScaffold(
      title: 'الموافقة على بصمة الوجه',
      // The version reads left to right inside the Arabic line.
      subtitle: 'نسخة النص \u2066${_consent.version}\u2069',
      closeEnabled: !_busy,
      onClose: () => Navigator.pop(context, FaceConsentAnswer.closed),
      footer: AppSheetActions(
        primaryLabel: 'أوافق',
        primaryIcon: LucideIcons.check,
        busy: _busy,
        busyLabel: 'جارٍ التسجيل…',
        onPrimary: _consent.text.trim().isEmpty ? null : _agree,
        secondaryLabel: 'لا أوافق',
        onSecondary: () => Navigator.pop(context, FaceConsentAnswer.refused),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (notice != null) ...[
            AppNotice(
              message: notice.$2,
              tone: notice.$1,
              icon: notice.$1 == AppTone.warning
                  ? LucideIcons.fileWarning
                  : LucideIcons.triangleAlert,
            ),
            const SizedBox(height: AppSpace.sm),
          ],
          Text(
            _consent.text.trim(),
            key: const ValueKey('face-consent-text'),
            style: context.text.body,
          ),
        ],
      ),
    );
  }
}
