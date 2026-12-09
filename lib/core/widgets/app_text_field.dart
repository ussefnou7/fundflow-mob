import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_text.dart';
import '../theme/app_theme.dart';

/// The one text field: the label (with * when required) in the same place as
/// every other form field, a fixed height, the shared focus and error look,
/// a clear button on one-line fields, and the keyboard's "next" moving to
/// the following field by default. The label style lives here, so moving
/// all labels above their boxes later is one change.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.helper,
    this.required = false,
    this.enabled = true,
    this.autofocus = false,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.prefixIcon,
    this.suffix,
    this.suffixText,
    this.textDirection,
    this.showCounter = true,
    this.obscureText = false,
    this.autocorrect = true,
    this.textCapitalization = TextCapitalization.none,
    this.focusNode,
    this.autofillHints,
    this.textAlign,
  });

  /// Where the typed text sits; Latin text in an Arabic form can stay on
  /// the label's side with [TextAlign.right].
  final TextAlign? textAlign;

  /// Lets the phone's password manager fill the field (sign-in).
  final Iterable<String>? autofillHints;

  /// Empty for a search box that shows only its hint.
  final String label;
  final TextEditingController? controller;
  final String? hint;
  final String? helper;
  final bool required;
  final bool enabled;
  final bool autofocus;
  final int maxLines;
  final int? minLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final IconData? prefixIcon;
  final Widget? suffix;

  /// A unit after the value, such as %.
  final String? suffixText;

  /// Left-to-right for codes and numbers typed in Latin.
  final TextDirection? textDirection;

  /// Hides the «12/1000» counter under a field with [maxLength].
  final bool showCounter;

  /// Passwords: hidden text, no suggestions.
  final bool obscureText;

  /// Off for usernames and codes.
  final bool autocorrect;
  final TextCapitalization textCapitalization;
  final FocusNode? focusNode;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  TextEditingController? _own;
  TextEditingController get _controller =>
      widget.controller ?? (_own ??= TextEditingController());

  @override
  void initState() {
    super.initState();
    _hadText = _controller.text.isNotEmpty;
    _controller.addListener(_onText);
  }

  @override
  void didUpdateWidget(covariant AppTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? _own)?.removeListener(_onText);
      _controller.addListener(_onText);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onText);
    _own?.dispose();
    super.dispose();
  }

  bool _hadText = false;

  void _onText() {
    final has = _controller.text.isNotEmpty;
    if (has != _hadText && mounted) setState(() => _hadText = has);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final multiline = widget.maxLines > 1;
    final clearable =
        !multiline && widget.enabled && widget.suffix == null && _hadText;
    // Flutter refuses a "new line" key on anything but the multiline
    // keyboard, so a multi-line text field always gets that keyboard, and a
    // multi-line field with another keyboard (numbers) ends with "done".
    final asked = widget.keyboardType;
    final keyboard = multiline && (asked == null || asked == TextInputType.text)
        ? TextInputType.multiline
        : asked ?? TextInputType.text;
    final action =
        widget.textInputAction ??
        (keyboard == TextInputType.multiline
            ? TextInputAction.newline
            : multiline
            ? TextInputAction.done
            : TextInputAction.next);
    return TextFormField(
      controller: _controller,
      focusNode: widget.focusNode,
      enabled: widget.enabled,
      autofocus: widget.autofocus,
      maxLines: widget.maxLines,
      minLines: widget.minLines,
      maxLength: widget.maxLength,
      keyboardType: keyboard,
      textInputAction: action,
      inputFormatters: widget.inputFormatters,
      textDirection: widget.textDirection,
      textAlign: widget.textAlign ?? TextAlign.start,
      obscureText: widget.obscureText,
      autocorrect: widget.autocorrect && !widget.obscureText,
      enableSuggestions: !widget.obscureText,
      textCapitalization: widget.textCapitalization,
      autofillHints: widget.autofillHints,
      validator: widget.validator,
      onChanged: widget.onChanged,
      onFieldSubmitted: widget.onSubmitted,
      style: context.text.body,
      decoration: InputDecoration(
        labelText: widget.label.isEmpty
            ? null
            : widget.required
            ? '${widget.label} *'
            : widget.label,
        alignLabelWithHint: multiline,
        hintText: widget.hint,
        suffixText: widget.suffixText,
        counterText: widget.showCounter ? null : '',
        helperText: widget.helper,
        fillColor: widget.enabled ? null : tokens.sunken,
        constraints: multiline ? null : const BoxConstraints(minHeight: 48),
        prefixIcon: widget.prefixIcon == null
            ? null
            : Icon(widget.prefixIcon, size: 18, color: tokens.muted),
        suffixIcon: clearable
            ? IconButton(
                tooltip: 'مسح',
                onPressed: () {
                  _controller.clear();
                  widget.onChanged?.call('');
                },
                icon: Icon(LucideIcons.x, size: 16, color: tokens.muted),
              )
            : widget.suffix,
      ),
    );
  }
}
