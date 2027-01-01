import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/currency/company_currencies.dart';
import '../../../core/interaction/app_feedback.dart';
import '../../../core/network/api_page.dart';
import '../../../core/widgets/app_pagination.dart';
import '../../../core/widgets/app_filter.dart' show formatIsoDate;
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/app_date_picker.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/app_toast.dart';
import '../../custody/domain/custody_models.dart' show money, shortDate;
import '../../custody/presentation/custody_widgets.dart' show MessagePanel;
import '../../settings/domain/settings_models.dart';
import '../../workflow/data/workflow_repository.dart';
import '../../workflow/presentation/workflow_panel.dart';
import '../data/extract_repository.dart';
import '../domain/client_payment_models.dart';

/// The workflow type of a client payment.
const clientPaymentDocType = 'CONTRACTOR_CLIENT_PAYMENT';

/// «دفعات العميل» on a project's cost centre: what the client paid its
/// contractors directly. A new payment enters its approval chain as it is
/// recorded; its details carry the generic [WorkflowPanel].
class ClientPaymentsTab extends StatefulWidget {
  const ClientPaymentsTab({
    super.key,
    required this.repository,
    required this.centerId,
    this.workflow,
    this.canCreate = false,
    this.onChanged,
  });

  final ExtractRepository repository;
  final String centerId;
  final WorkflowRepository? workflow;

  /// CONTRACTOR_EXTRACT_CREATE: the add button and the edit in the details.
  final bool canCreate;

  /// After a payment is added or decided: the centre's figures change.
  final VoidCallback? onChanged;

  @override
  State<ClientPaymentsTab> createState() => _ClientPaymentsTabState();
}

class _ClientPaymentsTabState extends State<ClientPaymentsTab> {
  /// The page on screen; null until the first answer.
  ApiPage<ClientPayment>? _payments;
  int _page = 0;
  static const _pageSize = 20;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Loads the current page of the centre's client payments from the server.
  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await widget.repository.clientPayments(
        centerId: widget.centerId,
        page: _page,
        size: _pageSize,
      );
      if (mounted) setState(() => _payments = rows);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _form([ClientPayment? payment]) async {
    final saved = await showAppSheet<bool>(
      context,
      tall: true,
      dismissible: false,
      builder: (_) => _ClientPaymentSheet(
        repository: widget.repository,
        centerId: widget.centerId,
        payment: payment,
      ),
    );
    if (saved != true || !mounted) return;
    showAppToast(
      context,
      payment == null ? 'تم إرسال دفعة العميل للموافقة' : 'تم حفظ الدفعة',
      tone: AppTone.success,
    );
    await _load();
    widget.onChanged?.call();
  }

  Future<void> _open(ClientPayment payment) async {
    final result = await showAppSheet<String>(
      context,
      builder: (_) => _ClientPaymentDetail(
        payment: payment,
        workflow: widget.workflow,
        canEdit: widget.canCreate && payment.status != 'APPROVED',
      ),
    );
    if (!mounted) return;
    if (result == 'edit') {
      await _form(payment);
    } else if (result == 'changed') {
      await _load();
      widget.onChanged?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTableHeader(
          title: 'دفعات العميل',
          count: _payments?.total,
          addLabel: 'دفعة عميل جديدة',
          onAdd: widget.canCreate ? () => _form() : null,
        ),
        if (_error != null) ...[
          MessagePanel(message: _error.toString(), onRetry: _load),
          const SizedBox(height: 12),
        ],
        AppDataTable<ClientPayment>(
          columns: const [
            AppTableColumn('المقاول', 160),
            AppTableColumn('المبلغ', 110, numeric: true),
            AppTableColumn('التاريخ', 96),
            AppTableColumn('الحالة', 120),
            AppTableColumn('المرجع', 110),
            AppTableColumn('البيان', 200),
          ],
          rows: _payments?.items ?? const [],
          loading: _loading && _payments == null,
          empty: const AppEmptyState(
            icon: LucideIcons.inbox,
            title: 'لا توجد دفعات من العميل للمقاولين',
          ),
          onTap: _open,
          cells: (item) => [
            AppTableTitle(title: item.contractorName, subtitle: item.createdBy),
            AppMoney(money(item.amount)),
            Text(
              shortDate(item.paymentDate),
              style: TextStyle(color: tokens.muted),
            ),
            clientPaymentStatusTag(item.status),
            Text(item.reference ?? '—', style: TextStyle(color: tokens.muted)),
            Text(item.note, maxLines: 2, overflow: TextOverflow.ellipsis),
          ],
        ),
        if ((_payments?.total ?? 0) > _pageSize)
          AppPagination(
            page: _page,
            size: _pageSize,
            total: _payments!.total,
            disabled: _loading,
            onChanged: (value) {
              setState(() => _page = value);
              _load();
            },
          ),
      ],
    );
  }
}

Widget clientPaymentStatusTag(String status) => switch (status) {
  'PENDING' => const AppTag('بانتظار الموافقة', tone: AppTone.warning),
  'APPROVED' => const AppTag('معتمدة', tone: AppTone.success),
  'REJECTED' => const AppTag('مرفوضة', tone: AppTone.danger),
  _ => AppTag(status),
};

/// A client payment's details with its approval chain. Pops 'edit' to open
/// the form, 'changed' after a workflow action.
class _ClientPaymentDetail extends StatelessWidget {
  const _ClientPaymentDetail({
    required this.payment,
    required this.workflow,
    required this.canEdit,
  });

