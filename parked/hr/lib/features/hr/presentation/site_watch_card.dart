import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_sheet.dart';
import '../application/site_watch.dart';

/// The site watch on the punch screen: running until the punch-out, or what
/// the employee must allow for it to run.
class SiteWatchCard extends StatelessWidget {
  const SiteWatchCard({
    super.key,
    required this.status,
    required this.locationName,
    required this.batteryRestricted,
    required this.onEnable,
    required this.onBattery,
  });

  final SiteWatchStatus status;
  final String locationName;
  final bool batteryRestricted;
  final VoidCallback onEnable;
  final VoidCallback onBattery;

  @override
  Widget build(BuildContext context) {
    if (status == SiteWatchStatus.none) return const SizedBox.shrink();
    final running = status == SiteWatchStatus.running;
    final (fg, bg, icon, title, body) = switch (status) {
      SiteWatchStatus.running => (
        AppTokens.info,
        AppTokens.infoTint,
        LucideIcons.mapPinCheck,
        'مراقبة الموقع مفعّلة حتى الانصراف',
        'يصل لمديرك إشعار لو غادرت $locationName أثناء الدوام أو أوقفت خدمة الموقع.',
      ),
      SiteWatchStatus.servicesOff => (
        AppTokens.danger,
        AppTokens.dangerTint,
        LucideIcons.mapPinOff,
        'خدمة الموقع مغلقة',
        'شغّل خدمة الموقع على الهاتف. إغلاقها أثناء الدوام يُبلَّغ لمديرك.',
      ),
      _ => (
        AppTokens.warning,
        AppTokens.warningTint,
        LucideIcons.mapPin,
        'مطلوب السماح بالموقع طوال الوقت',
        'شركتك تراقب مغادرة موقع العمل أثناء الدوام. بدون هذا الإذن يظهر لمديرك أن الاتصال انقطع.',
      ),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 19, color: fg),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: fg,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      body,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.7,
                        color: context.tokens.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!running) ...[
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: onEnable,
              icon: const Icon(LucideIcons.settings, size: 18),
              label: Text(
                status == SiteWatchStatus.servicesOff
                    ? 'فتح إعدادات الموقع'
                    : 'السماح بالموقع طوال الوقت',
              ),
            ),
          ],
          if (running && batteryRestricted) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: onBattery,
              icon: const Icon(LucideIcons.batteryWarning, size: 18),
              label: const Text('إيقاف توفير البطارية للتطبيق'),
            ),
          ],
        ],
      ),
    );
  }
}

/// The disclosure the stores ask for before the background location prompt.
/// True when the employee agreed to go on to the system's prompt.
Future<bool> showSiteWatchDisclosure(BuildContext context) async =>
    await showAppSheet<bool>(
      context,
      builder: (context) => AppSheetScaffold(
        title: 'مراقبة الحضور في موقع العمل',
        footer: AppSheetActions(
          primaryLabel: 'متابعة',
          primaryIcon: LucideIcons.mapPin,
          onPrimary: () => Navigator.pop(context, true),
          secondaryLabel: 'ليس الآن',
          onSecondary: () => Navigator.pop(context, false),
        ),
        child: Text(
          'يستخدم التطبيق موقعك أثناء الدوام فقط، من بصمة الحضور حتى بصمة '
          'الانصراف، حتى يعرف إذا كنت داخل موقع العمل الذي بصمت منه.\n\n'
          'لا نحفظ مسارك ولا أماكنك. يُرسل للشركة فقط: داخل الموقع أم '
          'خارجه، والمسافة من الموقع.\n\n'
          'إذا غادرت الموقع أو أوقفت خدمة الموقع أثناء الدوام، يصل إشعار '
          'لمديرك.\n\n'
          '${Platform.isAndroid ? 'في الشاشة التالية اختر «السماح طوال الوقت».' : 'في الرسالة التالية اختر «السماح دائمًا».'}',
          style: TextStyle(
            fontSize: 13.5,
            height: 1.8,
            color: context.tokens.ink,
          ),
        ),
      ),
    ) ??
    false;
