import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/widgets/tavros_logo.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/application/auth_controller.dart';

class HomePlaceholder extends StatelessWidget {
  const HomePlaceholder({super.key, required this.controller});

  final AuthController controller;

  /// Shows the Tavros identity in the empty workspace.
  @override
  Widget build(BuildContext context) {
    final user = controller.user!;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: context.tokens.brandStrong,
        foregroundColor: Colors.white,
        toolbarHeight: 84,
        title: const TavrosLogo(width: 80),
        actions: [
          IconButton(
            tooltip: 'تسجيل الخروج',
            onPressed: controller.submitting ? null : controller.logout,
            icon: const Icon(LucideIcons.logOut),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.wallet, size: 48, color: context.tokens.brand),
              const SizedBox(height: 18),
              Text(
                'أهلًا، ${user.name}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                'تم تسجيل الدخول بنجاح. شاشة العهدة هي المرحلة التالية.',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.tokens.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
