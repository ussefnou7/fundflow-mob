import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:printing/printing.dart';

import '../../../core/widgets/app_sheet.dart';
import '../../../core/theme/app_theme.dart';
import '../data/crm_repository.dart';
import '../domain/crm_models.dart';
import 'inspection_report.dart';

class InspectionReportSheet extends StatefulWidget {
  const InspectionReportSheet({
    super.key,
    required this.repository,
    required this.item,
  });

  final CrmRepository repository;
  final CrmInspection item;

  @override
  State<InspectionReportSheet> createState() => _InspectionReportSheetState();
}

class _InspectionReportSheetState extends State<InspectionReportSheet> {
  Uint8List? _logo;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadLogo();
  }

  Future<void> _loadLogo() async {
    try {
      final logo = await widget.repository.inspectionReportLogo();
      if (mounted) setState(() => _logo = logo);
    } catch (_) {
      // A workspace can have no configured logo.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Uses the active palette for both printing and saving the inspection.
  Future<void> _output({required bool print}) async {
    if (_busy || _loading) return;
    final palette = context.tokens;
    final box = context.findRenderObject() as RenderBox?;
    final bounds = box == null || !box.hasSize
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    setState(() {
      _busy = true;
      _error = null;
    });
    final item = widget.item;
    final name = item.lead.name.replaceAll(RegExp(r'[<>:"/\\|?*]'), '-');
    try {
      if (print) {
        await Printing.layoutPdf(
          name: 'معاينة - $name',
          onLayout: (format) => inspectionReportPdf(
            item,
            logo: _logo,
            palette: palette,
            format: format,
          ),
        );
      } else {
        final pdf = await inspectionReportPdf(
          item,
          logo: _logo,
          palette: palette,
        );
        if (mounted) {
          await Printing.sharePdf(
            bytes: pdf,
            filename: 'معاينة - $name.pdf',
            bounds: bounds,
          );
        }
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = print ? 'تعذرت طباعة المعاينة.' : 'تعذر حفظ ملف PDF.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final logo = _logo;
    return AppSheetScaffold(
      title: 'طباعة المعاينة',
      subtitle: widget.item.lead.name,
      closeEnabled: !_busy,
      footer: AppSheetActions(
        primaryLabel: 'طباعة',
        primaryIcon: LucideIcons.printer,
        onPrimary: _loading ? null : () => _output(print: true),
        secondaryLabel: 'حفظ PDF',
        onSecondary: _loading ? null : () => _output(print: false),
        busy: _busy,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ReportPaper(item: widget.item, logo: logo),
          if (_error != null)
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
      ),
    );
  }
}

/// The same paper the PDF prints, shown before printing (as on the web).
class _ReportPaper extends StatelessWidget {
  const _ReportPaper({required this.item, required this.logo});
  final CrmInspection item;
  final Uint8List? logo;

  /// Previews the report in the workspace palette used for its PDF.
  @override
  Widget build(BuildContext context) {
    final palette = context.tokens;
    // Uses the report heading color to distinguish sections from field values.
    Widget heading(String value) => Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 3),
      child: Text(
        value,
        style: TextStyle(
          color: palette.brandStrong,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    // Keeps form labels readable on their tinted paper cells.
    Widget cell(String value, {bool label = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Text(
        value,
        style: TextStyle(
          color: label ? palette.brandStrong : Colors.black,
          fontSize: 13,
          fontWeight: label ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: palette.line),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: palette.brand, width: 2),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (logo case final logo?)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Image.memory(
                      logo,
                      width: 120,
                      height: 56,
                      fit: BoxFit.contain,
                    ),
                  ),
                Text(
                  'نموذج المعاينة',
                  style: TextStyle(
                    color: palette.brandStrong,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          for (final section in inspectionReportSections(item)) ...[
            heading(section.title),
            Table(
              border: TableBorder.all(color: palette.line),
              columnWidths: const {
                0: FlexColumnWidth(31),
                1: FlexColumnWidth(69),
              },
              children: [
                for (final (label, value) in section.rows)
                  TableRow(
                    children: [
                      ColoredBox(
                        color: palette.wash,
                        child: cell(label, label: true),
                      ),
                      cell(value == null || value.trim().isEmpty ? '—' : value),
                    ],
                  ),
              ],
            ),
          ],
          heading('ملاحظات'),
          Container(
            height: 150,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(border: Border.all(color: palette.line)),
            child: Column(
              children: [
                for (var i = 0; i < 6; i++)
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Divider(height: 1, color: palette.line),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
