import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/media/invoice_picker.dart';
import '../../../core/network/app_error_text.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_date_picker.dart';
import '../../../core/widgets/app_filter.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_text_field.dart';
import '../data/hr_repository.dart';
import '../domain/hr_models.dart';
import 'hr_widgets.dart';

/// Opens the request form; true once a request was filed.
Future<bool> showHrRequestForm(
  BuildContext context, {
  required HrRepository repository,
  String type = 'LEAVE',
  DateTime? date,
}) async =>
    await showAppSheet<bool>(
      context,
      tall: true,
      dismissible: false,
      builder: (context) =>
          _RequestForm(repository: repository, initialType: type, date: date),
    ) ??
    false;

class _RequestForm extends StatefulWidget {
  const _RequestForm({
    required this.repository,
    required this.initialType,
    this.date,
  });

  final HrRepository repository;
  final String initialType;
  final DateTime? date;

  @override
  State<_RequestForm> createState() => _RequestFormState();
}

class _RequestFormState extends State<_RequestForm> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  late String _type = widget.initialType;
  HrRequestOptions? _options;
  String? _leaveTypeId;
  String? _permissionTypeId;
  String? _missionTypeId;
  final _destination = TextEditingController();
  final _overtimeMinutes = TextEditingController(text: '60');

  /// Whether the shift on the chosen day takes overtime by a request, asked
  /// of the server for that day; null until it answers.
  bool? _overtimeOnDay;
  late DateTime _from = widget.date ?? _today;
  DateTime? _to;
  TimeOfDay? _fromTime;
  TimeOfDay? _toTime;
  String _punchType = 'IN';
  bool _missionHours = false;
  XFile? _attachment;
  bool _loading = true;
  bool _busy = false;
  Object? _error;
  bool _picked = false;

  /// Set by the first «إرسال»: the time fields say what is missing.
  bool _checked = false;

  /// The server's date. The phone's stands in only until any HR answer has
  /// synced the clock, and the options request does that on opening.
  DateTime get _today {
    final now = widget.repository.clock.now() ?? DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  /// Loads the form's choices; their answer also syncs the server's clock.
  @override
  void initState() {
    super.initState();
    widget.repository
        .requestOptions()
        .then((options) {
          if (!mounted) return;
          setState(() {
            _options = options;
            // The answer synced the server's clock; start from its day.
            if (widget.date == null && !_picked) _from = _today;
          });
          if (_type == 'OVERTIME') _checkOvertimeDay();
        })
        .catchError((Object error) {
          if (mounted) setState(() => _error = error);
        })
        .whenComplete(() {
          if (mounted) setState(() => _loading = false);
        });
  }

  /// Releases the text controllers.
  @override
  void dispose() {
    _reason.dispose();
    _destination.dispose();
    _overtimeMinutes.dispose();
    super.dispose();
  }

  /// Asks the server whether the chosen day's shift takes an overtime
  /// request; a late answer for a day no longer chosen is dropped.
  Future<void> _checkOvertimeDay() async {
    final day = _from;
    setState(() => _overtimeOnDay = null);
    try {
      final options = await widget.repository.requestOptions(on: day);
      if (mounted && day == _from && _type == 'OVERTIME') {
        setState(() => _overtimeOnDay = options.overtimeRequestable);
      }
    } catch (_) {
      // The server checks again on sending and explains any refusal.
    }
  }

  /// The types the form offers: overtime only when today's shift takes it by
  /// request, or when the form was opened for it.
  List<String> get _offeredTypes => [
    'LEAVE',
    'PERMISSION',
    'MISSION',
    'ATTENDANCE_CORRECTION',
    if ((_options?.overtimeRequestable ?? false) ||
        widget.initialType == 'OVERTIME' ||
        _type == 'OVERTIME')
      'OVERTIME',
  ];

  /// An overtime request is one day and a number of minutes, with no times.
  bool get _byMinutes => _type == 'OVERTIME';

  HrLeaveType? get _leaveType =>
      _options?.leaveTypes.where((type) => type.id == _leaveTypeId).firstOrNull;

  HrPermissionType? get _permissionType => _options?.permissionTypes
      .where((type) => type.id == _permissionTypeId)
      .firstOrNull;

  HrMissionType? get _missionType => _options?.missionTypes
      .where((type) => type.id == _missionTypeId)
      .firstOrNull;

  /// A mission type allowing only hours or only days decides; otherwise the
  /// employee does.
  bool get _missionByHours => switch (_missionType?.durationType) {
    'HOURS' => true,
    'DAYS' => false,
    _ => _missionHours,
  };

  /// Whole days for leave and day missions; one day with hours otherwise.
  bool get _wholeDays =>
      _type == 'LEAVE' || (_type == 'MISSION' && !_missionByHours);

  bool get _needsAttachment => switch (_type) {
    'LEAVE' => _leaveType?.attachmentRequired ?? false,
    'PERMISSION' => _permissionType?.attachmentRequired ?? false,
    'MISSION' => _missionType?.attachmentRequired ?? false,
    _ => false,
  };

  String _iso(DateTime value) => formatIsoDate(value);
  String _clock(TimeOfDay value) =>
      '${two(value.hour)}:${two(value.minute)}:00';

  bool get _timesMissing =>
      !_wholeDays &&
      !_byMinutes &&
      (_fromTime == null ||
          (_type != 'ATTENDANCE_CORRECTION' && _toTime == null));

  /// Checks the form, files the request and uploads any attachment.
  Future<void> _submit() async {
    setState(() => _checked = true);
    if (!_form.currentState!.validate() || _timesMissing) return;
    if (_needsAttachment && _attachment == null) {
      setState(() => _error = 'هذا النوع يتطلب مرفقًا');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final request = await widget.repository.createRequest(
        HrRequestInput(
          requestType: _type,
          leaveTypeId: _type == 'LEAVE' ? _leaveTypeId : null,
          permissionTypeId: _type == 'PERMISSION' ? _permissionTypeId : null,
          missionTypeId: _type == 'MISSION' ? _missionTypeId : null,
          destination: _type == 'MISSION' ? _destination.text : null,
          fromDate: _iso(_from),
          toDate: _wholeDays ? _iso(_to ?? _from) : null,
          fromTime: _wholeDays || _byMinutes || _fromTime == null
              ? null
              : _clock(_fromTime!),
          toTime:
              _wholeDays ||
                  _byMinutes ||
                  _type == 'ATTENDANCE_CORRECTION' ||
                  _toTime == null
              ? null
              : _clock(_toTime!),
          punchType: _type == 'ATTENDANCE_CORRECTION' ? _punchType : null,
          minutes: _byMinutes
              ? int.tryParse(_overtimeMinutes.text.trim())
              : null,
          reason: _reason.text,
        ),
      );
      if (_attachment != null) {
        await widget.repository.attach(request, _attachment!.path);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Takes a picked date, keeping the end on or after the start, and
  /// rechecks the shift when an overtime day changes.
  void _setDate(String iso, {required bool end}) {
    final picked = DateTime.tryParse(iso);
    if (picked == null) return;
    setState(() {
      _picked = true;
      if (end) {
        _to = picked;
      } else {
        _from = picked;
        if (_to != null && _to!.isBefore(picked)) _to = picked;
      }
    });
    if (!end && _type == 'OVERTIME') _checkOvertimeDay();
  }

  /// An empty time field opens on the server's time, never the phone's.
  TimeOfDay get _serverTime =>
      TimeOfDay.fromDateTime(widget.repository.clock.now() ?? _today);

  /// The form, showing only the fields the chosen request type needs.
  @override
  Widget build(BuildContext context) {
    final options = _options;
    final lastDate = _today.add(const Duration(days: 365));
    return AppSheetScaffold(
      title: 'طلب جديد',
      subtitle: 'يُرسل إلى المدير المباشر أو الموارد البشرية للقرار',
      closeEnabled: !_busy,
      onClose: () => Navigator.pop(context, false),
      footer: AppSheetActions(
        primaryLabel: 'إرسال الطلب',
        primaryIcon: LucideIcons.send,
        busy: _busy,
        busyLabel: 'جارٍ الإرسال…',
        onPrimary: _loading ? null : _submit,
      ),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ...[
              AppNotice(
                message: appErrorText(_error),
                icon: LucideIcons.circleAlert,
                tone: AppTone.danger,
              ),
              const SizedBox(height: 12),
            ],
            AppSelect<String>(
              label: 'نوع الطلب',
              value: _type,
              enabled: !_busy,
              options: [
                for (final type in _offeredTypes)
                  AppSelectOption(
                    value: type,
                    label: requestTypeLabel(type),
                    icon: requestTypeIcon(type),
                  ),
              ],
              onChanged: (value) {
                setState(() => _type = value ?? _type);
                if (_type == 'OVERTIME') _checkOvertimeDay();
              },
            ),
            const SizedBox(height: 12),
            if (_type == 'LEAVE') ...[
              AppSelect<String>(
                label: 'نوع الإجازة *',
                value: _leaveTypeId,
                enabled: !_busy && !_loading,
                placeholder: _loading ? 'جارٍ التحميل…' : 'اختر نوع الإجازة',
                options: [
                  for (final type
                      in options?.leaveTypes ?? const <HrLeaveType>[])
                    if (type.active)
                      AppSelectOption(
                        value: type.id,
                        label: type.name,
                        subtitle: _balanceText(options!, type),
                      ),
                ],
                onChanged: (value) => setState(() => _leaveTypeId = value),
                validator: (value) => value == null ? 'اختر نوع الإجازة' : null,
              ),
              const SizedBox(height: 12),
            ],
            if (_type == 'PERMISSION' &&
                (options?.permissionTypes.isNotEmpty ?? false)) ...[
              AppSelect<String>(
                label: 'نوع الإذن *',
                value: _permissionTypeId,
                enabled: !_busy,
                placeholder: 'اختر نوع الإذن',
                options: [
                  for (final type in options!.permissionTypes)
                    AppSelectOption(
                      value: type.id,
                      label: type.name,
                      subtitle: _permissionText(options, type),
                    ),
                ],
                onChanged: (value) => setState(() => _permissionTypeId = value),
                validator: (value) => value == null ? 'اختر نوع الإذن' : null,
              ),
              const SizedBox(height: 12),
            ],
            if (_type == 'MISSION' &&
                (options?.missionTypes.isNotEmpty ?? false)) ...[
              AppSelect<String>(
                label: 'نوع المأمورية *',
                value: _missionTypeId,
                enabled: !_busy,
                placeholder: 'اختر نوع المأمورية',
                options: [
                  for (final type in options!.missionTypes)
                    AppSelectOption(
                      value: type.id,
                      label: type.name,
                      subtitle: switch (type.durationType) {
                        'HOURS' => 'بالساعات',
                        'DAYS' => 'بالأيام',
                        _ => 'بالساعات أو الأيام',
                      },
                    ),
                ],
                onChanged: (value) => setState(() => _missionTypeId = value),
                validator: (value) =>
                    value == null ? 'اختر نوع المأمورية' : null,
              ),
              const SizedBox(height: 12),
            ],
            if (_type == 'MISSION') ...[
              AppTextField(
                label: 'الجهة',
                required: _missionType?.destinationRequired ?? false,
                hint: (_missionType?.destinationRequired ?? false)
                    ? null
                    : 'اختياري',
                controller: _destination,
                enabled: !_busy,
                maxLength: 200,
                showCounter: false,
                validator: (value) =>
                    (_missionType?.destinationRequired ?? false) &&
                        (value == null || value.trim().isEmpty)
                    ? 'اكتب جهة المأمورية'
                    : null,
              ),
              const SizedBox(height: 12),
            ],
            if (_type == 'MISSION' &&
                (_missionType == null ||
                    _missionType!.durationType == 'BOTH')) ...[
              AppSegmented<bool>(
                value: _missionHours,
                options: const [
                  (false, 'أيام كاملة', LucideIcons.calendarDays),
                  (true, 'ساعات من يوم', LucideIcons.clock),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _missionHours = value),
              ),
              const SizedBox(height: 12),
            ],
            if (_type == 'ATTENDANCE_CORRECTION') ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('البصمة المنسية', style: context.text.label),
              ),
              AppSegmented<String>(
                value: _punchType,
                options: const [
                  ('IN', 'حضور', LucideIcons.logIn),
                  ('OUT', 'انصراف', LucideIcons.logOut),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _punchType = value),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Expanded(
                  child: AppDateField(
                    label: _wholeDays ? 'من تاريخ' : 'التاريخ',
                    required: true,
                    value: _iso(_from),
                    enabled: !_busy,
                    lastDate: lastDate,
                    onChanged: (iso) => _setDate(iso, end: false),
                  ),
                ),
                if (_wholeDays) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppDateField(
                      label: 'إلى تاريخ',
                      required: true,
                      value: _iso(_to ?? _from),
                      enabled: !_busy,
                      firstDate: _from,
                      lastDate: lastDate,
                      onChanged: (iso) => _setDate(iso, end: true),
                    ),
                  ),
                ],
              ],
            ),
            if (_byMinutes) ...[
              const SizedBox(height: 12),
              AppTextField(
                label: 'المدة بالدقائق',
                required: true,
                controller: _overtimeMinutes,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                validator: (value) {
                  final minutes = int.tryParse(value?.trim() ?? '');
                  return minutes == null || minutes < 1 || minutes > 1440
                      ? 'اكتب مدة من 1 إلى 1440 دقيقة'
                      : null;
                },
              ),
              const SizedBox(height: 8),
              AppNotice(
                message: _overtimeOnDay == false
                    ? 'وردية هذا اليوم لا تحتسب الساعات الإضافية بالطلب.'
                    : 'يُعتمد الأقل بين مدة الطلب والزيادة الفعلية في اليوم.',
                icon: _overtimeOnDay == false
                    ? LucideIcons.circleAlert
                    : LucideIcons.info,
                tone: _overtimeOnDay == false ? AppTone.warning : AppTone.info,
              ),
            ],
            if (!_wholeDays && !_byMinutes) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: AppTimeField(
                      label: _type == 'ATTENDANCE_CORRECTION'
                          ? 'وقت البصمة'
                          : 'من الساعة',
                      required: true,
                      value: _fromTime,
                      enabled: !_busy,
                      initialTime: _serverTime,
                      errorText: _checked && _fromTime == null
                          ? 'اختر الوقت'
                          : null,
                      onChanged: (time) => setState(() => _fromTime = time),
                    ),
                  ),
                  if (_type != 'ATTENDANCE_CORRECTION') ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppTimeField(
                        label: 'إلى الساعة',
                        required: true,
                        value: _toTime,
                        enabled: !_busy,
                        initialTime: _serverTime,
                        errorText: _checked && _toTime == null
                            ? 'اختر الوقت'
                            : null,
                        onChanged: (time) => setState(() => _toTime = time),
                      ),
                    ),
                  ],
                ],
              ),
            ],
            if (_type == 'PERMISSION' && options?.permissions != null) ...[
              const SizedBox(height: 10),
              _PermissionNote(usage: options!.permissions!),
            ],
            const SizedBox(height: 12),
            AppTextField(
              label: 'السبب',
              required: _type == 'ATTENDANCE_CORRECTION',
              hint: _type == 'ATTENDANCE_CORRECTION' ? null : 'اختياري',
              controller: _reason,
              enabled: !_busy,
              maxLength: 1000,
              showCounter: false,
              minLines: 2,
              maxLines: 4,
              validator: (value) =>
                  _type == 'ATTENDANCE_CORRECTION' &&
                      (value == null || value.trim().isEmpty)
                  ? 'اذكر سبب نسيان البصمة'
                  : null,
            ),
            if (_type != 'ATTENDANCE_CORRECTION') ...[
              const SizedBox(height: 12),
              _AttachmentField(
                file: _attachment,
                required: _needsAttachment,
                onPick: _busy
                    ? null
                    : () async {
                        final files = await pickInvoiceImages(
                          context,
                          single: true,
                        );
                        if (files.isNotEmpty && mounted) {
                          setState(() => _attachment = files.first);
                        }
                      },
                onRemove: _busy
                    ? null
                    : () => setState(() => _attachment = null),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'يمكنك إلغاء الطلب ما دام قيد المراجعة.',
              style: context.text.caption,
            ),
          ],
        ),
      ),
    );
  }

  String? _permissionText(HrRequestOptions options, HrPermissionType type) {
    final used = options.permissionTypeUsage[type.id];
    final parts = [
      switch (type.positionType) {
        'DAY_START' => 'من بداية اليوم',
        'DAY_MIDDLE' => 'وسط اليوم',
        'DAY_END' => 'حتى نهاية اليوم',
        _ => null,
      },
      if (type.maxMinutes != null) 'حتى ${type.maxMinutes} دقيقة',
      if (type.periodMaxCount != null)
        '${used?.count ?? 0} من ${type.periodMaxCount} مرة',
      if (type.periodMaxMinutes != null)
        '${used?.minutes ?? 0} من ${type.periodMaxMinutes} دقيقة',
    ].whereType<String>();
    return parts.isEmpty ? null : parts.join(' · ');
  }

  String? _balanceText(HrRequestOptions options, HrLeaveType type) {
    final balance = options.balances
        .where((item) => item.leaveType?.id == type.id)
        .firstOrNull;
    if (balance == null) return type.paid ? null : 'بدون رصيد · غير مدفوعة';
    return 'متاح ${balance.availableDays} يوم';
  }
}

