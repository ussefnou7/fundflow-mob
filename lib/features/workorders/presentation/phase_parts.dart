import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/format/app_time.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/server_clock.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_toast.dart';
import '../data/work_orders_repository.dart';
import '../domain/work_order_models.dart';

/// Shared pieces of the order page and «المراحل»: dates, the delivery block and the hints
/// under a phase. Kept here so both screens show a phase the same way.

const _months = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

// Shows a yyyy-MM-dd day as «3 يناير 2027», or «3 يناير» without the year.
String workOrderDay(String? iso, {bool year = true}) {
  final day = DateTime.tryParse(iso ?? '');
  if (day == null) return '—';
  final text = '${day.day} ${_months[day.month - 1]}';
  return year ? '$text ${day.year}' : text;
}

// Shows a server moment as «24 يناير، 3:40 م» on the server's wall clock.
String workOrderMoment(String? value) {
  final moment = serverWallTime(value);
  if (moment == null) return '—';
  return '${moment.day} ${_months[moment.month - 1]}، ${appTime(moment)}';
}

// Shows a byte count the way the web does: كيلوبايت under a megabyte, else ميجابايت.
String workOrderFileSize(int bytes) {
  if (bytes < 1024 * 1024) {
    final kilobytes = (bytes / 1024).round();
    return '${kilobytes < 1 ? 1 : kilobytes} ك.ب';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} م.ب';
}

/// The step number of a phase; a green tick once accepted.
class PhaseStep extends StatelessWidget {
  // Shows [number] in a circle, or a tick when [accepted].
  const PhaseStep({super.key, required this.number, required this.accepted});

  final int number;
  final bool accepted;

  // Draws the circle.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: accepted ? AppTokens.success : tokens.canvas,
        border: accepted ? null : Border.all(color: tokens.line),
      ),
      child: accepted
          ? const Icon(LucideIcons.check, size: 14, color: Colors.white)
          : Text(
              '$number',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: tokens.muted,
              ),
            ),
    );
  }
}

/// A small icon and a line of text under a phase: a hint, a reason or who accepted it.
class PhaseHint extends StatelessWidget {
  // Shows [text] after [icon] in [tone]; neutral hints use the muted colour.
  const PhaseHint(this.text, {super.key, required this.icon, this.tone});

  final String text;
  final IconData icon;

  /// Null for a muted hint.
  final AppTone? tone;

  // Lays the icon beside the text.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final color = tone?.foreground(tokens) ?? tokens.muted;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Icon(icon, size: 14, color: color),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              fontWeight: tone == null ? FontWeight.w600 : FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

/// The last delivery of a phase: when, the link or the file, and the note.
class PhaseDelivery extends StatelessWidget {
  // Shows the delivery of [phase]; the file opens through [repository].
  const PhaseDelivery({
    super.key,
    required this.phase,
    required this.repository,
  });

  final WorkOrderPhase phase;
  final WorkOrdersRepository repository;

  // Lays out the delivered-at line, the pill and the note; nothing before a delivery.
  @override
  Widget build(BuildContext context) {
    final link = phase.deliveryLink;
    final file = phase.deliveryFile;
    if (phase.deliveredAt == null) return const SizedBox.shrink();
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'سُلّمت ${workOrderMoment(phase.deliveredAt)}',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: tokens.muted,
              ),
            ),
            if (link != null)
              _DeliveryPill(
                icon: LucideIcons.link,
                label: link,
                ltr: true,
                onTap: () => _openLink(context, link),
              )
            else if (file != null)
              _DeliveryPill(
                icon: file.isPdf ? LucideIcons.fileText : LucideIcons.image,
                label: file.fileName,
                detail: workOrderFileSize(file.byteSize),
                ltr: true,
                onTap: () => openDeliveryFile(context, repository, phase, file),
              ),
          ],
        ),
        if (phase.deliveryNote != null) ...[
          const SizedBox(height: 6),
          Text(
            phase.deliveryNote!,
            style: TextStyle(fontSize: 12.5, color: tokens.ink),
          ),
        ],
      ],
    );
  }

  // Opens a delivery link in the phone's browser; a link that cannot open says so.
  Future<void> _openLink(BuildContext context, String link) async {
    final uri = Uri.tryParse(link);
    final opened =
        uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      showAppToast(context, 'تعذر فتح الرابط', tone: AppTone.danger);
    }
  }
}

