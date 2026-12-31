import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/app_value.dart';
import '../../../core/format/exact_decimal.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_date_picker.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_document.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/app_toast.dart';
import '../data/extract_repository.dart';
import '../domain/extract_models.dart';
import 'extract_format.dart';
import 'extract_line_sheet.dart';

/// Creates an extract, or edits one: the header, then its lines one row each,
/// with the value at completion and the saving button fixed at the bottom.
class ExtractFormPage extends StatefulWidget {
  // Edits [extract] when given, and closes with true once saved.
  const ExtractFormPage({
    super.key,
    required this.repository,
    required this.options,
    required this.canSetClientRate,
    this.extract,
    this.contractorId = '',
    this.centerId = '',
  });

  final ExtractRepository repository;
  final ExtractOptions options;

  /// The reader's client-price permission; the company's two-prices switch is
  /// applied on top of it.
  final bool canSetClientRate;
  final ContractorExtract? extract;

  /// What the list was filtered to, chosen in advance on a new extract.
  final String contractorId, centerId;

  /// The day a new extract starts on; screen tests fix it so their pictures stay the same.
  @visibleForTesting
  static DateTime Function() today = DateTime.now;

  /// Creates the page's state.
  @override
  State<ExtractFormPage> createState() => _ExtractFormPageState();
}

class _ExtractFormPageState extends State<ExtractFormPage> {
  final _form = GlobalKey<FormState>();
  late final _note = TextEditingController(text: widget.extract?.note ?? '');
  late String _contractorId =
      widget.extract?.contractorId ?? widget.contractorId;
  late String _centerId = widget.extract?.centerId ?? widget.centerId;
  late String _date =
      widget.extract?.extractDate ??
      ExtractFormPage.today().toIso8601String().substring(0, 10);
  late final List<ExtractDraftLine> _lines = [
    for (final item in widget.extract?.items ?? const <ExtractItem>[])
      ExtractDraftLine.fromItem(item),
  ];
  bool _changed = false, _busy = false;

  bool get _editing => widget.extract != null;

  bool get _twoPrices =>
      widget.canSetClientRate && widget.options.operations.twoPricesEnabled;

  /// Releases the note.
  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  /// Applies one entry and remembers that the form is no longer as opened.
  void _change(VoidCallback entry) => setState(() {
    entry();
    _changed = true;
  });

  /// What the lines come to when every work line is complete, before saving;
  /// the server computes the saved figure.
  String get _valueAtCompletion => _lines
      .fold(ExactDecimal.zero, (total, line) => total + line.signedAmount)
      .toString();

  /// Opens a line's editor: a new line when [index] is null.
  Future<void> _openLine([int? index]) async {
    final edit = await showAppSheet<ExtractLineEdit>(
      context,
      tall: true,
      dismissible: false,
      builder: (_) => ExtractLineSheet(
        options: widget.options,
        canSetClientRate: _twoPrices,
        line: index == null ? null : _lines[index],
      ),
    );
    if (edit == null || !mounted) return;
    _change(() {
      final line = edit.line;
      if (index == null) {
        if (line != null) _lines.add(line);
      } else if (line == null) {
        _lines.removeAt(index);
      } else {
        _lines[index] = line;
      }
    });
  }

