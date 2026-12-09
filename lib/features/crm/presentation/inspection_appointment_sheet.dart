import 'package:flutter/material.dart';

import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_text_field.dart';
import '../data/crm_repository.dart';
import '../domain/crm_models.dart';
import 'crm_form_widgets.dart';

class InspectionAppointmentSheet extends StatefulWidget {
  const InspectionAppointmentSheet({
    super.key,
    required this.repository,
    required this.item,
    required this.rescheduling,
  });

  final CrmRepository repository;
  final CrmInspection item;
  final bool rescheduling;

  @override
  State<InspectionAppointmentSheet> createState() =>
      _InspectionAppointmentSheetState();
}

class _InspectionAppointmentSheetState
    extends State<InspectionAppointmentSheet> {
  final _reason = TextEditingController();
  String? _side;
  DateTime? _date;
  TimeOfDay? _time;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final side = _side;
    if (side == null) {
      setState(() => _error = 'حدد الطرف الذي طلب التغيير.');
      return;
    }
    if (widget.rescheduling && (_date == null || _time == null)) {
      setState(() => _error = 'حدد التاريخ والوقت الجديدين.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final updated = await widget.repository.changeInspectionAppointment(
        widget.item,
        side: side,
        reason: _reason.text,
        scheduledAt: widget.rescheduling
            ? crmOffsetIso(crmDateAtTime(_date!, _time!))
            : null,
      );
      if (mounted) Navigator.pop(context, updated);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => CrmFormSheet(
    title: widget.rescheduling ? 'تأجيل المعاينة' : 'إلغاء المعاينة',
    subtitle: widget.item.lead.name,
    primaryLabel: widget.rescheduling ? 'تأكيد التأجيل' : 'تأكيد الإلغاء',
    busy: _busy,
    error: _error,
    onSave: _save,
    children: [
      if (widget.rescheduling) ...[
        CrmDateTimePickerFields(
          date: _date,
          time: _time,
          dateLabel: 'التاريخ الجديد',
          timeLabel: 'الوقت الجديد',
          onDate: (value) => setState(() => _date = value),
          onTime: (value) => setState(() => _time = value),
        ),
        const SizedBox(height: 12),
      ],
      AppSelect<String>(
        label: 'الطرف الذي طلب التغيير',
        value: _side,
        enabled: !_busy,
        options: const [
          AppSelectOption(value: 'COMPANY', label: 'الشركة'),
          AppSelectOption(value: 'CLIENT', label: 'العميل'),
        ],
        onChanged: (value) {
          if (value != null) setState(() => _side = value);
        },
      ),
      const SizedBox(height: 12),
      AppTextField(
        label: 'السبب',
        controller: _reason,
        enabled: !_busy,
        maxLength: 500,
        minLines: 2,
        maxLines: 4,
      ),
    ],
  );
}