  final ClientPayment payment;
  final WorkflowRepository? workflow;
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final facts = [
      ('المقاول', payment.contractorName),
      ('التاريخ', shortDate(payment.paymentDate)),
      if (payment.reference?.isNotEmpty == true) ('المرجع', payment.reference!),
      ('البيان', payment.note),
      if (payment.createdBy != null) ('سجّلها', payment.createdBy!),
      if (payment.approvedBy != null) ('اعتمدها', payment.approvedBy!),
      if (payment.rejectedBy != null) ('رفضها', payment.rejectedBy!),
    ];
    return AppSheetScaffold(
      title: 'دفعة من العميل للمقاول',
      subtitle: payment.contractorName,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: AppMoney(money(payment.amount), size: 30)),
          const SizedBox(height: 8),
          Center(child: clientPaymentStatusTag(payment.status)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: tokens.sunken,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: tokens.line),
            ),
            child: Column(
              children: [
                for (final (i, (label, value)) in facts.indexed)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      border: i == 0
                          ? null
                          : Border(top: BorderSide(color: tokens.line)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 13,
                            color: tokens.muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            value,
                            textAlign: TextAlign.left,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (payment.rejectionReason?.isNotEmpty == true) ...[
            const SizedBox(height: 10),
            MessagePanel(message: 'سبب الرفض: ${payment.rejectionReason}'),
          ],
          if (canEdit) ...[
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppEditButton(
                tooltip: 'تعديل الدفعة',
                onPressed: () => Navigator.pop(context, 'edit'),
              ),
            ),
          ],
          if (workflow != null) ...[
            const SizedBox(height: 14),
            WorkflowPanel(
              repository: workflow!,
              docType: clientPaymentDocType,
              docId: payment.id,
              onChanged: () => Navigator.pop(context, 'changed'),
            ),
          ],
        ],
      ),
    );
  }
}

class _ClientPaymentSheet extends StatefulWidget {
  const _ClientPaymentSheet({
    required this.repository,
    required this.centerId,
    this.payment,
  });

  final ExtractRepository repository;
  final String centerId;
  final ClientPayment? payment;

  @override
  State<_ClientPaymentSheet> createState() => _ClientPaymentSheetState();
}

class _ClientPaymentSheetState extends State<_ClientPaymentSheet> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: widget.payment?.amount);
  late final _reference = TextEditingController(
    text: widget.payment?.reference,
  );
  late final _note = TextEditingController(text: widget.payment?.note);
  late String? _contractorId = widget.payment?.contractorId;
  late String _date =
      widget.payment?.paymentDate ?? formatIsoDate(DateTime.now());
  List<ReferenceRecord> _contractors = const [];
  bool _saving = false, _saved = false;
  String? _error;

  bool get _editing => widget.payment != null;

  @override
  void initState() {
    super.initState();
    _loadOptions();
  }

  Future<void> _loadOptions() async {
    try {
      final options = await widget.repository.options();
      if (mounted) {
        setState(
          () => _contractors = options.contractors
              .where((c) => c.active || c.id == _contractorId)
              .toList(growable: false),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.saveClientPayment(
        id: widget.payment?.id,
        contractorId: _contractorId!,
        centerId: widget.centerId,
        paymentDate: _date,
        amount: _amount.text,
        note: _note.text,
        reference: _reference.text,
        version: widget.payment?.version,
      );
      if (!mounted) return;
      setState(() => _saved = true);
      AppFeedback.success();
      await Future<void>.delayed(const Duration(milliseconds: 650));
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      AppFeedback.error();
      if (mounted) {
        setState(() {
          _error = error.toString();
          _saving = false;
        });
      }
    }
  }

  /// Asks who was paid, how much in the company's currency, and when.
  @override
  Widget build(BuildContext context) => AppSheetScaffold(
    title: _editing ? 'تعديل دفعة العميل' : 'دفعة عميل جديدة',
    subtitle: 'سداد العميل للمقاول مباشرة',
    closeEnabled: !_saving && !_saved,
    onClose: () => Navigator.pop(context, false),
    footer: AppSheetActions(
      primaryLabel: _editing ? 'حفظ' : 'إرسال للموافقة',
      primaryIcon: _editing ? LucideIcons.check : LucideIcons.send,
      busy: _saving,
      success: _saved,
      onPrimary: _save,
    ),
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            MessagePanel(message: _error!),
            const SizedBox(height: 12),
          ],
          AppSelect<String>(
            label: 'المقاول',
            value: _contractorId,
            enabled: !_saving && !_editing,
            placeholder: 'اختر المقاول',
            options: [
              for (final c in _contractors)
                AppSelectOption(value: c.id, label: c.name, subtitle: c.code),
            ],
            onChanged: (value) => setState(() => _contractorId = value),
            validator: (value) => value == null ? 'اختر المقاول' : null,
          ),
          const SizedBox(height: 12),
          AppAmountField(
            controller: _amount,
            currency: CompanyCurrencyScope.labelOf(context),
            enabled: !_saving,
            validator: (value) => (double.tryParse(value ?? '') ?? 0) <= 0
                ? 'أدخل مبلغًا صحيحًا'
                : null,
          ),
          const SizedBox(height: 12),
          AppDateField(
            label: 'تاريخ السداد',
            required: true,
            value: _date,
            enabled: !_saving,
            onChanged: (value) => setState(() => _date = value),
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: 'المرجع (اختياري)',
            controller: _reference,
            enabled: !_saving,
            maxLength: 200,
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: 'البيان',
            required: true,
            controller: _note,
            enabled: !_saving,
            minLines: 2,
            maxLines: 4,
            validator: (value) =>
                value == null || value.trim().isEmpty ? 'البيان مطلوب' : null,
          ),
        ],
      ),
    ),
  );
}
