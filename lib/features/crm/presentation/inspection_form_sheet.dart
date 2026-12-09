import 'package:flutter/material.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_text_field.dart';
import '../data/crm_repository.dart';
import '../domain/crm_models.dart';
import 'crm_form_widgets.dart';

class InspectionFormSheet extends StatefulWidget {
  const InspectionFormSheet({
    super.key,
    required this.repository,
    required this.lead,
    this.inspection,
    this.initialAddress,
  });
  final CrmRepository repository;
  final CrmLeadSummary lead;
  final CrmInspection? inspection;
  final String? initialAddress;

  @override
  State<InspectionFormSheet> createState() => _InspectionFormSheetState();
}

class _InspectionFormSheetState extends State<InspectionFormSheet> {
  late final _price = TextEditingController(
    text: widget.inspection?.agreedPrice,
  );
  late final _address = TextEditingController(
    text: widget.inspection == null
        ? widget.initialAddress
        : widget.inspection!.address,
  );
  late final _location = TextEditingController(
    text: widget.inspection?.locationUrl,
  );
  late final _area = TextEditingController(text: widget.inspection?.area);
  late final _hours = TextEditingController(
    text: widget.inspection?.expectedHours,
  );
  late final _selected = [...?widget.inspection?.engineers];
  List<CrmRef> _engineers = const [];
  List<CrmRef> _types = const [];
  String? _typeId;

  /// The type is the client's; asked here only for a client who has none yet.
  bool get _needsType =>
      widget.inspection == null && widget.lead.projectType == null;
  DateTime? _date;
  TimeOfDay? _time;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadOptions();
  }

  Future<void> _loadOptions() async {
    try {
      final values = await Future.wait([
        widget.repository.inspectionEngineers(),
        if (_needsType) widget.repository.projectTypes(),
      ]);
      if (!mounted) return;
      setState(() {
        _engineers = values[0];
        if (_needsType) _types = values[1];
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  void dispose() {
    _price.dispose();
    _address.dispose();
    _location.dispose();
    _area.dispose();
    _hours.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final price = num.tryParse(_price.text.trim());
    final areaText = _area.text.trim();
    final hoursText = _hours.text.trim();
    final area = num.tryParse(areaText);
    final hours = num.tryParse(hoursText);
    if (_busy) return;
    if ((_needsType && _typeId == null) ||
        _selected.isEmpty ||
        (widget.inspection == null && (_date == null || _time == null)) ||
        price == null ||
        !price.isFinite ||
        price < 0) {
      setState(
        () => _error = 'أكمل البيانات المطلوبة واختر مهندسًا واحدًا على الأقل.',
      );
      return;
    }
    if ((areaText.isNotEmpty &&
            (area == null || !area.isFinite || area <= 0)) ||
        (hoursText.isNotEmpty &&
            (hours == null || !hours.isFinite || hours <= 0))) {
      setState(() => _error = 'أدخل قيمة أكبر من صفر للمساحة والوقت المتوقع.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.saveInspection(
        leadId: widget.lead.id,
        inspectionTypeId: _needsType ? _typeId : null,
        scheduledAt: widget.inspection == null
            ? crmOffsetIso(crmDateAtTime(_date!, _time!))
            : null,
        engineerIds: _selected.map((engineer) => engineer.id).toList(),
        agreedPrice: price,
        address: _address.text,
        locationUrl: _location.text,
        area: area,
        expectedHours: hours,
        existing: widget.inspection,
      );
      if (mounted) Navigator.pop(context, true);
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
    title: widget.inspection == null ? 'حجز معاينة' : 'تعديل المعاينة',
    subtitle: widget.lead.name,
    primaryLabel: widget.inspection == null ? 'حجز المعاينة' : 'حفظ',
    busy: _busy,
    error: _error,
    onSave: _save,
    children: [
      if (_needsType) ...[
        AppSelect<String>(
          label: 'نوع المشروع *',
          value: _typeId,
          options: [
            for (final type in _types)
              AppSelectOption(value: type.id, label: type.name),
          ],
          onChanged: (value) => setState(() => _typeId = value),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 4),
          child: Text(
            'العميل بدون نوع مشروع؛ سيُحفظ عليه ولن يُسأل مرة أخرى.',
            style: TextStyle(fontSize: 12),
          ),
        ),
        const SizedBox(height: 12),
      ],
      if (widget.inspection == null) ...[
        CrmDateTimePickerFields(
          date: _date,
          time: _time,
          dateLabel: 'تاريخ المعاينة *',
          timeLabel: 'الوقت *',
          onDate: (value) => setState(() => _date = value),
          onTime: (value) => setState(() => _time = value),
        ),
      ],
      const SizedBox(height: 12),
      AppSelect<String>(
        label: 'المهندسون *',
        placeholder: 'إضافة مهندس',
        enabled: !_busy,
        options: [
          for (final engineer in _engineers)
            if (!_selected.any((selected) => selected.id == engineer.id))
              AppSelectOption(value: engineer.id, label: engineer.name),
        ],
        onChanged: (id) {
          if (id != null) {
            setState(
              () => _selected.add(
                _engineers.firstWhere((engineer) => engineer.id == id),
              ),
            );
          }
        },
      ),
      if (_selected.isNotEmpty)
        Wrap(
          spacing: 8,
          children: [
            for (final engineer in _selected)
              InputChip(
                label: Text(engineer.name),
                onDeleted: _busy
                    ? null
                    : () => setState(() => _selected.remove(engineer)),
              ),
          ],
        ),
      for (final (controller, label, hint) in [
        (_price, 'السعر المتفق عليه *', null),
        (_area, 'المساحة (م²)', 'اختياري'),
        (_hours, 'الوقت المتوقع (ساعة)', 'اختياري'),
      ]) ...[
        const SizedBox(height: 12),
        AppTextField(
          label: label,
          hint: hint,
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textDirection: TextDirection.ltr,
        ),
      ],
      const SizedBox(height: 12),
      AppTextField(
        label: 'العنوان',
        hint: 'اختياري — عنوان العميل لو تُرك فارغًا',
        controller: _address,
      ),
      const SizedBox(height: 12),
      AppTextField(
        label: 'رابط الموقع (Google أو Apple)',
        hint: 'اختياري',
        controller: _location,
        keyboardType: TextInputType.url,
        textDirection: TextDirection.ltr,
      ),
    ],
  );
}
