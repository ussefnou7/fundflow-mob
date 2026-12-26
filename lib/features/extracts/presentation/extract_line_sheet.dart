import 'package:flutter/material.dart';

import '../../../core/format/exact_decimal.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_text_field.dart';
import '../domain/extract_models.dart';
import 'extract_format.dart';
import 'extract_item_sheets.dart';

/// How a line's editor closed: with the line to keep, or null to remove it.
typedef ExtractLineEdit = ({ExtractDraftLine? line});

/// One line of the extract form before it is saved.
class ExtractDraftLine {
  // Figures are plain decimal text, as the server reads them.
  const ExtractDraftLine({
    required this.lineTypeId,
    required this.lineTypeName,
    required this.behaviour,
    required this.description,
    required this.unitId,
    required this.unitName,
    required this.quantity,
    required this.rate,
    this.clientRate = '',
    this.percentage,
  });

  // Reopens a saved line with its completion, which editing keeps.
  factory ExtractDraftLine.fromItem(ExtractItem item) => ExtractDraftLine(
    lineTypeId: item.lineTypeId,
    lineTypeName: item.lineTypeName,
    behaviour: item.behaviour,
    description: item.description,
    unitId: item.unitId,
    unitName: item.unitName,
    quantity: item.quantity,
    rate: item.rate ?? '0',
    clientRate: item.clientRate ?? '',
    percentage: item.percentage,
  );

  final String lineTypeId, lineTypeName, behaviour;
  final String description, unitId, unitName, quantity, rate;

  /// Empty when the client pays the contractor's price.
  final String clientRate;

  /// The completion already approved on a saved line; null on a new one.
  final String? percentage;

  bool get deducts => extractLineDeducts(behaviour);

  /// Quantity × price, negative on a deduction.
  ExactDecimal get signedAmount {
    final amount =
        (ExactDecimal.tryParse(quantity) ?? ExactDecimal.zero) *
        (ExactDecimal.tryParse(rate) ?? ExactDecimal.zero);
    return deducts ? -amount : amount;
  }

  /// The line as it is sent; the client price only from whoever may set it.
  ExtractLineInput toInput({required bool withClientRate}) => ExtractLineInput(
    lineTypeId: lineTypeId,
    description: description,
    unitId: unitId,
    quantity: quantity,
    rate: rate,
    percentage: percentage,
    clientRate: withClientRate && clientRate.isNotEmpty ? clientRate : null,
  );
}

/// Edits one line of the form on its own, so the form stays a short list.
class ExtractLineSheet extends StatefulWidget {
  // A null [line] adds a new one.
  const ExtractLineSheet({
    super.key,
    required this.options,
    required this.canSetClientRate,
    this.line,
  });

  final ExtractOptions options;
  final bool canSetClientRate;
  final ExtractDraftLine? line;

  /// Creates the form's state.
  @override
  State<ExtractLineSheet> createState() => _ExtractLineSheetState();
}

class _ExtractLineSheetState extends State<ExtractLineSheet> {
  final _form = GlobalKey<FormState>();
  late final _description = TextEditingController(
    text: widget.line?.description ?? '',
  );
  late final _quantity = TextEditingController(
    text: widget.line == null ? '' : extractNumber(widget.line!.quantity),
  );
  late final _rate = TextEditingController(
    text: widget.line == null ? '' : extractNumber(widget.line!.rate),
  );
  late final _clientRate = TextEditingController(
    text: widget.line?.clientRate.isNotEmpty == true
        ? extractNumber(widget.line!.clientRate)
        : '',
  );
  late String _lineTypeId = widget.line?.lineTypeId ?? _defaultLineTypeId;
  late String _unitId = widget.line?.unitId ?? '';

  /// Releases the fields.
  @override
  void dispose() {
    _description.dispose();
    _quantity.dispose();
    _rate.dispose();
    _clientRate.dispose();
    super.dispose();
  }

  /// The company's seeded «أعمال», or its first work type.
  String get _defaultLineTypeId {
    final types = widget.options.lineTypes;
    final work =
        types.where((type) => type.systemKey == 'WORK').firstOrNull ??
        types.where((type) => type.behaviour == 'WORK').firstOrNull;
    return work?.id ?? '';
  }

  /// The picked type; null when the saved line's type was stopped since.
  ExtractLineType? get _lineType => widget.options.lineTypes
      .where((type) => type.id == _lineTypeId)
      .firstOrNull;

