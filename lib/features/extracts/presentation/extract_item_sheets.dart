import 'package:flutter/material.dart';

import '../../../core/format/app_value.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../settings/domain/settings_models.dart';
import '../domain/extract_models.dart';
import 'extract_format.dart';

/// The approver's answer on an added item; a rejection carries no prices.
typedef AddedItemDecision = ({bool approved, String? rate, String? clientRate});

/// Proposes one more line on an approved extract, with its price; it waits
/// for review whoever adds it.
class AddExtractItemSheet extends StatefulWidget {
  // [units] are the company's active units.
  const AddExtractItemSheet({super.key, required this.units});

  final List<ReferenceRecord> units;

  /// Creates the form's state.
  @override
  State<AddExtractItemSheet> createState() => _AddExtractItemSheetState();
}

class _AddExtractItemSheetState extends State<AddExtractItemSheet> {
  final _form = GlobalKey<FormState>();
  final _description = TextEditingController();
  final _quantity = TextEditingController();
  final _rate = TextEditingController();
  String _unitId = '';

  /// Releases the fields.
  @override
  void dispose() {
    _description.dispose();
    _quantity.dispose();
    _rate.dispose();
    super.dispose();
  }

  /// Hands the line back to the page, which sends it.
  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      AddedExtractItemInput(
        description: _description.text,
        unitId: _unitId,
        quantity: _quantity.text,
        rate: _rate.text,
      ),
    );
  }

  /// Quantity and price sit side by side under what the line is.
  @override
  Widget build(BuildContext context) => AppSheetScaffold(
    title: 'إضافة بند',
    subtitle: 'سيبقى البند بانتظار اعتماد المدير',
    footer: AppSheetActions(
      primaryLabel: 'إرسال للاعتماد',
      onPrimary: _submit,
      secondaryLabel: 'إلغاء',
      onSecondary: () => Navigator.pop(context),
    ),
    child: Form(
      key: _form,
      child: Column(
        children: [
          AppTextField(
            label: 'بيان الأعمال',
            required: true,
            controller: _description,
            validator: extractRequired,
          ),
          const SizedBox(height: 12),
          AppSelect<String>(
            label: 'وحدة القياس *',
            value: _unitId.isEmpty ? null : _unitId,
            options: [
              for (final unit in widget.units)
                AppSelectOption(
                  value: unit.id,
                  label: unit.name,
                  subtitle: unit.code,
                ),
            ],
            validator: (unitId) =>
                unitId == null || unitId.isEmpty ? 'اختر وحدة القياس' : null,
            onChanged: (unitId) => setState(() => _unitId = unitId ?? ''),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ExtractNumberField(
                  label: 'الكمية',
                  controller: _quantity,
                  validator: extractPositive,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ExtractNumberField(
                  label: 'سعر الوحدة',
                  controller: _rate,
                  validator: extractNonNegative,
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Decides one added item, correcting its price before approving it.
class ReviewExtractItemSheet extends StatefulWidget {
  // [canSetClientRate] follows the client-price permission and the company's
  // two-prices switch.
  const ReviewExtractItemSheet({
    super.key,
    required this.item,
    required this.canSetClientRate,
  });

  final ExtractItem item;
  final bool canSetClientRate;

  /// Creates the form's state.
  @override
  State<ReviewExtractItemSheet> createState() => _ReviewExtractItemSheetState();
}

class _ReviewExtractItemSheetState extends State<ReviewExtractItemSheet> {
  final _form = GlobalKey<FormState>();
  late final _rate = TextEditingController(text: widget.item.rate ?? '');
  final _clientRate = TextEditingController();

  /// Releases the fields.
  @override
  void dispose() {
    _rate.dispose();
    _clientRate.dispose();
    super.dispose();
  }

  /// Approves with the prices as they stand in the form.
  void _approve() {
    if (!_form.currentState!.validate()) return;
    final clientRate = _clientRate.text.trim();
    Navigator.pop<AddedItemDecision>(context, (
      approved: true,
      rate: _rate.text,
      clientRate: widget.canSetClientRate && clientRate.isNotEmpty
          ? clientRate
          : null,
    ));
  }

  /// Hands back the rejection; the page confirms it, since it removes the line.
  void _reject() => Navigator.pop<AddedItemDecision>(context, (
    approved: false,
    rate: null,
    clientRate: null,
  ));

  /// Shows the quantity asked for above the prices to decide.
  @override
  Widget build(BuildContext context) => AppSheetScaffold(
    title: 'مراجعة البند المضاف',
    subtitle:
        '${widget.item.description} · ${formatQuantity(widget.item.quantity)} ${widget.item.unitName}',
    footer: AppSheetActions(
      primaryLabel: 'اعتماد البند',
      onPrimary: _approve,
      secondaryLabel: 'رفض',
      secondaryDestructive: true,
      onSecondary: _reject,
    ),
    child: Form(
      key: _form,
      child: Column(
        children: [
          ExtractNumberField(
            label: 'سعر المقاول',
            controller: _rate,
            validator: extractNonNegative,
          ),
          if (widget.canSetClientRate) ...[
            const SizedBox(height: 12),
            ExtractNumberField(
              label: 'سعر العميل',
              required: false,
              hint: widget.item.rate ?? 'مماثل لسعر المقاول',
              controller: _clientRate,
              validator: _optionalPrice,
            ),
          ],
        ],
      ),
    ),
  );
}

// An empty client price means the same price as the contractor's.
String? _optionalPrice(String? value) =>
    value == null || value.trim().isEmpty ? null : extractNonNegative(value);

/// A quantity or price box that accepts Arabic and Latin digits.
class ExtractNumberField extends StatelessWidget {
  // Required unless [required] says otherwise.
  const ExtractNumberField({
    super.key,
    required this.label,
    required this.controller,
    required this.validator,
    this.required = true,
    this.hint,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final FormFieldValidator<String> validator;
  final bool required;
  final String? hint;
  final ValueChanged<String>? onChanged;

  /// Opens the decimal keyboard.
  @override
  Widget build(BuildContext context) => AppTextField(
    label: label,
    required: required,
    hint: hint,
    controller: controller,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [extractDecimalFormatter],
    validator: validator,
    onChanged: onChanged,
  );
}
