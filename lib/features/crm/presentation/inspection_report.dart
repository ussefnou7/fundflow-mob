import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/time/server_clock.dart';
import '../../../core/theme/app_theme.dart';
import '../domain/crm_models.dart';
import '../../../core/format/app_time.dart';

String inspectionAppointment(String value) {
  final date = serverWallTime(value);
  if (date == null) return '—';
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(date.day)}/${two(date.month)}/${date.year} · ${appTime(date)}';
}

/// The printed inspection form, the same paper the web prints
/// (InspectionReportDialog): client, inspection, then a blank notes box.
typedef InspectionReportSection = ({
  String title,
  List<(String, String?)> rows,
});

List<InspectionReportSection> inspectionReportSections(CrmInspection item) => [
  (
    title: 'بيانات العميل',
    rows: [
      ('اسم العميل', item.lead.name),
      ('رقم الهاتف', item.lead.mobile),
      ('رقم إضافي', item.lead.altMobile),
      ('عنوان العميل', item.lead.address),
    ],
  ),
  (
    title: 'بيانات المعاينة',
    rows: [
      ('الموعد', inspectionAppointment(item.scheduledAt)),
      ('النوع', item.inspectionType?.name),
      ('الحالة', crmInspectionStatusLabels[item.status] ?? item.status),
      ('المهندسون', item.engineerNames),
      ('العنوان', item.address),
      ('المساحة', item.area == null ? null : '${item.area} م²'),
      (
        'الوقت المتوقع',
        item.expectedHours == null ? null : '${item.expectedHours} ساعة',
      ),
    ],
  ),
];

/// Exports the inspection using the same workspace colors as its preview.
Future<Uint8List> inspectionReportPdf(
  CrmInspection item, {
  Uint8List? logo,
  required AppTokens palette,
  PdfPageFormat format = PdfPageFormat.a4,
}) async {
  final font = pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo.ttf'));
  final document = pw.Document(title: 'معاينة - ${item.lead.name}');
  final ink = PdfColor.fromInt(palette.brandStrong.toARGB32());
  final brand = PdfColor.fromInt(palette.brand.toARGB32());
  final line = PdfColor.fromInt(palette.line.toARGB32());
  final tint = PdfColor.fromInt(palette.wash.toARGB32());

  // Styles the shared report text for its role on the page.
  pw.Widget text(String value, {double size = 10, PdfColor? color}) => pw.Text(
    value,
    style: pw.TextStyle(fontSize: size, color: color ?? PdfColors.black),
  );

  // Separates each report section with room for its heading.
  pw.Widget heading(String value) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 8, bottom: 3),
    child: text(value, size: 12, color: ink),
  );

  // Shades the label cells so they are distinct from the report values.
  pw.Widget cell(String value, {bool label = false}) => pw.Container(
    color: label ? tint : null,
    padding: const pw.EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    child: text(value, color: label ? ink : null),
  );

  // Renders inspection rows with the workspace border and label colors.
  pw.Widget table(List<(String, String?)> rows) => pw.Table(
    border: pw.TableBorder.all(color: line, width: .75),
    columnWidths: const {0: pw.FlexColumnWidth(31), 1: pw.FlexColumnWidth(69)},
    children: [
      for (final (label, value) in rows)
        pw.TableRow(
          children: [
            cell(label, label: true),
            cell(value == null || value.trim().isEmpty ? '—' : value),
          ],
        ),
    ],
  );

  document.addPage(
    pw.MultiPage(
      pageFormat: format,
      margin: const pw.EdgeInsets.all(34),
      theme: pw.ThemeData.withFont(base: font),
      textDirection: pw.TextDirection.rtl,
      build: (_) => [
        pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 7),
          margin: const pw.EdgeInsets.only(bottom: 4),
          decoration: pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: brand, width: 1.5)),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              if (logo != null)
                pw.Align(
                  alignment: pw.Alignment.centerLeft,
                  child: pw.Image(
                    pw.MemoryImage(logo),
                    width: 105,
                    height: 48,
                    fit: pw.BoxFit.contain,
                    alignment: pw.Alignment.centerLeft,
                  ),
                ),
              if (logo != null) pw.SizedBox(height: 4),
              text('نموذج المعاينة', size: 14, color: ink),
            ],
          ),
        ),
        for (final section in inspectionReportSections(item)) ...[
          heading(section.title),
          table(section.rows),
        ],
        // Left blank on purpose: written by hand on the printed form.
        heading('ملاحظات'),
        pw.Container(
          height: 150,
          padding: const pw.EdgeInsets.symmetric(horizontal: 9),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: line, width: .75),
          ),
          child: pw.Column(
            children: [
              for (var i = 0; i < 8; i++)
                pw.Expanded(
                  child: pw.Align(
                    alignment: pw.Alignment.bottomCenter,
                    child: pw.Divider(color: line, height: 1, thickness: .75),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
  return document.save();
}
