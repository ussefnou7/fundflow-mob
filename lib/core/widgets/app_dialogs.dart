import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_text.dart';
import '../theme/app_theme.dart';
import 'app_edge_back.dart';
import 'app_sheet.dart';
import 'app_text_field.dart';

/// Asks a yes/no question in the app's bottom sheet instead of a dialog.
/// Returns true only when the person confirms.
Future<bool> showAppConfirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'إلغاء',
  IconData? icon,
  bool danger = false,
  bool dismissible = true,
}) async {
  final confirmed = await showAppSheet<bool>(
    context,
    dismissible: dismissible,
    builder: (context) => AppSheetScaffold(
      title: title,
      closeEnabled: dismissible,
      footer: AppSheetActions(
        primaryLabel: confirmLabel,
        destructive: danger,
        onPrimary: () => Navigator.pop(context, true),
        secondaryLabel: cancelLabel,
        onSecondary: () => Navigator.pop(context, false),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: (danger ? AppTone.danger : AppTone.brand).background(
                context.tokens,
              ),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(
              icon ??
                  (danger ? LucideIcons.triangleAlert : LucideIcons.circleHelp),
              size: 20,
              color: (danger ? AppTone.danger : AppTone.brand).foreground(
                context.tokens,
              ),
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(child: Text(message, style: context.text.body)),
        ],
      ),
    ),
  );
  return confirmed == true;
}

/// One option in [showAppChoiceSheet].
class AppChoice<T> {
  const AppChoice(this.value, this.label, {this.icon, this.caption});

  final T value;
  final String label;
  final IconData? icon;
  final String? caption;
}

/// Picks one action from a short list (camera or gallery, which maps app)
/// in the app's bottom sheet, instead of a popup menu.
Future<T?> showAppChoiceSheet<T>(
  BuildContext context, {
  required String title,
  required List<AppChoice<T>> choices,
}) => showAppSheet<T>(
  context,
  builder: (context) => AppSheetScaffold(
    title: title,
    bodyPadding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final choice in choices)
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            leading: choice.icon == null
                ? null
                : Icon(choice.icon, color: context.tokens.brand, size: 20),
            title: Text(
              choice.label,
              style: context.text.label.copyWith(color: context.tokens.ink),
            ),
            subtitle: choice.caption == null
                ? null
                : Text(choice.caption!, style: context.text.caption),
            trailing: Icon(
              LucideIcons.chevronLeft,
              size: 18,
              color: context.tokens.muted,
            ),
            onTap: () => Navigator.pop(context, choice.value),
          ),
      ],
    ),
  ),
);

/// The app's on/off row: a label, an optional hint and a switch. [boxed]
/// draws it as its own light card, for use outside a form.
class AppSwitchTile extends StatelessWidget {
  const AppSwitchTile({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.hint,
    this.boxed = false,
  });

  final String label;
  final String? hint;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool boxed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final tile = SwitchListTile.adaptive(
      contentPadding: EdgeInsets.symmetric(horizontal: boxed ? 14 : 0),
      title: Text(label, style: context.text.label.copyWith(color: tokens.ink)),
      subtitle: hint == null ? null : Text(hint!, style: context.text.caption),
      value: value,
      onChanged: onChanged,
    );
    if (!boxed) return tile;
    return Container(
      decoration: BoxDecoration(
        color: tokens.sunken,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: tokens.line),
      ),
      child: tile,
    );
  }
}

/// The app's tick row for choosing several records from a list.
class AppCheckTile extends StatelessWidget {
  const AppCheckTile({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.hint,
  });

  final String label;
  final String? hint;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => CheckboxListTile(
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    value: value,
    onChanged: onChanged == null ? null : (v) => onChanged!(v == true),
    title: Text(
      label,
      style: context.text.label.copyWith(color: context.tokens.ink),
    ),
    subtitle: hint == null ? null : Text(hint!, style: context.text.caption),
  );
}

