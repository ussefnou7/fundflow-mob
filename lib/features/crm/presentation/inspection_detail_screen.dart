import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/navigation/app_page_route.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/monetizer_loader.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/interaction/app_feedback.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../custody/domain/custody_models.dart' show money;
import '../../custody/presentation/custody_widgets.dart';
import '../data/crm_repository.dart';
import '../domain/crm_models.dart';
import 'crm_form_widgets.dart';
import 'inspection_appointment_sheet.dart';
import 'inspection_engineer_report.dart';
import 'inspection_form_sheet.dart';
import 'inspection_report.dart';
import 'inspection_report_sheet.dart';

class InspectionDetailScreen extends StatefulWidget {
  const InspectionDetailScreen({
    super.key,
    required this.repository,
    required this.id,
    required this.permissions,
    this.initialLeadName,
    this.onChanged,
    this.onOpenInspection,
    this.embedded = false,
  });
  final CrmRepository repository;
  final String id;
  final Set<String> permissions;
  final String? initialLeadName;
  final VoidCallback? onChanged;
  final ValueChanged<String>? onOpenInspection;
  final bool embedded;

  @override
  State<InspectionDetailScreen> createState() => _InspectionDetailScreenState();
}

class _InspectionDetailScreenState extends State<InspectionDetailScreen> {
  CrmInspection? _item;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final item = await widget.repository.inspection(widget.id);
      if (mounted) {
        setState(() {
          _item = item;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _launch(String value) async {
    final uri = Uri.parse(value);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        mounted) {
      showAppToast(context, 'تعذر فتح الرابط.', tone: AppTone.danger);
    }
  }

  Future<void> _openForm(Widget child) async {
    final saved = await showAppSheet<bool>(
      context,
      tall: true,
      dismissible: false,
      builder: (_) => child,
    );
    if (saved == true && mounted) {
      await _load();
      if (mounted) widget.onChanged?.call();
    }
  }

  void _openRelatedInspection(String id) {
    final onOpen = widget.onOpenInspection;
    if (onOpen != null) {
      onOpen(id);
      return;
    }
    Navigator.of(context).pushReplacement(
      AppPageRoute(
        builder: (_) => InspectionDetailScreen(
          repository: widget.repository,
          id: id,
          permissions: widget.permissions,
        ),
      ),
    );
  }

  Future<void> _changeAppointment(
    CrmInspection item, {
    required bool rescheduling,
  }) async {
    final updated = await showAppSheet<CrmInspection>(
      context,
      tall: true,
      dismissible: false,
      builder: (_) => InspectionAppointmentSheet(
        repository: widget.repository,
        item: item,
        rescheduling: rescheduling,
      ),
    );
    if (updated == null || !mounted) return;
    widget.onChanged?.call();
    if (updated.id != item.id) {
      _openRelatedInspection(updated.id);
    } else {
      setState(() => _item = updated);
    }
  }

  Future<void> _openMaps(CrmInspection item) async {
    final url = item.mapsUrl;
    if (url == null) return;
    if (item.locationUrl != null || item.address == null) {
      await _launch(url);
      return;
    }
    final selected = await showAppChoiceSheet<String>(
      context,
      title: 'فتح العنوان في',
      choices: [
        AppChoice(url, 'خرائط Google', icon: LucideIcons.mapPinned),
        AppChoice(
          Uri.https('maps.apple.com', '/', {'q': item.address!}).toString(),
          'خرائط Apple',
          icon: LucideIcons.mapPinned,
        ),
      ],
    );
    if (selected != null && mounted) await _launch(selected);
  }

  // Shows the inspection, including whose custody holds its posted net.
  @override
  Widget build(BuildContext context) {
    final item = _item;
    final sections = item == null
        ? const <Widget>[]
        : <Widget>[
            _header(context, item),
            if (_error != null) ...[
              const SizedBox(height: 12),
              MessagePanel(message: _error!, onRetry: _load),
            ],
            const SizedBox(height: 14),
            _InspectionPanel(
              title: 'بيانات المعاينة',
              children: [
                ...[
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _InspectionButton(
                        icon: LucideIcons.printer,
                        label: 'الطباعة و PDF',
                        onPressed: () => _openForm(
                          InspectionReportSheet(
                            repository: widget.repository,
                            item: item,
                          ),
                        ),
                      ),
                      if (item.status == 'BOOKED' &&
                          widget.permissions.contains(
                            'CRM_INSPECTION_MANAGE',
                          )) ...[
                        _InspectionButton(
                          icon: LucideIcons.pencil,
                          label: 'تعديل المعاينة',
                          onPressed: () => _openForm(
                            InspectionFormSheet(
                              repository: widget.repository,
                              lead: item.lead,
                              inspection: item,
                            ),
                          ),
                        ),
                        _InspectionButton(
                          icon: LucideIcons.calendarClock,
                          label: 'تأجيل',
                          onPressed: () =>
                              _changeAppointment(item, rescheduling: true),
                        ),
                        _InspectionButton(
                          icon: LucideIcons.calendarX2,
                          label: 'إلغاء المعاينة',
                          onPressed: () =>
                              _changeAppointment(item, rescheduling: false),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                ],

                _FieldsGrid(
                  fields: [
                    ('نوع المشروع', item.inspectionType?.name ?? '—'),
                    (
                      'المهندسون',
                      item.engineerNames.isEmpty ? '—' : item.engineerNames,
                    ),
                    ('المساحة', item.area == null ? '—' : '${item.area} م²'),
                    (
                      'الوقت المتوقع',
                      item.expectedHours == null
                          ? '—'
                          : '${item.expectedHours} ساعة',
                    ),
                    (
                      'رقم الهاتف',
                      item.lead.mobile.isEmpty ? '—' : item.lead.mobile,
                    ),
                  ],
                ),
                const SizedBox(height: 13),
                _LabeledValue(label: 'العنوان', value: item.address ?? '—'),
                const Divider(height: 23),
                if (item.cancelledBySide != null) ...[
                  const Divider(height: 23),
                  _LabeledValue(
                    label: 'الطرف الذي طلب التغيير',
                    value: item.cancelledBySide == 'CLIENT'
                        ? 'العميل'
                        : 'الشركة',
                  ),
                ],
                if (item.cancelReason != null)
                  _LabeledValue(label: 'السبب', value: item.cancelReason!),
                if (item.replacesId != null || item.replacedById != null)
                  Wrap(
                    spacing: 6,
                    children: [
                      if (item.replacesId != null)
                        TextButton(
                          onPressed: () =>
                              _openRelatedInspection(item.replacesId!),
                          child: const Text('الموعد السابق'),
                        ),
                      if (item.replacedById != null)
                        TextButton(
                          onPressed: () =>
                              _openRelatedInspection(item.replacedById!),
                          child: const Text('الموعد الجديد'),
                        ),
                    ],
                  ),
                if (item.notes case final notes? when notes.isNotEmpty) ...[
                  const Divider(height: 23),
                  _LabeledValue(label: 'الملاحظات', value: notes),
                ],
              ],
            ),
            const SizedBox(height: 14),
            _InspectionPanel(
              title: 'تقرير المهندس',
              children: [
                InspectionEngineerReport(
                  key: ValueKey(item.id),
                  repository: widget.repository,
                  item: item,
                  onUploaded: (updated) {
                    setState(() => _item = updated);
                    widget.onChanged?.call();
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),
            _InspectionPanel(
              title: 'التحصيل',
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  decoration: BoxDecoration(
                    color: Color.alphaBlend(
                      context.tokens.brand.withValues(alpha: .08),
                      Theme.of(context).colorScheme.surface,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: _LabeledValue(
                    label: 'صافي التحصيل',
                    value: item.net == null ? '—' : money(item.net!),
                    prominent: true,
                    numeric: true,
                  ),
                ),
                const SizedBox(height: 8),
                _financeLine(context, 'المتفق عليه', item.agreedPrice),
                _financeLine(context, 'المحصل', item.collectedAmount),
                _financeLine(context, 'إجمالي المصاريف', item.expensesTotal),
                if (item.custodyHolder != null) ...[
                  const SizedBox(height: 8),
                  _LabeledValue(
                    label: 'الصافي في عهدة',
                    value: item.custodyHolder!.name,
                  ),
                ],
                if (item.canCollect) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _InspectionButton(
                      icon: item.collectedAmount == null
                          ? LucideIcons.check
                          : LucideIcons.pencil,
                      label: item.collectedAmount == null
                          ? 'تسجيل التحصيل'
                          : 'تعديل التحصيل',
                      prominent: item.collectedAmount == null,
                      onPressed: () => _openForm(
                        _InspectionMoneySheet(
                          item: item,
                          repository: widget.repository,
                          collecting: true,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),
            _InspectionPanel(
              title: 'المصاريف',
              action: item.canAddExpense
                  ? _InspectionButton(
                      icon: LucideIcons.plus,
                      label: 'إضافة مصروف',
                      prominent: true,
                      onPressed: () => _openForm(
                        _InspectionMoneySheet(
                          item: item,
                          repository: widget.repository,
                          collecting: false,
                        ),
                      ),
                    )
                  : null,
              children: [
                if (item.expenses.isEmpty)
                  Text(
                    'لا توجد مصاريف',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: context.tokens.muted,
                    ),
                  ),
                if (item.expenses.isNotEmpty)
                  _InspectionExpensesTable(item: item),
              ],
            ),
          ];
    final content = item == null
        ? Center(
            child: _error == null
                ? const MonetizerLoader()
                : MessagePanel(message: _error!, onRetry: _load),
          )
        : widget.embedded
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: sections,
          )
        : ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
            children: sections,
          );
    if (widget.embedded) return content;
    return AppDetailScaffold(
      title: 'تفاصيل المعاينة',
      subtitle: item?.lead.name ?? widget.initialLeadName,
      body: item == null
          ? content
          : RefreshIndicator(
              onRefresh: () => AppFeedback.refresh(_load),
              child: content,
            ),
    );
  }

  /// A compact header: client, status and appointment, then small
  /// call / WhatsApp / maps actions.
  Widget _header(BuildContext context, CrmInspection item) {
    final tokens = context.tokens;
    final phone = item.lead.mobile.replaceAll(RegExp(r'\D'), '');
    final whatsappPhone = phone.startsWith('0') ? '2$phone' : phone;
    final name = Text(
      item.lead.name,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 18,
        height: 1.3,
        fontWeight: FontWeight.w800,
      ),
    );
    final actions = <Widget>[
      if (phone.isNotEmpty) ...[
        _QuickAction(
          icon: LucideIcons.phone,
          label: 'اتصال',
          onPressed: () => _launch('tel:${item.lead.mobile}'),
        ),
        _QuickAction(
          icon: LucideIcons.messageCircle,
          label: 'واتساب',
          onPressed: () => _launch('https://wa.me/$whatsappPhone'),
        ),
      ],
      if (item.mapsUrl != null)
        _QuickAction(
          icon: LucideIcons.mapPinned,
          label: 'الخرائط',
          semanticsLabel: 'فتح الموقع في الخرائط',
          onPressed: () => _openMaps(item),
        ),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border.all(color: tokens.line),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: widget.initialLeadName == null
                    ? name
                    : Hero(
                        tag: 'inspection-lead-${widget.id}',
                        child: Material(
                          type: MaterialType.transparency,
                          child: name,
                        ),
                      ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: AppTag(
                  crmInspectionStatusLabels[item.status] ?? item.status,
                  tone: switch (item.status) {
                    'DONE' => AppTone.success,
                    'CANCELLED' || 'NO_SHOW' => AppTone.danger,
                    'RESCHEDULED' => AppTone.warning,
                    _ => AppTone.neutral,
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(LucideIcons.calendarClock, size: 15, color: tokens.muted),
              const SizedBox(width: 6),
              Text(
                inspectionAppointment(item.scheduledAt),
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  color: tokens.muted,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: actions),
          ],
        ],
      ),
    );
  }

  Widget _financeLine(BuildContext context, String label, String? value) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.tokens.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 13.5, color: context.tokens.muted),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              value == null ? '—' : money(value),
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _InspectionMoneySheet extends StatefulWidget {
  const _InspectionMoneySheet({
    required this.item,
    required this.repository,
    required this.collecting,
  });

  final CrmInspection item;
  final CrmRepository repository;
  final bool collecting;

  @override
  State<_InspectionMoneySheet> createState() => _InspectionMoneySheetState();
}

class _InspectionMoneySheetState extends State<_InspectionMoneySheet> {
  late final _amount = TextEditingController(
    text: widget.collecting
        ? widget.item.collectedAmount ?? widget.item.agreedPrice
        : '',
  );
  final _type = TextEditingController();
  final _note = TextEditingController();
  late String? _custodyHolderId = widget.item.custodyHolder?.id;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _type.dispose();
    _note.dispose();
    super.dispose();
  }

  /// Whether the signed-in user has to say whose custody the net goes to.
  bool get _choosesHolder =>
      widget.collecting && widget.item.custodyHolderOptions.isNotEmpty;

  // Submits a collection or expense after checking the amount and any required holder.
  Future<void> _save() async {
    if (_busy) return;
    final amount = num.tryParse(_amount.text.trim());
    if (amount == null ||
        !amount.isFinite ||
        amount < 0 ||
        (!widget.collecting && (amount == 0 || _type.text.trim().isEmpty))) {
      setState(
        () => _error = widget.collecting
            ? 'أدخل المبلغ المحصل.'
            : 'أدخل نوع المصروف ومبلغه.',
      );
      return;
    }
    if (_choosesHolder && _custodyHolderId == null) {
      setState(() => _error = 'حدّد من استلم المبلغ لينزل الصافي في عهدته.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.collecting) {
        await widget.repository.collectInspection(
          widget.item,
          amount,
          custodyHolderId: _choosesHolder ? _custodyHolderId : null,
        );
      } else {
        await widget.repository.addInspectionExpense(
          widget.item.id,
          expenseType: _type.text,
          amount: amount,
          note: _note.text,
        );
      }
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

  // Shows the holder selector when the server requires it for collection.
  @override
  Widget build(BuildContext context) => CrmFormSheet(
    title: widget.collecting
        ? (widget.item.collectedAmount == null
              ? 'تسجيل التحصيل'
              : 'تعديل التحصيل')
        : 'إضافة مصروف',
    subtitle: widget.item.lead.name,
    primaryLabel: 'حفظ',
    busy: _busy,
    error: _error,
    onSave: _save,
    children: [
      if (!widget.collecting)
        AppTextField(
          label: 'نوع المصروف',
          required: true,
          controller: _type,
          maxLength: 100,
        ),
      AppTextField(
        label: widget.collecting ? 'المبلغ المحصل فعليًا *' : 'مبلغ المصروف *',
        controller: _amount,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textDirection: TextDirection.ltr,
      ),
      if (_choosesHolder) ...[
        const SizedBox(height: 12),
        AppSelect<String>(
          label: 'ينزل الصافي في عهدة *',
          placeholder: 'اختر من استلم المبلغ',
          value: _custodyHolderId,
          options: [
            for (final holder in widget.item.custodyHolderChoices)
              AppSelectOption(value: holder.id, label: holder.name),
          ],
          onChanged: (value) => setState(() => _custodyHolderId = value),
        ),
      ],
      if (!widget.collecting) ...[
        const SizedBox(height: 12),
        AppTextField(label: 'الملاحظة', controller: _note, maxLength: 1000),
      ],
    ],
  );
}

class _InspectionPanel extends StatelessWidget {
  const _InspectionPanel({
    required this.title,
    required this.children,
    this.action,
  });
  final String title;
  final List<Widget> children;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      border: Border.all(color: context.tokens.line),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            ?action,
          ],
        ),
        const SizedBox(height: 10),
        ...children,
      ],
    ),
  );
}

class _FieldsGrid extends StatelessWidget {
  const _FieldsGrid({required this.fields});
  final List<(String, String)> fields;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 12.0;
      final width =
          constraints.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 225
          ? constraints.maxWidth
          : (constraints.maxWidth - gap) / 2;
      return Wrap(
        spacing: gap,
        runSpacing: 11,
        children: [
          for (final (label, value) in fields)
            SizedBox(
              width: width,
              child: _LabeledValue(label: label, value: value),
            ),
        ],
      );
    },
  );
}

class _LabeledValue extends StatelessWidget {
  const _LabeledValue({
    required this.label,
    required this.value,
    this.prominent = false,
    this.numeric = false,
  });
  final String label;
  final String value;
  final bool prominent;
  final bool numeric;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: context.tokens.muted,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        value,
        textDirection: numeric ? TextDirection.ltr : null,
        style: TextStyle(
          fontSize: prominent ? 24 : 14.5,
          height: 1.35,
          fontWeight: prominent ? FontWeight.w800 : FontWeight.w700,
          color: prominent ? context.tokens.brandStrong : context.tokens.ink,
        ),
      ),
    ],
  );
}

