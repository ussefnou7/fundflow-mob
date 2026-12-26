import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/app_error_text.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_text_field.dart';
import '../data/scm_repository.dart';
import '../domain/scm_models.dart';

/// Refuses an empty value in a field the server requires.
String? _requiredText(String? value) =>
    value == null || value.trim().isEmpty ? 'هذا الحقل مطلوب' : null;

/// Adds a supplier to the open company; closes with true once saved.
class SupplierSheet extends StatefulWidget {
  // Saves through [repository].
  const SupplierSheet({super.key, required this.repository});

  final ScmRepository repository;

  // Holds the typed values until the server accepts them.
  @override
  State<SupplierSheet> createState() => _SupplierSheetState();
}

class _SupplierSheetState extends State<SupplierSheet> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _contactName = TextEditingController();
  final _phone = TextEditingController();
  final _taxNo = TextEditingController();
  final _commercialNo = TextEditingController();
  final _address = TextEditingController();
  final _notes = TextEditingController();
  bool _saving = false;
  Object? _error;

  /// Releases every field.
  @override
  void dispose() {
    for (final field in [
      _code,
      _name,
      _contactName,
      _phone,
      _taxNo,
      _commercialNo,
      _address,
      _notes,
    ]) {
      field.dispose();
    }
    super.dispose();
  }

  /// Sends the supplier; a refusal such as a used code stays on the sheet.
  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.createSupplier(
        code: _code.text,
        name: _name.text,
        contactName: _contactName.text,
        phone: _phone.text,
        taxNo: _taxNo.text,
        commercialNo: _commercialNo.text,
        address: _address.text,
        notes: _notes.text,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Lays out the required pair first, then the optional details.
  @override
  Widget build(BuildContext context) => AppSheetScaffold(
    title: 'إضافة مورد',
    closeEnabled: !_saving,
    footer: AppSheetActions(
      primaryLabel: 'إضافة المورد',
      busy: _saving,
      onPrimary: _save,
      secondaryLabel: 'إلغاء',
      onSecondary: () => Navigator.pop(context),
    ),
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            AppNotice(
              tone: AppTone.danger,
              icon: LucideIcons.circleAlert,
              message: appErrorText(_error),
            ),
            const SizedBox(height: 10),
          ],
          AppTextField(
            label: 'كود المورد',
            required: true,
            controller: _code,
            textDirection: TextDirection.ltr,
            maxLength: 50,
            showCounter: false,
            validator: _requiredText,
          ),
          const SizedBox(height: 10),
          AppTextField(
            label: 'اسم المورد',
            required: true,
            controller: _name,
            maxLength: 200,
            showCounter: false,
            validator: _requiredText,
          ),
          const SizedBox(height: 10),
          _optional('مسؤول التواصل', _contactName, 150),
          _optional('الهاتف', _phone, 50, keyboard: TextInputType.phone),
          _optional('الرقم الضريبي', _taxNo, 50),
          _optional('السجل التجاري', _commercialNo, 50),
          _optional('العنوان', _address, 500, lines: 2),
          _optional('ملاحظات', _notes, 1000, lines: 2),
        ],
      ),
    ),
  );

  /// One optional field, limited to what the server stores.
  Widget _optional(
    String label,
    TextEditingController controller,
    int maxLength, {
    TextInputType? keyboard,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: AppTextField(
      label: label,
      hint: 'اختياري',
      controller: controller,
      maxLength: maxLength,
      showCounter: false,
      keyboardType: keyboard,
      minLines: lines,
      maxLines: lines == 1 ? 1 : lines + 2,
    ),
  );
}

/// Adds the warehouse of a cost centre; closes with true once saved. The
/// company's main warehouse is made by the server, never here.
class WarehouseSheet extends StatefulWidget {
  // Offers [costCenters], which must not include a centre with a warehouse.
  const WarehouseSheet({
    super.key,
    required this.repository,
    required this.costCenters,
    required this.members,
  });

  final ScmRepository repository;
  final List<ScmRef> costCenters, members;

  // Holds the choices until the server accepts them.
  @override
  State<WarehouseSheet> createState() => _WarehouseSheetState();
}

class _WarehouseSheetState extends State<WarehouseSheet> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _name = TextEditingController();
  String? _costCenterId;
  String? _keeperId;
  bool _saving = false;
  Object? _error;

  /// Releases both fields.
  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  /// Sends the warehouse; a refusal stays on the sheet with its reason.
  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.createWarehouse(
        costCenterId: _costCenterId!,
        code: _code.text,
        name: _name.text,
        keeperId: _keeperId,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// The centre is the only required choice; its code and name fill the rest.
  @override
  Widget build(BuildContext context) => AppSheetScaffold(
    title: 'إضافة مخزن',
    subtitle: 'مخزن واحد لكل مركز تكلفة',
    closeEnabled: !_saving,
    footer: AppSheetActions(
      primaryLabel: 'إضافة المخزن',
      busy: _saving,
      onPrimary: _save,
      secondaryLabel: 'إلغاء',
      onSecondary: () => Navigator.pop(context),
    ),
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            AppNotice(
              tone: AppTone.danger,
              icon: LucideIcons.circleAlert,
              message: appErrorText(_error),
            ),
            const SizedBox(height: 10),
          ],
          AppSelect<String>(
            label: 'مركز التكلفة *',
            value: _costCenterId,
            options: _options(widget.costCenters),
            validator: (value) => value == null ? 'اختر مركز التكلفة' : null,
            onChanged: (value) => setState(() => _costCenterId = value),
          ),
          const SizedBox(height: 10),
          AppTextField(
            label: 'كود المخزن',
            hint: 'اختياري، وإلا كود المركز',
            controller: _code,
            maxLength: 50,
            showCounter: false,
          ),
          const SizedBox(height: 10),
          AppTextField(
            label: 'اسم المخزن',
            hint: 'اختياري، وإلا اسم المركز',
            controller: _name,
            maxLength: 200,
            showCounter: false,
          ),
          const SizedBox(height: 10),
          AppSelect<String?>(
            label: 'مسؤول المخزن',
            value: _keeperId,
            options: [
              const AppSelectOption(value: null, label: 'بدون'),
              ..._options(widget.members),
            ],
            onChanged: (value) => setState(() => _keeperId = value),
          ),
        ],
      ),
    ),
  );

  /// Shows each record by name with its code under it.
  List<AppSelectOption<String>> _options(List<ScmRef> records) => [
    for (final record in records)
      AppSelectOption(
        value: record.id,
        label: record.name,
        subtitle: record.code,
      ),
  ];
}
