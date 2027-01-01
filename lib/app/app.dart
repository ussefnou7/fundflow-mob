import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/currency/company_currencies.dart';
import '../core/widgets/monetizer_loader.dart';
import '../core/widgets/tavros_logo.dart';
import '../core/theme/app_theme.dart';
import '../features/auth/application/auth_controller.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/notifications/application/push_notification_service.dart';
import '../features/workspace/application/workspace_controller.dart';
import '../features/workspace/presentation/workspace_shell.dart';

/// The privacy cover hides the app in the app switcher. The Face ID prompt
/// also makes the app inactive, and covering it then showed a solid green
/// screen through the whole biometric login, so our own prompt is exempt.
/// Leaving the app (hidden / paused) always covers it.
bool shouldObscureApp(
  AppLifecycleState state, {
  required bool biometricPrompt,
}) => !(state == AppLifecycleState.inactive && biometricPrompt);

class FundFlowApp extends StatefulWidget {
  const FundFlowApp({
    super.key,
    required this.authController,
    required this.workspaceController,
    this.pushNotifications,
  });

  final AuthController authController;
  final WorkspaceController workspaceController;
  final PushNotificationService? pushNotifications;

  @override
  State<FundFlowApp> createState() => _FundFlowAppState();
}

class _FundFlowAppState extends State<FundFlowApp> with WidgetsBindingObserver {
  AuthController get authController => widget.authController;
  WorkspaceController get workspaceController => widget.workspaceController;
  PushNotificationService? get pushNotifications => widget.pushNotifications;
  DateTime? _backgroundAt;
  bool _obscured = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final since = _backgroundAt;
      _backgroundAt = null;
      if (since != null &&
          DateTime.now().difference(since) >= const Duration(minutes: 2) &&
          authController.status == AuthStatus.authenticated) {
        authController.logout();
      }
      setState(() => _obscured = false);
    } else {
      if (state == AppLifecycleState.paused ||
          state == AppLifecycleState.hidden) {
        _backgroundAt ??= DateTime.now();
      }
      if (shouldObscureApp(
        state,
        biometricPrompt: authController.biometricPromptActive,
      )) {
        setState(() => _obscured = true);
      }
    }
  }

  /// Puts the open company's currency above the navigator, so that sheets and
  /// dialogs label their amounts as the pages under them do.
  Widget _withCompanyCurrency(Widget navigator) {
    final currencies = workspaceController.currencies;
    if (currencies == null) return navigator;
    return CompanyCurrencyScope(currencies: currencies, child: navigator);
  }

  /// Renders the app with the active Tavros or tenant palette.
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([authController, workspaceController]),
      builder: (context, _) {
        final workspaceTheme = authController.status == AuthStatus.authenticated
            ? workspaceController.context?.theme
            : null;
        return MaterialApp(
          key: ValueKey(
            authController.status == AuthStatus.authenticated
                ? 'user:${authController.user?.id}'
                : authController.status.name,
          ),
          debugShowCheckedModeBanner: false,
          title: 'Tavros',
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: Stack(
              children: [
                _withCompanyCurrency(child ?? const SizedBox.shrink()),
                if (_obscured)
                  const Positioned.fill(
                    child: ColoredBox(color: AppTokens.brownStrong),
                  ),
              ],
            ),
          ),
          theme: AppTheme.light(workspaceTheme ?? FundFlowBrand.brown),
          home: Builder(
            builder: (context) {
              return switch (authController.status) {
                AuthStatus.booting => const _BootScreen(),
                AuthStatus.unauthenticated => LoginScreen(
                  controller: authController,
                ),
                AuthStatus.authenticated => WorkspaceShell(
                  auth: authController,
                  workspace: workspaceController,
                  pushNotifications: pushNotifications,
                ),
                AuthStatus.failed => _BootErrorScreen(
                  controller: authController,
                ),
              };
            },
          ),
        );
      },
    );
  }
}

class _BootScreen extends StatelessWidget {
  const _BootScreen();

  /// Shows the gold Tavros mark while the app opens.
  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppTokens.brownStrong,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TavrosLogo(width: 220),
            SizedBox(height: 32),
            MonetizerLoader(),
            SizedBox(height: 18),
            Text('جارٍ تحميل Tavros…', style: TextStyle(color: Colors.white)),
          ],
        ),
      ),
    );
  }
}

class _BootErrorScreen extends StatelessWidget {
  const _BootErrorScreen({required this.controller});

  final AuthController controller;

  /// Shows the startup error against the platform palette.
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTokens.brownStrong,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  controller.errorMessage ?? 'تعذر الاتصال بالخادم',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: controller.initialize,
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