  /// Whether this line reaches the client, so it can have a price there.
  bool get _hasClientRate =>
      widget.canSetClientRate && _lineType?.billsClient != false;

  /// The unit's name for the form's row; a stopped unit keeps its saved name.
  String get _unitName =>
      widget.options.units
          .where((unit) => unit.id == _unitId)
          .firstOrNull
          ?.name ??
      widget.line?.unitName ??
      '';

  /// Hands the line back, keeping the completion it already had.
  void _keep() {
    if (!_form.currentState!.validate()) return;
    final saved = widget.line;
    Navigator.pop<ExtractLineEdit>(context, (
      line: ExtractDraftLine(
        lineTypeId: _lineTypeId,
        lineTypeName: _lineType?.name ?? saved?.lineTypeName ?? '',
        behaviour: _lineType?.behaviour ?? saved?.behaviour ?? 'WORK',
        description: _description.text.trim(),
        unitId: _unitId,
        unitName: _unitName,
        quantity: ExactDecimal.parse(_quantity.text).toString(),
        rate: ExactDecimal.parse(_rate.text).toString(),
        clientRate: _hasClientRate ? _clientRate.text.trim() : '',
        percentage: saved?.percentage,
      ),
    ));
  }

  /// Lays the line out from what it is to what it costs.
  @override
  Widget build(BuildContext context) => AppSheetScaffold(
    title: widget.line == null ? 'إضافة بند' : 'تعديل البند',
    footer: AppSheetActions(
      primaryLabel: widget.line == null ? 'إضافة البند' : 'حفظ البند',
      onPrimary: _keep,
      secondaryLabel: widget.line == null ? 'إلغاء' : 'حذف البند',
      secondaryDestructive: widget.line != null,
      onSecondary: () => widget.line == null
          ? Navigator.pop(context)
          : Navigator.pop<ExtractLineEdit>(context, (line: null)),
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
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _lineTypeField()),
              const SizedBox(width: 10),
              Expanded(child: _unitField()),
            ],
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
                  label: _hasClientRate ? 'سعر المقاول' : 'سعر الوحدة',
                  controller: _rate,
                  validator: extractNonNegative,
                ),
              ),
            ],
          ),
          if (_hasClientRate) ...[
            const SizedBox(height: 12),
            ExtractNumberField(
              label: 'سعر العميل',
              required: false,
              hint: 'اختياري، مماثل لسعر المقاول',
              controller: _clientRate,
              validator: (value) => value == null || value.trim().isEmpty
                  ? null
                  : extractNonNegative(value),
            ),
          ],
        ],
      ),
    ),
  );

  /// The company's active types; the settlement is left out, it has its own
  /// action, and a type stopped since still names a saved line.
  Widget _lineTypeField() => AppSelect<String>(
    label: 'النوع *',
    searchable: false,
    value: _lineTypeId.isEmpty ? null : _lineTypeId,
    options: [
      for (final type in widget.options.lineTypes)
        if (type.behaviour != 'SETTLEMENT')
          AppSelectOption(value: type.id, label: type.name),
      if (widget.line != null &&
          !widget.options.lineTypes.any(
            (type) =>
                type.id == widget.line!.lineTypeId &&
                type.behaviour != 'SETTLEMENT',
          ))
        AppSelectOption(
          value: widget.line!.lineTypeId,
          label: widget.line!.lineTypeName,
        ),
    ],
    validator: (id) => id == null || id.isEmpty ? 'اختر النوع' : null,
    onChanged: (id) => setState(() => _lineTypeId = id ?? _lineTypeId),
  );

  /// The company's active units, with a stopped one kept on a saved line.
  Widget _unitField() => AppSelect<String>(
    label: 'الوحدة *',
    value: _unitId.isEmpty ? null : _unitId,
    options: [
      for (final unit in widget.options.units)
        AppSelectOption(value: unit.id, label: unit.name, subtitle: unit.code),
      if (widget.line != null &&
          !widget.options.units.any((unit) => unit.id == widget.line!.unitId))
        AppSelectOption(
          value: widget.line!.unitId,
          label: widget.line!.unitName,
        ),
    ],
    validator: (id) => id == null || id.isEmpty ? 'اختر الوحدة' : null,
    onChanged: (id) => setState(() => _unitId = id ?? ''),
  );
}