/// Opens a delivered file as uploaded: an image in the viewer, a PDF in the system preview.
Future<void> openDeliveryFile(
  BuildContext context,
  WorkOrdersRepository repository,
  WorkOrderPhase phase,
  DeliveryFile file,
) async {
  try {
    final bytes = await repository.deliveryFile(phase, file);
    if (!context.mounted) return;
    if (file.isPdf) {
      await Printing.layoutPdf(
        onLayout: (_) async => bytes,
        name: file.fileName,
      );
    } else {
      await showAppImageViewer(context, bytes, label: file.fileName);
    }
  } catch (error) {
    if (context.mounted) showAppErrorToast(context, error);
  }
}

/// A tappable pill holding the delivered link or file name.
class _DeliveryPill extends StatelessWidget {
  // Shows [label] after [icon]; [detail] is the file size.
  const _DeliveryPill({
    required this.icon,
    required this.label,
    required this.onTap,
    this.detail,
    this.ltr = false,
  });

  final IconData icon;
  final String label;
  final String? detail;
  final bool ltr;
  final VoidCallback onTap;

  // Draws the pill within the available width.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: tokens.canvas,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9),
        side: BorderSide(color: tokens.line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32, maxWidth: 260),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: tokens.brand),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: ltr ? TextDirection.ltr : null,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: tokens.ink,
                    ),
                  ),
                ),
                if (detail != null) ...[
                  const SizedBox(width: 6),
                  Text(
                    detail!,
                    style: TextStyle(fontSize: 10.5, color: tokens.muted),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The brand-coloured edge that marks the phase being worked on, or amber while it waits.
Color? phaseEdgeColor(BuildContext context, PhaseStatus status) =>
    switch (status) {
      PhaseStatus.inProgress => context.tokens.brand,
      PhaseStatus.delivered => AppTokens.warning,
      _ => null,
    };

/// One phase row's frame: the coloured edge, padding and the hairline above it.
class PhaseRowFrame extends StatelessWidget {
  // Wraps [child] in the row frame; [first] drops the hairline; [onTap] opens the phase.
  const PhaseRowFrame({
    super.key,
    required this.child,
    required this.first,
    this.edge,
    this.onTap,
  });

  final Widget child;
  final bool first;
  final Color? edge;
  final VoidCallback? onTap;

  // Draws the row.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final body = Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: child,
    );
    return Container(
      decoration: BoxDecoration(
        border: first ? null : Border(top: BorderSide(color: tokens.line)),
      ),
      child: Stack(
        children: [
          onTap == null ? body : InkWell(onTap: onTap, child: body),
          if (edge != null)
            PositionedDirectional(
              start: 0,
              top: 10,
              bottom: 10,
              child: Container(
                width: 3,
                decoration: BoxDecoration(
                  color: edge,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A phase's button: filled for the main step, outlined for the others.
class PhaseActionButton extends StatelessWidget {
  // Shows [label] with [icon]; a null [onPressed] disables it.
  const PhaseActionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.primary = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool primary;

  // Draws the 44px button; the label shrinks rather than overflow a half-width slot.
  @override
  Widget build(BuildContext context) {
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size.fromHeight(44)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 12),
      ),
    );
    final text = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    final glyph = Icon(icon, size: 17);
    return primary
        ? FilledButton.icon(
            onPressed: onPressed,
            style: style,
            icon: glyph,
            label: text,
          )
        : OutlinedButton.icon(
            onPressed: onPressed,
            style: style,
            icon: glyph,
            label: text,
          );
  }
}