  /// Saves the whole extract; a refusal keeps the page with its entries.
  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_lines.isEmpty) {
      showAppToast(
        context,
        'أضف بندًا واحدًا على الأقل',
        tone: AppTone.warning,
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final items = [
        for (final line in _lines) line.toInput(withClientRate: _twoPrices),
      ];
      _editing
          ? await widget.repository.update(
              extract: widget.extract!,
              extractDate: _date,
              note: _note.text,
              items: items,
            )
          : await widget.repository.create(
              contractorId: _contractorId,
              centerId: _centerId,
              extractDate: _date,
              note: _note.text,
              items: items,
            );
      if (!mounted) return;
      showAppToast(
        context,
        _editing ? 'تم تعديل المستخلص' : 'تم حفظ المستخلص',
        tone: AppTone.success,
      );
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Lays out the header, the lines and the note over the fixed total.
  @override
  Widget build(BuildContext context) => AppUnsavedGuard(
    changed: _changed && !_busy,
    child: AppDetailScaffold(
      title: _editing ? 'تعديل المستخلص' : 'مستخلص جديد',
      subtitle: _editing
          ? '${widget.extract!.contractorName} · مستخلص ${widget.extract!.extractNo}'
          : null,
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'القيمة عند تمام الإنجاز',
                  style: context.text.label,
                ),
              ),
              Text(
                extractMoney(_valueAtCompletion),
                textDirection: TextDirection.ltr,
                style: context.text.number.copyWith(fontSize: 17),
              ),
            ],
          ),
          const SizedBox(height: 8),
          AppSheetActions(
            primaryLabel: _editing ? 'حفظ التعديلات' : 'حفظ المستخلص',
            busy: _busy,
            busyLabel: 'جارٍ الحفظ…',
            onPrimary: _save,
          ),
        ],
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            ..._header(),
            const SizedBox(height: 16),
            Text('البنود (${_lines.length})', style: context.text.section),
            const SizedBox(height: 8),
            if (_lines.isNotEmpty) ...[
              AppRecordList(
                children: [
                  for (final (index, line) in _lines.indexed)
                    _lineRow(index, line),
                ],
              ),
              const SizedBox(height: 10),
            ],
            AppAddButton(
              label: 'إضافة بند',
              onPressed: _busy ? null : _openLine,
              secondary: true,
            ),
            const SizedBox(height: 16),
            AppTextField(
              label: 'ملاحظات',
              hint: 'اختياري',
              controller: _note,
              enabled: !_busy,
              minLines: 2,
              maxLines: 4,
              onChanged: (_) => _change(() {}),
            ),
          ],
        ),
      ),
    ),
  );

  /// Who and where are fixed once the extract exists; the date is not.
  List<Widget> _header() => [
    AppSelect<String>(
      label: 'المقاول *',
      value: _contractorId.isEmpty ? null : _contractorId,
      options: [
        for (final contractor in widget.options.contractors)
          AppSelectOption(
            value: contractor.id,
            label: contractor.name,
            subtitle: contractor.code,
          ),
        // One stopped since still names the extract being edited.
        if (_editing &&
            !widget.options.contractors.any((c) => c.id == _contractorId))
          AppSelectOption(
            value: _contractorId,
            label: widget.extract!.contractorName,
          ),
      ],
      validator: (id) => id == null || id.isEmpty ? 'اختر المقاول' : null,
      enabled: !_editing && !_busy,
      onChanged: (id) => _change(() => _contractorId = id ?? ''),
    ),
    const SizedBox(height: 12),
    AppSelect<String>(
      label: 'مركز التكلفة *',
      value: _centerId.isEmpty ? null : _centerId,
      options: [
        for (final center in widget.options.centers)
          AppSelectOption(
            value: center.id,
            label: center.name,
            subtitle: center.code,
          ),
        if (_editing && !widget.options.centers.any((c) => c.id == _centerId))
          AppSelectOption(value: _centerId, label: widget.extract!.centerName),
      ],
      validator: (id) => id == null || id.isEmpty ? 'اختر مركز التكلفة' : null,
      enabled: !_editing && !_busy,
      onChanged: (id) => _change(() => _centerId = id ?? ''),
    ),
    const SizedBox(height: 12),
    AppDateField(
      label: 'التاريخ',
      required: true,
      value: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      enabled: !_busy,
      onChanged: (date) => _change(() => _date = date),
    ),
  ];

  /// One line; a tap opens its editor, which can also remove, cancel or
  /// restore it.
  Widget _lineRow(int index, ExtractDraftLine line) => InkWell(
    onTap: _busy ? null : () => _openLine(index),
    child: Row(
      children: [
        Expanded(
          child: AppRecordRow(
            title: line.description,
            figure: extractMoney(line.signedAmount.toString()),
            figureColor: line.deducts ? AppTokens.danger : null,
            detail:
                '${formatQuantity(line.quantity)} ${line.unitName} × ${formatUnitPrice(line.rate)}',
            caption: line.deducts ? line.lineTypeName : null,
            tag: line.cancelled
                ? const AppTag('ملغي', tone: AppTone.neutral)
                : null,
          ),
        ),
        Icon(LucideIcons.chevronLeft, size: 18, color: context.tokens.muted),
        const SizedBox(width: 10),
      ],
    ),
  );
}
