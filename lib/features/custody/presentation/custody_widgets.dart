import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_screen.dart';

/// The screen's title card; kept for screens not yet on [AppScreen].
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
  });
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) =>
      AppScreenTitle(title: title, subtitle: subtitle, actions: [?action]);
}

/// A failed load with a retry; kept for screens not yet on [AppScreen].
class MessagePanel extends StatelessWidget {
  const MessagePanel({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) =>
      AppErrorPanel(error: message, onRetry: onRetry);
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, this.fontSize = 11});
  final String label;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final (color, background) = switch (label) {
      'مرفوض' => (AppTokens.danger, AppTokens.dangerTint),
      'بانتظار الاستلام' ||
      'غير مصفّى' => (AppTokens.warning, AppTokens.warningTint),
      _ => (AppTokens.success, AppTokens.successTint),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// A square action under the hero; kept for screens not yet on [AppScreen].
class QuickActionTile extends StatelessWidget {
  const QuickActionTile({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.primary = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) => AppActionTile(
    action: AppQuickAction(
      label: label,
      icon: icon,
      onTap: onTap,
      primary: primary,
    ),
  );
}

/// Tabs with counts; kept for screens not yet on [AppTabs].
class LedgerTabs<T> extends StatelessWidget {
  const LedgerTabs({
    super.key,
    required this.value,
    required this.tabs,
    required this.onChanged,
  });

  final T value;
  final List<(T, String, int)> tabs;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => AppTabs<T>(
    value: value,
    tabs: [
      for (final (tab, label, count) in tabs) AppTab(tab, label, count: count),
    ],
    onChanged: onChanged,
  );
}
