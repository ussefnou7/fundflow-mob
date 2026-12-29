import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/exact_decimal.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_document.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_toast.dart';
import '../data/extract_repository.dart';
import '../domain/extract_models.dart';
import 'extract_access.dart';
import 'extract_format.dart';
import 'extract_item_sheets.dart';

/// Records the completion reached on site, and the quantity when it differs,
/// line by line. Nothing is priced here; only the changed lines are sent.
class MeasurementEntryPage extends StatefulWidget {
  // Measures the lines of [extract] with nothing waiting on them.
  const MeasurementEntryPage({
    super.key,
    required this.repository,
    required this.extract,
  });

  final ExtractRepository repository;
  final ContractorExtract extract;

  /// Creates the page's state.
  @override
  State<MeasurementEntryPage> createState() => _MeasurementEntryPageState();
}

class _MeasurementEntryPageState extends State<MeasurementEntryPage> {
  static final _step = ExactDecimal.parse('5');
  static final _complete = ExactDecimal.parse('100');

  late final List<ExtractItem> _items = measurableItems(widget.extract);
  late final Map<String, TextEditingController> _percentages = {
    for (final item in _items)
      item.id: TextEditingController(text: extractPercent(item.percentage)),
  };
  late final Map<String, TextEditingController> _quantities = {
    for (final item in _items)
      item.id: TextEditingController(text: extractNumber(item.quantity)),
  };
  bool _busy = false;

  /// Releases every line's fields.
  @override
  void dispose() {
    for (final field in [..._percentages.values, ..._quantities.values]) {
      field.dispose();
    }
    super.dispose();
  }

  /// The lines whose completion or quantity differs from the approved figure.
  List<MeasurementLineInput> get _changedLines {
    final changed = <MeasurementLineInput>[];
    for (final item in _items) {
      final percentage = _changedFigure(
        _percentages[item.id]!.text,
        extractPercent(item.percentage),
      );
      final quantity = _changedFigure(
        _quantities[item.id]!.text,
        item.quantity,
      );
      if (percentage == null && quantity == null) continue;
      changed.add(
        MeasurementLineInput(
          itemId: item.id,
          percentage: percentage?.percent.toString(),
          quantity: quantity?.toString(),
        ),
      );
    }
    return changed;
  }

  // The entered figure when it is a number other than [approved], else null.
  static ExactDecimal? _changedFigure(String entered, String approved) {
    final figure = ExactDecimal.tryParse(entered);
    final current = ExactDecimal.tryParse(approved) ?? ExactDecimal.zero;
    return figure == null || figure.compareTo(current) == 0 ? null : figure;
  }

  /// A wrong figure shows its reason under its field and holds the sending
  /// instead of being dropped.
  bool get _valid => _items.every(
    (item) =>
        extractPercentageError(_percentages[item.id]!.text) == null &&
        extractQuantityError(_quantities[item.id]!.text) == null,
  );

  /// Moves one line by five points, stopping at 0 and 100.
  void _stepBy(ExtractItem item, ExactDecimal points) {
    final field = _percentages[item.id]!;
    final next =
        (ExactDecimal.tryParse(field.text) ?? ExactDecimal.zero) + points;
    final bounded = next.compareTo(ExactDecimal.zero) < 0
        ? ExactDecimal.zero
        : next.compareTo(_complete) > 0
        ? _complete
        : next;
    setState(() => field.text = extractNumber(bounded.toString()));
  }

  /// Puts one completion on every line.
  Future<void> _setAll() async {
    final percentage = await showAppSheet<String>(
      context,
      builder: (_) => const _SharedPercentageSheet(),
    );
    if (percentage == null || !mounted) return;
    setState(() {
      for (final field in _percentages.values) {
        field.text = percentage;
      }
    });
  }

