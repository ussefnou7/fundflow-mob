import 'package:flutter/material.dart';

import '../../../core/widgets/app_date_picker.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_text_field.dart';
import '../domain/plan_models.dart';

enum PlanFieldType { text, duration, date, select }

class PlanField {
  const PlanField(
    this.key,
    this.label, {
    this.type = PlanFieldType.text,
    this.initial,
    this.required = false,
    this.maxLength = 200,
    this.options = const [],
  });

  final String key, label;
  final PlanFieldType type;
  final Object? initial;
  final bool required;
  final int maxLength;
  final List<PlanOption> options;
}

List<PlanField> planDates(
  String? start,
  String? end, {
  required bool required,
}) => [
  PlanField(
    'startDate',
    'من',
    initial: start,
    type: PlanFieldType.date,
    required: required,
  ),
  PlanField(
    'endDate',
    'إلى',
    initial: end,
    type: PlanFieldType.date,
    required: required,
  ),
];

/// "2026-01-05" → "5/1/2026": day/month/year without leading zeros.
String displayPlanDate(String value) {
  final parts = value.split('-');
  if (parts.length != 3) return value;
  return parts.reversed
      .map((part) => int.tryParse(part)?.toString() ?? part)
      .join('/');
}

Future<bool> showPlanForm(
  BuildContext context, {
  required String title,
  required List<PlanField> fields,
  required Future<void> Function(PlanJson) save,
  String submitLabel = 'حفظ',
}) async =>
    await showAppSheet<bool>(
      context,
      dismissible: false,
      builder: (_) => _PlanForm(
        title: title,
        fields: fields,
        save: save,
        submitLabel: submitLabel,
      ),
    ) ??
    false;

class _PlanForm extends StatefulWidget {
  const _PlanForm({
    required this.title,
    required this.fields,
    required this.save,
    required this.submitLabel,
  });

  final String title, submitLabel;
  final List<PlanField> fields;
  final Future<void> Function(PlanJson) save;

  @override
  State<_PlanForm> createState() => _PlanFormState();
}

class _PlanFormState extends State<_PlanForm> {
  final _form = GlobalKey<FormState>();
  late final PlanJson _values = {
    for (final field in widget.fields) field.key: field.initial,
  };
  final _controllers = <String, TextEditingController>{};
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _validate(PlanField field, Object? value) {
    if (field.required && (value == null || value.toString().trim().isEmpty)) {
      return 'الحقل مطلوب';
    }
    if (field.type == PlanFieldType.duration) {
      final days = _duration(value);
      if (days == null || days < 1 || days > 2147483647) {
        return 'أدخل عدد أيام صحيحًا أكبر من صفر';
      }
    }
    return null;
  }

  int? _duration(Object? value) {
    final text = value?.toString().trim() ?? '';
    final normalized = String.fromCharCodes(
      text.runes.map((code) {
        if (code >= 0x660 && code <= 0x669) return code - 0x660 + 48;
        if (code >= 0x6f0 && code <= 0x6f9) return code - 0x6f0 + 48;
        return code;
      }),
    );
    return int.tryParse(normalized, radix: 10);
  }

  Future<void> _submit() async {
    if (_saving || !_form.currentState!.validate()) return;
    final start = _values['startDate'] as String?;
    final end = _values['endDate'] as String?;
    if (start != null && end != null && start.compareTo(end) > 0) {
      setState(
        () => _error = 'تاريخ البداية يجب أن يسبق تاريخ النهاية أو يساويه',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final body = PlanJson.of(_values);
    if (body.containsKey('durationDays')) {
      body['durationDays'] = _duration(body['durationDays']);
    }
    try {
      await widget.save(body);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AppSheetScaffold(
      title: widget.title,
      closeEnabled: !_saving,
      footer: AppSheetActions(
        primaryLabel: widget.submitLabel,
        busy: _saving,
        onPrimary: _submit,
      ),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ...[
              AppErrorPanel(error: _error),
              const SizedBox(height: 12),
            ],
            for (final field in widget.fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _buildField(field),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _buildField(PlanField field) {
    final label = field.required ? field.label : '${field.label} (اختياري)';
    final value = _values[field.key];
    switch (field.type) {
      case PlanFieldType.date:
        return FormField<String>(
          initialValue: value as String?,
          validator: (value) => _validate(field, value),
          builder: (state) => AppDateField(
            label: field.label,
            required: field.required,
            value: state.value ?? '',
            enabled: !_saving,
            errorText: state.errorText,
            firstDate: DateTime(2000),
            lastDate: DateTime(2100, 12, 31),
            onClear: field.required
                ? null
                : () {
                    _values[field.key] = null;
                    state.didChange(null);
                  },
            onChanged: (date) {
              _values[field.key] = date;
              state.didChange(date);
            },
          ),
        );
      case PlanFieldType.select:
        final current = value as String?;
        return AppSelect<String>(
          label: field.required ? '${field.label} *' : label,
          value: current ?? (field.required ? null : ''),
          enabled: !_saving,
          options: [
            if (!field.required)
              const AppSelectOption(value: '', label: 'بدون اختيار'),
            if (current != null &&
                current.isNotEmpty &&
                !field.options.any((option) => option.id == current))
              AppSelectOption(value: current, label: 'الإسناد الحالي'),
            for (final option in field.options)
              AppSelectOption(
                value: option.id,
                label: option.name,
                subtitle: option.code,
              ),
          ],
          validator: (value) => _validate(field, value == '' ? null : value),
          onChanged: (value) => setState(
            () => _values[field.key] = value == null || value.isEmpty
                ? null
                : value,
          ),
        );
      case PlanFieldType.text:
      case PlanFieldType.duration:
        final duration = field.type == PlanFieldType.duration;
        return AppTextField(
          label: field.label,
          required: field.required,
          controller: _controllers.putIfAbsent(
            field.key,
            () => TextEditingController(text: value?.toString() ?? ''),
          ),
          enabled: !_saving,
          keyboardType: duration ? TextInputType.number : TextInputType.text,
          suffixText: duration ? 'يوم' : null,
          maxLength: duration ? 10 : field.maxLength,
          maxLines: field.maxLength > 200 ? 3 : 1,
          onChanged: (value) =>
              _values[field.key] = value.trim().isEmpty ? null : value.trim(),
          validator: (value) => _validate(field, value),
        );
    }
  }
}
