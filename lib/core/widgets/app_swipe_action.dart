import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_theme.dart';

/// Reveals a safe quick action and always snaps the row back into place.
class AppSwipeAction extends StatelessWidget {
  const AppSwipeAction({
    super.key,
    required this.dismissKey,
    required this.child,
    required this.onAction,
    this.label = 'فتح ومراجعة',
    this.icon = LucideIcons.scanSearch,
  });

  final Key dismissKey;
  final Widget child;
  final VoidCallback onAction;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Dismissible(
    key: dismissKey,
    direction: DismissDirection.horizontal,
    dismissThresholds: const {
      DismissDirection.startToEnd: .28,
      DismissDirection.endToStart: .28,
    },
    confirmDismiss: (_) async {
      HapticFeedback.selectionClick();
      onAction();
      return false;
    },
    background: _SwipeBackground(
      label: label,
      icon: icon,
      alignment: AlignmentDirectional.centerStart,
    ),
    secondaryBackground: _SwipeBackground(
      label: label,
      icon: icon,
      alignment: AlignmentDirectional.centerEnd,
    ),
    child: child,
  );
}

class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({
    required this.label,
    required this.icon,
    required this.alignment,
  });

  final String label;
  final IconData icon;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) => Container(
    alignment: alignment,
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
    decoration: BoxDecoration(
      color: context.tokens.brandStrong,
      borderRadius: BorderRadius.circular(AppRadius.lg),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: Colors.white),
        const SizedBox(width: AppSpace.xs),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );
}