  /// Sends the changed lines as one measurement, then closes the page.
  Future<void> _send() async {
    final lines = _changedLines;
    if (lines.isEmpty || !_valid) return;
    setState(() => _busy = true);
    try {
      await widget.repository.recordMeasurement(
        extractId: widget.extract.id,
        lines: lines,
      );
      if (!mounted) return;
      // The company's setting decides it, at once or through its chain.
      showAppToast(context, 'تم إرسال الحصر', tone: AppTone.success);
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Lists the lines over the fixed sending button, which counts them.
  @override
  Widget build(BuildContext context) {
    final changed = _changedLines;
    final waiting = widget.extract.items
        .where((item) => item.pendingMeasurementId != null)
        .length;
    // A figure that is not a number is an entry too, though it cannot be sent.
    final entered = changed.isNotEmpty || !_valid;
    return AppUnsavedGuard(
      changed: entered && !_busy,
      child: AppDetailScaffold(
        title: 'تسجيل الحصر',
        subtitle:
            '${widget.extract.contractorName} · مستخلص ${widget.extract.extractNo}',
        footer: AppSheetActions(
          primaryLabel: changed.isEmpty
              ? 'إرسال الحصر'
              : 'إرسال الحصر (${extractLineCount(changed.length)})',
          busy: _busy,
          busyLabel: 'جارٍ الإرسال…',
          onPrimary: changed.isEmpty || !_valid ? null : _send,
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Text(
              'أدخل نسبة الإنجاز التراكمية لكل بند، وصحّح الكمية إن اختلفت.',
              style: context.text.caption,
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'بنود الأعمال (${_items.length})',
                    style: context.text.section,
                  ),
                ),
                if (_items.length > 1)
                  TextButton(
                    onPressed: _busy ? null : _setAll,
                    child: const Text('نسبة واحدة للكل'),
                  ),
              ],
            ),
            // Each line shows a wrong figure's reason at once, also when the
            // shared percentage filled it.
            AppRecordList(children: [for (final item in _items) _line(item)]),
            if (waiting > 0) ...[
              const SizedBox(height: 12),
              AppNotice(
                message:
                    'لا يظهر هنا ما عليه حصر بانتظار الاعتماد: ${extractLineCount(waiting)}.',
                tone: AppTone.neutral,
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// One line: its name and approved completion, then the quantity and the
  /// completion to send, each under its own caption.
  Widget _line(ExtractItem item) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                item.description,
                style: context.text.body.copyWith(
                  height: 1.4,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 10),
            _approvedTag(item.percentage),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _figure(
                caption: 'الكمية',
                error: extractQuantityError(_quantities[item.id]!.text),
                box: _numberInput(
                  key: ValueKey('measure-quantity-${item.id}'),
                  controller: _quantities[item.id]!,
                  semanticsLabel: 'الكمية (${item.unitName})',
                  unit: item.unitName,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _figure(
                caption: 'نسبة الإنجاز',
                error: extractPercentageError(_percentages[item.id]!.text),
                box: Row(
                  children: [
                    _stepButton(
                      icon: LucideIcons.plus,
                      tooltip: 'زيادة النسبة',
                      onPressed: () => _stepBy(item, _step),
                    ),
                    Expanded(
                      child: _numberInput(
                        key: ValueKey('measure-percentage-${item.id}'),
                        controller: _percentages[item.id]!,
                        semanticsLabel: 'النسبة %',
                        unit: '%',
                      ),
                    ),
                    _stepButton(
                      icon: LucideIcons.minus,
                      tooltip: 'إنقاص النسبة',
                      onPressed: () => _stepBy(item, -_step),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  // The completion already approved on the line, as a quiet tag.
  Widget _approvedTag(String? percentage) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: context.tokens.canvas,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      border: Border.all(color: context.tokens.line),
    ),
    child: Text(
      'المعتمد ${extractPercentText(percentage)}',
      style: context.text.caption.copyWith(fontSize: 12),
    ),
  );

  // A caption above one bordered box, and the figure's error under it; the
  // border turns red while the figure is wrong.
  Widget _figure({
    required String caption,
    required String? error,
    required Widget box,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(caption, style: context.text.caption),
      const SizedBox(height: 6),
      Container(
        height: 48,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: _busy ? AppTokens.lockedField : Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: error == null ? context.tokens.line : AppTokens.danger,
          ),
        ),
        child: box,
      ),
      if (error != null) ...[
        const SizedBox(height: 4),
        Text(
          error,
          style: context.text.caption.copyWith(color: AppTokens.danger),
        ),
      ],
    ],
  );

  // A borderless centred figure with its unit beside it; the surrounding box
  // draws the frame.
  Widget _numberInput({
    required Key key,
    required TextEditingController controller,
    required String semanticsLabel,
    required String unit,
  }) => Semantics(
    label: semanticsLabel,
    child: TextField(
      key: key,
      controller: controller,
      enabled: !_busy,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [extractDecimalFormatter],
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      style: context.text.number.copyWith(fontSize: 16),
      decoration: InputDecoration(
        isDense: true,
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 13),
        suffixText: unit,
        suffixStyle: context.text.caption,
      ),
      onChanged: (_) => setState(() {}),
    ),
  );

  // A step inside the completion box, separated from the figure by a rule.
  Widget _stepButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) => SizedBox(
    width: 40,
    height: 48,
    child: IconButton(
      tooltip: tooltip,
      onPressed: _busy ? null : onPressed,
      style: IconButton.styleFrom(
        padding: EdgeInsets.zero,
        backgroundColor: context.tokens.canvas,
        shape: const RoundedRectangleBorder(),
      ),
      icon: Icon(icon, size: 18, color: context.tokens.brand),
    ),
  );
}

/// Asks for the one completion to put on every line.
class _SharedPercentageSheet extends StatefulWidget {
  // Closes with the entered percentage.
  const _SharedPercentageSheet();

  /// Creates the sheet's state.
  @override
  State<_SharedPercentageSheet> createState() => _SharedPercentageSheetState();
}

class _SharedPercentageSheetState extends State<_SharedPercentageSheet> {
  final _form = GlobalKey<FormState>();
  final _percentage = TextEditingController();

  /// Releases the field.
  @override
  void dispose() {
    _percentage.dispose();
    super.dispose();
  }

  /// Accepts only a percentage every line can take.
  void _apply() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, extractNumber(_percentage.text));
  }

  /// One field and its button.
  @override
  Widget build(BuildContext context) => AppSheetScaffold(
    title: 'نسبة واحدة للكل',
    subtitle: 'تُكتب على كل البنود، ويمكنك تعديل أي بند بعدها',
    footer: AppSheetActions(
      primaryLabel: 'تطبيق النسبة',
      onPrimary: _apply,
      secondaryLabel: 'إلغاء',
      onSecondary: () => Navigator.pop(context),
    ),
    child: Form(
      key: _form,
      child: ExtractNumberField(
        label: 'نسبة الإنجاز %',
        controller: _percentage,
        validator: extractPercentageError,
      ),
    ),
  );
}