class _PermissionNote extends StatelessWidget {
  const _PermissionNote({required this.usage});
  final HrPermissionUsage usage;

  @override
  Widget build(BuildContext context) {
    final parts = [
      'المستخدم ${usage.usedMinutes}${usage.maxMinutes == null ? '' : ' من ${usage.maxMinutes}'} دقيقة',
      '${usage.usedCount}${usage.maxCount == null ? '' : ' من ${usage.maxCount}'} مرة',
    ];
    return AppNotice(
      message:
          'أذونات الفترة (${hrRange(hrDate(usage.fromDate), hrDate(usage.toDate))}): ${parts.join(' · ')}',
    );
  }
}

class _AttachmentField extends StatelessWidget {
  const _AttachmentField({
    required this.file,
    required this.required,
    required this.onPick,
    required this.onRemove,
  });

  final XFile? file;
  final bool required;
  final VoidCallback? onPick;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Material(
      color: file == null ? Colors.white : tokens.wash,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: file == null ? tokens.line : tokens.brand),
      ),
      child: InkWell(
        onTap: file == null ? onPick : null,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
          child: Row(
            children: [
              Icon(
                file == null ? LucideIcons.paperclip : LucideIcons.fileCheck,
                size: 18,
                color: file == null ? tokens.muted : tokens.brand,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  file?.name ?? (required ? 'إرفاق مستند *' : 'إرفاق مستند'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: required && file == null
                        ? AppTokens.warning
                        : tokens.ink,
                  ),
                ),
              ),
              if (file == null && !required)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: Text('اختياري', style: context.text.caption),
                ),
              if (file != null)
                IconButton(
                  tooltip: 'حذف المرفق',
                  onPressed: onRemove,
                  icon: const Icon(LucideIcons.x, size: 17),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