/// The system time picker in the app's colours and font, like
/// `showAppDatePicker`.
Future<TimeOfDay?> showAppTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
}) => showTimePicker(
  context: context,
  initialTime: initialTime,
  builder: (context, child) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    // Always the 12-hour dial with ص/م, whatever the phone's own setting.
    final media = MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false);
    return MediaQuery(
      data: media,
      child: Theme(
        data: theme.copyWith(
          timePickerTheme: theme.timePickerTheme.copyWith(
            backgroundColor: Colors.white,
            dialHandColor: tokens.brand,
            hourMinuteColor: tokens.wash,
            hourMinuteTextColor: tokens.brandStrong,
            dayPeriodColor: tokens.wash,
            helpTextStyle: context.text.label,
          ),
        ),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
    );
  },
);

/// Shows a photo full screen on a dark backdrop, pinch to zoom, with a close
/// button: invoices, report photos, any attached image.
Future<void> showAppImageViewer(
  BuildContext context,
  Uint8List bytes, {
  String? label,
}) => showDialog<void>(
  context: context,
  builder: (context) => Dialog(
    insetPadding: const EdgeInsets.all(14),
    backgroundColor: Colors.black87,
    child: Stack(
      children: [
        Positioned.fill(
          child: InteractiveViewer(
            minScale: .8,
            maxScale: 5,
            child: Center(
              child: Image.memory(
                bytes,
                fit: BoxFit.contain,
                semanticLabel: label,
              ),
            ),
          ),
        ),
        PositionedDirectional(
          top: 8,
          end: 8,
          child: IconButton.filled(
            tooltip: 'إغلاق',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(LucideIcons.x),
          ),
        ),
      ],
    ),
  ),
);

/// Asks for a reason before a rejection or cancellation, in the app's sheet.
/// Returns the trimmed reason, or null when the person backs out.
Future<String?> showAppReasonSheet(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String label = 'السبب',
  String? message,
  bool danger = true,
  int maxLength = 1000,
}) => showAppSheet<String>(
  context,
  builder: (context) => _ReasonSheet(
    title: title,
    confirmLabel: confirmLabel,
    label: label,
    message: message,
    danger: danger,
    maxLength: maxLength,
  ),
);

class _ReasonSheet extends StatefulWidget {
  const _ReasonSheet({
    required this.title,
    required this.confirmLabel,
    required this.label,
    required this.message,
    required this.danger,
    required this.maxLength,
  });

  final String title, confirmLabel, label;
  final String? message;
  final bool danger;
  final int maxLength;

  @override
  State<_ReasonSheet> createState() => _ReasonSheetState();
}

class _ReasonSheetState extends State<_ReasonSheet> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = _reason.text.trim();
    return AppSheetScaffold(
      title: widget.title,
      footer: AppSheetActions(
        primaryLabel: widget.confirmLabel,
        destructive: widget.danger,
        onPrimary: text.isEmpty ? null : () => Navigator.pop(context, text),
        secondaryLabel: 'إلغاء',
        onSecondary: () => Navigator.pop(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.message != null) ...[
            Text(widget.message!, style: context.text.body),
            const SizedBox(height: AppSpace.sm),
          ],
          AppTextField(
            label: widget.label,
            required: true,
            autofocus: true,
            controller: _reason,
            maxLines: 3,
            maxLength: widget.maxLength,
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    );
  }
}

/// Asks before leaving a page whose entries are not saved. Saving closes the
/// page with [Navigator.pop], which this never stops.
class AppUnsavedGuard extends StatelessWidget {
  // Guards [child] only while [changed] is true.
  const AppUnsavedGuard({
    super.key,
    required this.changed,
    required this.child,
  });

  final bool changed;
  final Widget child;

  /// Catches the back button and the back gesture alike.
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !changed,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop) return;
      final leave = await showAppConfirm(
        context,
        title: 'الخروج دون حفظ',
        message: 'لم تُحفظ البيانات التي أدخلتها. هل تريد الخروج؟',
        confirmLabel: 'خروج دون حفظ',
        cancelLabel: 'متابعة الإدخال',
        danger: true,
      );
      if (leave && context.mounted) Navigator.pop(context);
    },
    // iOS turns its own edge swipe off while leaving needs an answer.
    child: AppEdgeBack(
      enabled: changed,
      onBack: () => Navigator.maybePop(context),
      child: child,
    ),
  );
}
