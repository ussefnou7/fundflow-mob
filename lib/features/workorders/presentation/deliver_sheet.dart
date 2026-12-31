import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_text_field.dart';
import '../data/work_orders_repository.dart';
import '../domain/work_order_models.dart';
import 'phase_parts.dart';

/// The largest delivery file the server takes: 10 MB.
const _maxDeliveryBytes = 10 * 1024 * 1024;

/// Opens the delivery sheet of [phase]: an https link or one image or PDF, never both,
/// with an optional note. Returns true once the server has the delivery.
Future<bool> showDeliverSheet(
  BuildContext context, {
  required WorkOrdersRepository repository,
  required WorkOrderPhase phase,
}) async =>
    await showAppSheet<bool>(
      context,
      tall: true,
      dismissible: false,
      builder: (_) => _DeliverSheet(repository: repository, phase: phase),
    ) ==
    true;

/// A file chosen for the delivery, before it is sent.
class _PickedFile {
  const _PickedFile({
    required this.path,
    required this.name,
    required this.bytes,
    required this.isPdf,
  });

  final String path;
  final String name;
  final int bytes;
  final bool isPdf;
}

enum _Mode { link, file }

class _DeliverSheet extends StatefulWidget {
  // Holds the phase being delivered.
  const _DeliverSheet({required this.repository, required this.phase});

  final WorkOrdersRepository repository;
  final WorkOrderPhase phase;

  // Creates the sheet state.
  @override
  State<_DeliverSheet> createState() => _DeliverSheetState();
}

class _DeliverSheetState extends State<_DeliverSheet> {
  final _link = TextEditingController();
  final _note = TextEditingController();
  _Mode _mode = _Mode.file;
  _PickedFile? _file;
  String? _problem;
  bool _busy = false;

  // Frees the text controllers.
  @override
  void dispose() {
    _link.dispose();
    _note.dispose();
    super.dispose();
  }

  // Takes a photo or picks one from the gallery at full quality (no resizing or compression).
  Future<void> _pickImage(ImageSource source) async {
    try {
      final image = await ImagePicker().pickImage(
        source: source,
        requestFullMetadata: false,
      );
      if (image == null) return;
      final name = image.name.toLowerCase();
      final isPng = name.endsWith('.png');
      final isJpeg = name.endsWith('.jpg') || name.endsWith('.jpeg');
      if (!isPng && !isJpeg) {
        _refuse('الصورة يجب أن تكون JPEG أو PNG.');
        return;
      }
      await _take(image.path, image.name, isPdf: false);
    } on PlatformException {
      _refuse(
        'تعذر فتح الكاميرا أو الصور. راجع الإذن في إعدادات الجهاز ثم حاول مجددًا.',
      );
    }
  }

