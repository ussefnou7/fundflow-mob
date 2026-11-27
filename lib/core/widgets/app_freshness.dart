import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_theme.dart';

class AppFreshnessNotice extends StatelessWidget {
  const AppFreshnessNotice({super.key, required this.savedAt});

  final DateTime savedAt;

  @override
  Widget build(BuildContext context) {
    final local = savedAt.toLocal();
    final minute = local.minute.toString().padLeft(2, '0');
    return Semantics(
      liveRegion: true,
      label: 'نعرض آخر بيانات محفوظة ويجري تحديثها الآن',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: AppTokens.warningTint,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: AppTokens.warning.withValues(alpha: .28)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.history, size: 14, color: AppTokens.warning),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'آخر بيانات محفوظة ${local.hour}:$minute · جارٍ التحديث',
                style: TextStyle(
                  color: context.tokens.ink,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