class _InspectionExpensesTable extends StatelessWidget {
  const _InspectionExpensesTable({required this.item});
  final CrmInspection item;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final tint = Color.alphaBlend(
      tokens.brand.withValues(alpha: .08),
      Theme.of(context).colorScheme.surface,
    );
    const labelStyle = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700);
    Widget cell(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      child: child,
    );
    Widget amount(String value) => Align(
      alignment: AlignmentDirectional.topEnd,
      child: Text(
        money(value),
        textDirection: TextDirection.ltr,
        style: labelStyle,
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(11),
      child: Table(
        columnWidths: {
          0: const FlexColumnWidth(1.85),
          1: const FlexColumnWidth(),
        },
        border: TableBorder(horizontalInside: BorderSide(color: tokens.line)),
        children: [
          TableRow(
            decoration: BoxDecoration(color: tint),
            children: [
              cell(const Text('نوع المصروف', style: labelStyle)),
              cell(
                const Text(
                  'المبلغ',
                  textAlign: TextAlign.end,
                  style: labelStyle,
                ),
              ),
            ],
          ),
          for (final expense in item.expenses)
            TableRow(
              children: [
                cell(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(expense.expenseType, style: labelStyle),
                      if (expense.note case final note? when note.isNotEmpty)
                        Text(
                          'الملاحظة: $note',
                          style: TextStyle(fontSize: 12.5, color: tokens.muted),
                        ),
                      if (expense.attachmentName case final name?
                          when name.isNotEmpty)
                        Text(
                          'الإيصال: $name',
                          style: TextStyle(fontSize: 12.5, color: tokens.muted),
                        ),
                    ],
                  ),
                ),
                cell(amount(expense.amount)),
              ],
            ),
          TableRow(
            decoration: BoxDecoration(color: tint),
            children: [
              cell(const Text('الإجمالي', style: labelStyle)),
              cell(amount(item.expensesTotal)),
            ],
          ),
        ],
      ),
    );
  }
}

class _InspectionButton extends StatelessWidget {
  const _InspectionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.prominent = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool prominent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: prominent ? Colors.white : tokens.brandStrong,
        backgroundColor: prominent
            ? tokens.brand
            : Color.alphaBlend(
                tokens.brand.withValues(alpha: .07),
                Theme.of(context).colorScheme.surface,
              ),
        side: BorderSide(color: prominent ? tokens.brand : tokens.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        minimumSize: const Size(0, 40),
        textStyle: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 14,
          fontWeight: FontWeight.w800,
        ),
      ),
      icon: Icon(icon, size: 16),
      label: Text(label, textAlign: TextAlign.center),
    );
  }
}

/// A small pill action in the inspection header.
class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.semanticsLabel,
  });
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: tokens.brandStrong,
        side: BorderSide(color: tokens.line),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        minimumSize: const Size(0, 34),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const TextStyle(
          fontFamily: 'Cairo',
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
      icon: Icon(icon, size: 15),
      label: Text(label, semanticsLabel: semanticsLabel),
    );
  }
}