  // Picks a PDF or an image from the phone's files, byte for byte.
  Future<void> _pickDocument() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg'],
      );
      final picked = result?.files.singleOrNull;
      final path = picked?.path;
      if (picked == null || path == null) return;
      await _take(
        path,
        picked.name,
        isPdf: picked.name.toLowerCase().endsWith('.pdf'),
      );
    } on PlatformException {
      _refuse('تعذر فتح الملفات. حاول مجددًا.');
    }
  }

  // Keeps a chosen file when it is within the size limit.
  Future<void> _take(String path, String name, {required bool isPdf}) async {
    final bytes = await XFile(path).length();
    if (bytes > _maxDeliveryBytes) {
      _refuse('ملف التسليم لا يتجاوز 10 م.ب.');
      return;
    }
    if (!mounted) return;
    setState(() {
      _file = _PickedFile(path: path, name: name, bytes: bytes, isPdf: isPdf);
      _problem = null;
    });
  }

  // Shows why a file or link cannot be used.
  void _refuse(String message) {
    if (mounted) setState(() => _problem = message);
  }

  // Whether the typed link is an https address, as the server requires.
  bool _isHttpsLink(String value) {
    final uri = Uri.tryParse(value.trim());
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  // Sends the delivery and closes the sheet once the server has it.
  Future<void> _deliver() async {
    final note = _note.text.trim().isEmpty ? null : _note.text.trim();
    final link = _link.text.trim();
    if (_mode == _Mode.link && link.isNotEmpty && !_isHttpsLink(link)) {
      _refuse('الرابط يجب أن يبدأ بـ https://');
      return;
    }
    if (_mode == _Mode.file && _file == null) {
      _refuse('اختر ملف التسليم.');
      return;
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await widget.repository.deliver(
        widget.phase,
        link: _mode == _Mode.link && link.isNotEmpty ? link : null,
        filePath: _mode == _Mode.file ? _file!.path : null,
        note: note,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      _refuse('$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // Lays out the link-or-file switch, the chosen input and the note.
  @override
  Widget build(BuildContext context) {
    return AppSheetScaffold(
      title: 'تسليم المرحلة',
      subtitle: widget.phase.title,
      closeEnabled: !_busy,
      footer: AppSheetActions(
        primaryLabel: 'تسليم',
        primaryIcon: LucideIcons.send,
        busy: _busy,
        busyLabel: 'جارٍ الإرسال',
        onPrimary: _busy || (_mode == _Mode.file && _file == null)
            ? null
            : _deliver,
        secondaryLabel: 'تراجع',
        onSecondary: _busy ? null : () => Navigator.pop(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<_Mode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: _Mode.link,
                label: Text('رابط'),
                icon: Icon(LucideIcons.link, size: 16),
              ),
              ButtonSegment(
                value: _Mode.file,
                label: Text('ملف'),
                icon: Icon(LucideIcons.paperclip, size: 16),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: _busy
                ? null
                : (selected) => setState(() {
                    _mode = selected.first;
                    _problem = null;
                  }),
          ),
          const SizedBox(height: AppSpace.sm),
          if (_mode == _Mode.link)
            AppTextField(
              label: 'الرابط',
              hint: 'https:// — رابط Drive أو Dropbox',
              controller: _link,
              keyboardType: TextInputType.url,
              textDirection: TextDirection.ltr,
              maxLength: 1000,
            )
          else if (_file != null)
            _PickedFileCard(
              file: _file!,
              onClear: _busy ? null : () => setState(() => _file = null),
            )
          else ...[
            Row(
              children: [
                Expanded(
                  child: _PickTile(
                    label: 'تصوير',
                    icon: LucideIcons.camera,
                    onTap: () => _pickImage(ImageSource.camera),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _PickTile(
                    label: 'من الصور',
                    icon: LucideIcons.image,
                    onTap: () => _pickImage(ImageSource.gallery),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _PickTile(
                    label: 'من الملفات',
                    icon: LucideIcons.fileText,
                    onTap: _pickDocument,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const PhaseHint(
              'صورة أو PDF، حتى 10 م.ب. لا يُضغط الملف.',
              icon: LucideIcons.info,
            ),
          ],
          const SizedBox(height: AppSpace.sm),
          AppTextField(
            label: 'ملاحظة',
            hint: 'اختياري',
            controller: _note,
            minLines: 3,
            maxLines: 5,
            maxLength: 2000,
          ),
          if (_problem != null) ...[
            const SizedBox(height: 10),
            AppNotice(
              message: _problem!,
              icon: LucideIcons.circleAlert,
              tone: AppTone.danger,
            ),
          ],
        ],
      ),
    );
  }
}

/// One of the three ways to choose a file: camera, gallery or files.
class _PickTile extends StatelessWidget {
  // Shows [label] under [icon].
  const _PickTile({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  // Draws the tile.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(color: tokens.line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: tokens.brandTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 19, color: tokens.brand),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: tokens.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The chosen file, its type and size, with a button to choose again.
class _PickedFileCard extends StatelessWidget {
  // Shows [file]; [onClear] removes it.
  const _PickedFileCard({required this.file, required this.onClear});

  final _PickedFile file;
  final VoidCallback? onClear;

  // Draws the card.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: tokens.brandTint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            file.isPdf ? LucideIcons.fileText : LucideIcons.image,
            size: 18,
            color: tokens.brand,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: tokens.ink,
                  ),
                ),
                Text(
                  '${file.isPdf ? 'PDF' : 'صورة'} · ${workOrderFileSize(file.bytes)} · يُرفع بجودته الكاملة',
                  style: TextStyle(fontSize: 11, color: tokens.muted),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'إزالة الملف',
            onPressed: onClear,
            icon: Icon(LucideIcons.x, size: 18, color: tokens.muted),
          ),
        ],
      ),
    );
  }
}
