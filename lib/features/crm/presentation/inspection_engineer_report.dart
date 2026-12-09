import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_buttons.dart';
import '../data/crm_repository.dart';
import '../domain/crm_models.dart';

class InspectionEngineerReport extends StatefulWidget {
  const InspectionEngineerReport({
    super.key,
    required this.repository,
    required this.item,
    required this.onUploaded,
  });

  final CrmRepository repository;
  final CrmInspection item;
  final ValueChanged<CrmInspection> onUploaded;

  @override
  State<InspectionEngineerReport> createState() =>
      _InspectionEngineerReportState();
}

class _InspectionEngineerReportState extends State<InspectionEngineerReport> {
  bool _busy = false;
  String? _error;

  Future<void> _pickPhoto() async {
    final source = await showAppChoiceSheet<ImageSource>(
      context,
      title: 'صورة التقرير',
      choices: const [
        AppChoice(ImageSource.camera, 'التقاط صورة', icon: LucideIcons.camera),
        AppChoice(ImageSource.gallery, 'اختيار صورة', icon: LucideIcons.images),
      ],
    );
    if (source != null && mounted) await _upload(source);
  }

  Future<void> _upload(ImageSource source) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final photo = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1800,
        maxHeight: 1800,
        imageQuality: 85,
        requestFullMetadata: false,
      );
      if (photo == null || !mounted) return;
      final saved = await widget.repository.uploadInspectionReportPhoto(
        widget.item.id,
        photo.path,
      );
      if (mounted) widget.onUploaded(saved);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (item.engineerReport case final report? when report.isNotEmpty) ...[
          Text(report, style: const TextStyle(fontSize: 17)),
          const SizedBox(height: 10),
        ],
        if (item.reportPhotos.isEmpty && (item.engineerReport?.isEmpty ?? true))
          const Text('لا يوجد تقرير مرفق', style: TextStyle(fontSize: 16)),
        if (item.reportPhotos.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final photo in item.reportPhotos)
                _ReportPhotoTile(
                  key: ValueKey(photo.id),
                  name: photo.fileName,
                  load: () => widget.repository.inspectionReportPhoto(
                    item.id,
                    photo.id,
                  ),
                ),
            ],
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (item.canEditReport)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppAddButton(
              secondary: true,
              icon: LucideIcons.imagePlus,
              label: _busy ? 'جارٍ رفع الصورة…' : 'رفع صورة التقرير',
              onPressed: _busy ? null : _pickPhoto,
            ),
          ),
      ],
    );
  }
}

class _ReportPhotoTile extends StatefulWidget {
  const _ReportPhotoTile({super.key, required this.name, required this.load});

  final String name;
  final Future<Uint8List> Function() load;

  @override
  State<_ReportPhotoTile> createState() => _ReportPhotoTileState();
}

class _ReportPhotoTileState extends State<_ReportPhotoTile> {
  late Future<Uint8List> _bytes = widget.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: _bytes,
    builder: (context, snapshot) {
      final bytes = snapshot.data;
      return Semantics(
        button: bytes != null || snapshot.hasError,
        label: snapshot.hasError ? 'إعادة تحميل صورة التقرير' : widget.name,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: bytes != null
              ? () => showAppImageViewer(context, bytes, label: widget.name)
              : snapshot.hasError
              ? () => setState(() => _bytes = widget.load())
              : null,
          child: Ink(
            width: 94,
            height: 78,
            decoration: BoxDecoration(
              color: context.tokens.canvas,
              border: Border.all(color: context.tokens.line),
              borderRadius: BorderRadius.circular(10),
            ),
            child: bytes != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.memory(
                      bytes,
                      fit: BoxFit.cover,
                      cacheWidth: 210,
                    ),
                  )
                : Center(
                    child: snapshot.hasError
                        ? const Icon(LucideIcons.imageOff, size: 20)
                        : const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                  ),
          ),
        ),
      );
    },
  );
}
