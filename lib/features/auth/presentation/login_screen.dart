import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/widgets/monetizer_loader.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/widgets/public_links.dart';
import '../../../core/widgets/tavros_logo.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_text_field.dart';
import '../application/auth_controller.dart';
import '../data/biometric_auth_coordinator.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.controller});

  final AuthController controller;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _tenant;
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    _tenant = TextEditingController(text: widget.controller.savedTenant);
  }

  @override
  void dispose() {
    _tenant.dispose();
    _username.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!_formKey.currentState!.validate()) return;
    final success = await widget.controller.login(
      tenant: _tenant.text,
      username: _username.text,
      password: _password.text,
      code: widget.controller.mfaRequired ? _code.text : null,
    );
    if (!success && mounted) {
      setState(() {});
      return;
    }
    final offer = widget.controller.biometricOffer;
    if (offer != null && mounted) {
      final (title, message, action) = switch (offer.reason) {
        BindingReason.phoneOfOtherAccount => (
          'هذا الجهاز مربوط بحساب آخر',
          'تقدر تدخل فقط من غير ربط، أو تربط الجهاز بحسابك فيُلغى ربطه بالحساب الآخر بعد موافقة مديرك المباشر.',
          'ربط الجهاز بحسابي',
        ),
        BindingReason.accountOnOtherPhone => (
          'حسابك مربوط بجهاز آخر',
          'تقدر تدخل فقط من غير ربط، أو تربط هذا الجهاز بحسابك بدل جهازك السابق بعد موافقة مديرك المباشر.',
          'ربط الجهاز بحسابي',
        ),
        BindingReason.unbound => (
          'ربط هذا الجهاز بحسابك',
          'الجهاز المربوط تدخل منه ببصمة الجهاز بدل كلمة المرور. الربط يحتاج موافقة مديرك المباشر.',
          'ربط الجهاز بحسابي',
        ),
        BindingReason.renew => (
          'تفعيل الدخول بالبصمة',
          'هذا الجهاز مربوط بحسابك. فعّل الدخول ببصمة الجهاز بدل كلمة المرور.',
          'تفعيل',
        ),
      };
      final bind = await showAppConfirm(
        context,
        title: title,
        message: message,
        confirmLabel: action,
        cancelLabel: 'دخول فقط',
        icon: LucideIcons.smartphone,
        dismissible: false,
      );
      if (bind) {
        final awaiting = await widget.controller.bindOfferedDevice();
        if (mounted) {
          showAppToast(context, switch (awaiting) {
            null => widget.controller.errorMessage ?? 'تعذر ربط الجهاز',
            true => 'تم إرسال طلب ربط الجهاز لمديرك المباشر',
            false => 'تم ربط الجهاز بحسابك',
          }, tone: awaiting == null ? AppTone.danger : AppTone.success);
        }
      }
      widget.controller.completeLogin();
    }
  }

  /// Centers the sign-in content and lets the form scroll when the keyboard opens.
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: AppTokens.brownStrong,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0, -.68),
                  radius: 1.1,
                  colors: [
                    Color(0xFF46342B),
                    Color(0xFF33261F),
                    AppTokens.brownStrong,
                  ],
                  stops: [0, .59, 1],
                ),
              ),
            ),
            const Align(
              alignment: Alignment.bottomCenter,
              child: FractionallySizedBox(
                widthFactor: 1,
                heightFactor: .53,
                child: CustomPaint(painter: _LoginWavePainter()),
              ),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 20,
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const _LoginHeader(),
                              const SizedBox(height: 18),
                              _buildSignInForm(),
                              const SizedBox(height: 10),
                              const PublicLinks(color: Colors.white),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Keeps credentials, verification, and available sign-in actions in one card.
  Widget _buildSignInForm() {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppTokens.brownLine),
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2050321D),
            blurRadius: 29,
            offset: Offset(0, 14),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'تسجيل الدخول',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: AppTokens.brownInk,
                ),
              ),
              const SizedBox(height: 14),
              if (widget.controller.errorMessage case final message?) ...[
                _ErrorBox(message: message),
                const SizedBox(height: 12),
              ],
              _LoginField(
                label: 'كود العميل',
                icon: LucideIcons.building2,
                controller: _tenant,
                textCapitalization: TextCapitalization.characters,
                autofillHints: const [AutofillHints.organizationName],
                inputFormatters: [LengthLimitingTextInputFormatter(50)],
              ),
              _LoginField(
                label: 'اسم الدخول',
                icon: LucideIcons.userRound,
                controller: _username,
                autofillHints: const [AutofillHints.username],
                inputFormatters: [LengthLimitingTextInputFormatter(80)],
              ),
              _LoginField(
                label: 'كلمة المرور',
                icon: LucideIcons.lockKeyhole,
                controller: _password,
                obscureText: _obscurePassword,
                suffixIcon: IconButton(
                  tooltip: _obscurePassword
                      ? 'إظهار كلمة المرور'
                      : 'إخفاء كلمة المرور',
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword ? LucideIcons.eye : LucideIcons.eyeOff,
                    size: 19,
                  ),
                ),
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
              ),
              if (widget.controller.mfaRequired)
                _LoginField(
                  label: 'رمز التحقق',
                  icon: LucideIcons.shieldCheck,
                  controller: _code,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  onSubmitted: (_) => _submit(),
                ),
              _buildSignInActions(),
            ],
          ),
        ),
      ),
    );
  }

  /// Offers biometric sign-in alongside credentials on enrolled devices.
  Widget _buildSignInActions() {
    final controller = widget.controller;
    return Row(
      children: [
        Expanded(
          child: FilledButton(
            onPressed: controller.submitting ? null : _submit,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              backgroundColor: AppTokens.brownPrimary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: controller.submitting
                ? const SizedBox.square(dimension: 22, child: MonetizerLoader())
                : const Text(
                    'دخول',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
          ),
        ),
        if (controller.biometricLoginAvailable) ...[
          const SizedBox(width: 9),
          IconButton.outlined(
            tooltip: 'الدخول ببصمة الجهاز',
            onPressed: controller.submitting
                ? null
                : controller.loginWithBiometrics,
            style: IconButton.styleFrom(
              backgroundColor: AppTokens.brownTint,
              foregroundColor: AppTokens.brownPrimary,
              minimumSize: const Size.square(46),
              side: const BorderSide(color: AppTokens.brownLine),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: const Icon(LucideIcons.fingerprint),
          ),
        ],
      ],
    );
  }
}

/// Positions the full Tavros mark and slogan above the form.
class _LoginHeader extends StatelessWidget {
  /// Displays the product identity independently of the tenant palette.
  const _LoginHeader();

  /// Shows the gold logo large on the dark sign-in surface, with the slogan under it.
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const TavrosLogo(width: 236),
        const SizedBox(height: 16),
        const Text(
          'إدارة أعمال شركتك تبدأ من هنا',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}

class _LoginField extends StatelessWidget {
  const _LoginField({
    required this.label,
    required this.icon,
    required this.controller,
    this.obscureText = false,
    this.suffixIcon,
    this.textCapitalization = TextCapitalization.none,
    this.autofillHints,
    this.textInputAction = TextInputAction.next,
    this.inputFormatters,
    this.onSubmitted,
  });

  final String label;
  final IconData icon;
  final TextEditingController controller;
  final bool obscureText;
  final Widget? suffixIcon;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofillHints;
  final TextInputAction textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onSubmitted;

  /// The shared field, with the sign-in hints for the password manager.
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 13),
    child: AppTextField(
      label: label,
      controller: controller,
      prefixIcon: icon,
      suffix: suffixIcon,
      obscureText: obscureText,
      textCapitalization: textCapitalization,
      autofillHints: autofillHints,
      textInputAction: textInputAction,
      inputFormatters: inputFormatters,
      onSubmitted: onSubmitted,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.right,
      validator: (value) =>
          value == null || value.trim().isEmpty ? '$label مطلوب' : null,
    ),
  );
}

/// Colors the lower half of the sign-in background along one broad curve.
class _LoginWavePainter extends CustomPainter {
  /// Uses a static gradient that follows the available viewport.
  const _LoginWavePainter();

  /// Draws the matching web and mobile wave with a diagonal brown gradient.
  @override
  void paint(Canvas canvas, Size size) {
    final wave = Path()
      ..moveTo(0, size.height * .27)
      ..cubicTo(
        size.width * .319,
        size.height * .536,
        size.width * .598,
        size.height * .166,
        size.width,
        size.height * .074,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    final gradient = const LinearGradient(
      begin: Alignment(-.58, -1),
      end: Alignment(.58, 1),
      colors: [
        Color(0xFF4A372D),
        Color(0xFF523B2F),
        Color(0xFF5A4031),
        AppTokens.brownPrimary,
      ],
      stops: [0, .4, .7, 1],
    );
    canvas.drawPath(
      wave,
      Paint()..shader = gradient.createShader(Offset.zero & size),
    );
  }

  /// The decoration depends only on the canvas size.
  @override
  bool shouldRepaint(covariant _LoginWavePainter oldDelegate) => false;
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.dangerLight,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            LucideIcons.circleAlert,
            color: AppColors.danger,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: AppColors.danger,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
