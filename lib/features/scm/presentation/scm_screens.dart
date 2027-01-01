import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/currency/company_currencies.dart';
import '../../../core/currency/currency_catalog.dart';
import '../../../core/network/api_error.dart';
import '../../../core/widgets/monetizer_loader.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/format/exact_decimal.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/format/app_value.dart';
import '../../../core/navigation/app_page_route.dart';
import '../../../core/widgets/app_date_picker.dart';
import '../../../core/widgets/app_document.dart';
import '../../../core/widgets/app_filter.dart';
import '../../../core/widgets/app_pagination.dart';
import '../../../core/widgets/app_select.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/app_table.dart';
import '../../../core/widgets/app_screen.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_toast.dart';
import '../../custody/domain/custody_models.dart'
    show shortDate, ExpenseReference;
import '../../custody/presentation/custody_widgets.dart';
import '../../workflow/data/workflow_repository.dart';
import '../data/scm_repository.dart';
import '../domain/scm_models.dart';
import 'scm_directory_sheets.dart';
import 'scm_document_form_widgets.dart';
import 'scm_document_labels.dart';
import 'scm_document_page.dart';

/// Opens a purchasing document's page and answers whether anything on it
/// changed, however the reader left it, so the opener knows to reload.
Future<bool> showScmDocumentDetail(
  BuildContext context, {
  required ScmRepository repository,
  required ScmDocumentKind kind,
  required String id,
  required String documentNo,
  required Set<String> permissions,
  String? currentUserId,
  WorkflowRepository? workflow,
}) async {
  var changed = false;
  await Navigator.of(context).push(
    AppPageRoute<void>(
      builder: (_) => ScmDocumentPage(
        repository: repository,
        kind: kind,
        id: id,
        documentNo: documentNo,
        permissions: permissions,
        currentUserId: currentUserId,
        workflow: workflow,
        openEditor: (context, document) =>
            _openDraftEditor(context, repository, kind, document),
        onChanged: () => changed = true,
      ),
    ),
  );
  return changed;
}

/// Opens the form of a draft; a cash invoice is never edited.
Future<bool?> _openDraftEditor(
  BuildContext context,
  ScmRepository repository,
  ScmDocumentKind kind,
  ScmDocumentDetail document,
) => showAppSheet<bool>(
  context,
  tall: true,
  dismissible: false,
  builder: (_) => switch (kind) {
    ScmDocumentKind.requests => _PurchaseRequestSheet(
      repository: repository,
      document: document,
    ),
    ScmDocumentKind.orders => _PurchaseDocumentSheet(
      repository: repository,
      kind: kind,
      document: document,
    ),
    ScmDocumentKind.receipts => _ReceiptEditSheet(
      repository: repository,
      document: document,
    ),
    ScmDocumentKind.cashPurchases => const SizedBox.shrink(),
  },
);

/// What narrows a document list on the server; null means all.
typedef _ScmListFilter = ({String? status, String? warehouseId});

const _ScmListFilter _noFilter = (status: null, warehouseId: null);

class ScmDocumentsScreen extends StatefulWidget {
  const ScmDocumentsScreen({
    super.key,
    required this.repository,
    required this.kind,
    required this.permissions,
    this.currentUserId,
    this.workflow,
  });

  final ScmRepository repository;
  final ScmDocumentKind kind;
  final Set<String> permissions;
  final String? currentUserId;
  final WorkflowRepository? workflow;

  @override
  State<ScmDocumentsScreen> createState() => _ScmDocumentsScreenState();
}

class _ScmDocumentsScreenState extends State<ScmDocumentsScreen> {
  ScmPage<ScmDocumentSummary>? _result;
  int _page = 0;
  _ScmListFilter _filter = _noFilter;
  List<ScmRef> _warehouses = const [];
  bool _loading = true;
  String? _error;

  bool get _canCreate => switch (widget.kind) {
    ScmDocumentKind.requests => widget.permissions.contains(
      'SCM_REQUESTS_CREATE',
    ),
    ScmDocumentKind.orders => widget.permissions.contains('SCM_ORDERS_MANAGE'),
    ScmDocumentKind.cashPurchases =>
      widget.permissions.contains('SCM_CASH_PURCHASES_CREATE') &&
          widget.permissions.contains('CUSTODY_EXPENSE_CREATE'),
    ScmDocumentKind.receipts => false,
  };

  String get _createLabel => switch (widget.kind) {
    ScmDocumentKind.requests => 'طلب جديد',
    ScmDocumentKind.orders => 'أمر جديد',
    ScmDocumentKind.cashPurchases => 'فاتورة جديدة',
    ScmDocumentKind.receipts => '',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.repository.documents(
        widget.kind,
        page: _page,
        status: _filter.status,
        warehouseId: _filter.warehouseId,
      );
      if (mounted) setState(() => _result = result);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _create() async {
    final saved = await showAppSheet<bool>(
      context,
      tall: true,
      dismissible: false,
      builder: (_) => switch (widget.kind) {
        ScmDocumentKind.requests => _PurchaseRequestSheet(
          repository: widget.repository,
        ),
        ScmDocumentKind.orders ||
        ScmDocumentKind.cashPurchases => _PurchaseDocumentSheet(
          repository: widget.repository,
          kind: widget.kind,
        ),
        ScmDocumentKind.receipts => const SizedBox.shrink(),
      },
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _open(ScmDocumentSummary summary) async {
    final changed = await showScmDocumentDetail(
      context,
      repository: widget.repository,
      kind: widget.kind,
      id: summary.id,
      documentNo: summary.documentNo,
      permissions: widget.permissions,
      currentUserId: widget.currentUserId,
      workflow: widget.workflow,
    );
    if (changed && mounted) await _load();
  }

  /// Edits the filters in the shared sheet, loading the warehouses once.
  Future<void> _openFilters() async {
    if (_warehouses.isEmpty) {
      try {
        final options = await widget.repository.options();
        _warehouses = options.warehouses;
      } catch (error) {
        if (mounted) showAppErrorToast(context, error);
        return;
      }
    }
    if (!mounted) return;
    final filter = await showAppFilterSheet<_ScmListFilter>(
      context: context,
      subtitle: widget.kind.listTitle,
      initial: _filter,
      empty: _noFilter,
      isActive: (draft) => draft != _noFilter,
      fields: (context, draft, update) => AppFilterGrid(
        children: [
          AppSelect<String?>(
            compact: true,
            label: 'الحالة',
            value: draft.status,
            options: [
              const AppSelectOption(value: null, label: 'كل الحالات'),
              for (final status in widget.kind.statuses)
                AppSelectOption(value: status, label: scmStatusLabel(status)),
            ],
            onChanged: (status) =>
                update((status: status, warehouseId: draft.warehouseId)),
          ),
          AppSelect<String?>(
            compact: true,
            label: 'المخزن',
            value: draft.warehouseId,
            options: [
              const AppSelectOption(value: null, label: 'كل المخازن'),
              for (final warehouse in _warehouses)
                AppSelectOption(value: warehouse.id, label: warehouse.name),
            ],
            onChanged: (warehouseId) =>
                update((status: draft.status, warehouseId: warehouseId)),
          ),
        ],
      ),
    );
    if (filter != null && filter != _filter && mounted) _applyFilter(filter);
  }

  /// Starts the filtered list again from its first page.
  void _applyFilter(_ScmListFilter filter) {
    setState(() {
      _filter = filter;
      _page = 0;
    });
    _load();
  }

  /// The chosen filters in one line; empty when nothing is filtered.
  String get _filterSummary => [
    if (_filter.status != null) scmStatusLabel(_filter.status!),
    for (final warehouse in _warehouses)
      if (warehouse.id == _filter.warehouseId) warehouse.name,
  ].join(' · ');

  /// Lays out the filter bar, then the documents in one panel.
  @override
  Widget build(BuildContext context) {
    final items = _result?.items ?? const <ScmDocumentSummary>[];
    return AppScreen(
      title: widget.kind.listTitle,
      subtitle: '${_result?.total ?? 0} مستند',
      actions: [
        if (_canCreate)
          AppAddButton(
            key: ValueKey('create-${widget.kind.name}'),
            label: _createLabel,
            onPressed: _create,
          ),
      ],
      onRefresh: _load,
      body: [
        AppFilterBar(
          activeCount: _filter == _noFilter ? 0 : 1,
          summary: _filterSummary,
          onOpen: _openFilters,
          onClear: _filter == _noFilter ? null : () => _applyFilter(_noFilter),
        ),
        const SizedBox(height: 10),
        if (widget.kind == ScmDocumentKind.receipts) ...[
          _ScmFlowHint(kind: widget.kind),
          const SizedBox(height: 10),
        ],
        if (_loading && _result != null) ...[
          const LinearProgressIndicator(minHeight: 2),
          const SizedBox(height: 10),
        ],
        if (_error != null)
          AppErrorPanel(error: _error, onRetry: _load)
        else if (_loading && _result == null)
          const AppSkeletonList(rows: 3)
        else if (items.isEmpty)
          AppEmptyState(
            icon: widget.kind.icon,
            title: _filter == _noFilter
                ? 'لا توجد ${widget.kind.listTitle}'
                : 'لا توجد نتائج للفلاتر المختارة',
          )
        else ...[
          AppRecordList(
            children: [
              for (final item in items)
                _ScmDocumentRow(item: item, onTap: () => _open(item)),
            ],
          ),
          const SizedBox(height: 10),
          AppPagination(
            page: _page,
            size: _result!.size,
            total: _result!.total,
            disabled: _loading,
            onChanged: (page) {
              setState(() => _page = page);
              _load();
            },
          ),
        ],
        const SizedBox(height: 24),
      ],
    );
  }
}

/// One document in its list: who and how much, then number, place and status.
class _ScmDocumentRow extends StatelessWidget {
  const _ScmDocumentRow({required this.item, required this.onTap});

  final ScmDocumentSummary item;
  final VoidCallback onTap;

  /// Falls back to the warehouse as the title when no party is named.
  @override
  Widget build(BuildContext context) {
    final party = item.party;
    final hasParty = party?.isNotEmpty == true;
    final lineCount = item.lineCount;
    return AppRecordRow(
      title: hasParty ? party! : item.warehouse.name,
      figure: item.total == null ? null : formatMoney(item.total!),
      detail: hasParty ? item.warehouse.name : null,
      caption: [
        item.documentNo,
        shortDate(item.date),
        if (lineCount != null) 'البنود: $lineCount',
      ].join(' · '),
      tag: ScmStatusTag(item.status),
      onTap: onTap,
    );
  }
}

class _PurchaseRequestSheet extends StatefulWidget {
  const _PurchaseRequestSheet({required this.repository, this.document});
  final ScmRepository repository;
  final ScmDocumentDetail? document;

  @override
  State<_PurchaseRequestSheet> createState() => _PurchaseRequestSheetState();
}

class _PurchaseRequestSheetState extends State<_PurchaseRequestSheet> {
  final _form = GlobalKey<FormState>();
  final _linesKey = GlobalKey<ScmDocumentLinesCardState>();
  final _notes = TextEditingController();
  final List<ScmLineDraft> _lines = [];
  ScmOptions? _options;
  String _warehouseId = '';
  DateTime _date = DateTime.now();
  DateTime? _needDate;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final document = widget.document;
    if (document != null) {
      _warehouseId = document.warehouse.id;
      _date = DateTime.parse(document.date);
      _needDate = document.needDate == null
          ? null
          : DateTime.parse(document.needDate!);
      _notes.text = document.notes ?? '';
      _lines.addAll(document.lines.map(_draftFromLine));
    }
    _loadOptions();
  }

  Future<void> _loadOptions() async {
    try {
      final options = await widget.repository.options();
      if (mounted) setState(() => _options = options);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  void dispose() {
    _notes.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_linesKey.currentState?.hasOpenDraft == true) {
      setState(() => _error = 'احفظ أو ألغِ البند المفتوح أولًا');
      return;
    }
    if (_lines.isEmpty) {
      setState(() => _error = 'أضف بندًا واحدًا على الأقل');
      return;
    }
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final lines = [
        for (final line in _lines)
          {
            'materialId': line.materialId,
            'unitId': line.unitId,
            'quantity': ExactDecimal.parse(line.quantity.text).toString(),
            if (line.notes.text.trim().isNotEmpty)
              'notes': line.notes.text.trim(),
          },
      ];
      final document = widget.document;
      if (document == null) {
        await widget.repository.createRequest(
          warehouseId: _warehouseId,
          date: _date.toIso8601String().substring(0, 10),
          needDate: _needDate?.toIso8601String().substring(0, 10),
          notes: _notes.text,
          lines: lines,
        );
      } else {
        await widget.repository.updateRequest(
          id: document.id,
          version: document.version,
          warehouseId: _warehouseId,
          date: _date.toIso8601String().substring(0, 10),
          needDate: _needDate?.toIso8601String().substring(0, 10),
          notes: _notes.text,
          lines: lines,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppSheetScaffold(
    title: widget.document == null ? 'طلب شراء جديد' : 'تعديل طلب الشراء',
    closeEnabled: !_saving,
    footer: AppSheetActions(
      primaryLabel: widget.document == null ? 'حفظ الطلب' : 'حفظ التعديلات',
      busy: _saving,
      onPrimary: _options == null ? null : _save,
      secondaryLabel: 'إلغاء',
      onSecondary: () => Navigator.pop(context),
    ),
    child: _options == null && _error == null
        ? const Center(child: MonetizerLoader())
        : Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null)
                  MessagePanel(message: _error!, onRetry: _loadOptions),
                ScmDocumentMasterCard(
                  title: 'بيانات الطلب',
                  children: [
                    AppSelect<String>(
                      label: 'المخزن *',
                      value: _warehouseId.isEmpty ? null : _warehouseId,
                      options: [
                        for (final item in _options?.warehouses ?? const [])
                          AppSelectOption(value: item.id, label: item.name),
                      ],
                      validator: (value) =>
                          value == null ? 'اختر المخزن' : null,
                      onChanged: (value) =>
                          setState(() => _warehouseId = value ?? ''),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _DateField(
                            label: 'تاريخ الطلب',
                            value: _date,
                            onChanged: (value) => setState(() => _date = value),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _DateField(
                            label: 'تاريخ الاحتياج',
                            value: _needDate,
                            onChanged: (value) =>
                                setState(() => _needDate = value),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    AppTextField(
                      label: 'ملاحظات',
                      controller: _notes,
                      minLines: 2,
                      maxLines: 4,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ScmDocumentLinesCard(
                  key: _linesKey,
                  lines: _lines,
                  materials: _options?.materials ?? const [],
                  priced: false,
                  onChanged: () => setState(() => _error = null),
                ),
              ],
            ),
          ),
  );
}

class _PurchaseDocumentSheet extends StatefulWidget {
  const _PurchaseDocumentSheet({
    required this.repository,
    required this.kind,
    this.document,
  });

  final ScmRepository repository;
  final ScmDocumentKind kind;
  final ScmDocumentDetail? document;

  @override
  State<_PurchaseDocumentSheet> createState() => _PurchaseDocumentSheetState();
}

class _PurchaseDocumentSheetState extends State<_PurchaseDocumentSheet> {
  final _form = GlobalKey<FormState>();
  final _linesKey = GlobalKey<ScmDocumentLinesCardState>();
  final _notes = TextEditingController();
  final _supplierName = TextEditingController();
  final _invoiceNo = TextEditingController();
  final _transportCost = TextEditingController(text: '0');
  final _picker = ImagePicker();
  final List<ScmLineDraft> _lines = [];
  ScmOptions? _options;
  // Null until a purchase order's currencies arrive; never loaded for cash.
  CurrencyCatalog? _currencies;
  // The order's currency: the draft's own, or the company default once known.
  String? _currencyId;
  // Why a list is missing; stays with its retry while the form is filled in.
  String? _loadError;
  // Null until the chosen warehouse's categories arrive.
  List<ExpenseReference>? _categories;
  int _categoryRequest = 0;
  String _warehouseId = '',
      _supplierId = '',
      _receiverId = '',
      _categoryId = '';
  DateTime _date = DateTime.now();
  DateTime? _deliveryDate;
  List<XFile> _images = const [];
  bool _saving = false;
  String? _error;

  bool get _cash => widget.kind == ScmDocumentKind.cashPurchases;

  ExactDecimal get _total {
    var total = ExactDecimal.zero;
    for (final line in _lines) {
      total = total + line.lineTotal;
    }
    return total +
        (ExactDecimal.tryParse(_transportCost.text) ?? ExactDecimal.zero);
  }

  /// Whether every list the document needs has arrived, so it can be saved.
  bool get _ready => _options != null && (_cash || _currencies != null);

  /// The unit beside the totals: cash is paid from custody in the company's
  /// currency, an order is in the one chosen on the form.
  String _currencyLabel(BuildContext context) => _cash
      ? CompanyCurrencyScope.labelOf(context)
      : _currencies?.find(_currencyId)?.code ?? widget.document?.currency ?? '';

  /// Fills the form from the draft being edited, then loads its lists.
  @override
  void initState() {
    super.initState();
    final document = widget.document;
    if (document != null) {
      _warehouseId = document.warehouse.id;
      _supplierId = document.supplier?.id ?? '';
      _receiverId = document.receiver?.id ?? '';
      _date = DateTime.parse(document.date);
      _deliveryDate = document.deliveryDate == null
          ? null
          : DateTime.parse(document.deliveryDate!);
      _currencyId = document.currencyId;
      _transportCost.text = document.transportCost ?? '0';
      _notes.text = document.notes ?? '';
      _lines.addAll(document.lines.map(_draftFromLine));
    }
    _loadLists();
  }

  /// Loads the form's lists together; a retry clears the earlier error and
  /// keeps everything already entered.
  Future<void> _loadLists() async {
    setState(() {
      _loadError = null;
      _error = null;
    });
    try {
      await Future.wait([_loadOptions(), if (!_cash) _loadCurrencies()]);
    } catch (error) {
      if (mounted) setState(() => _loadError = error.toString());
    }
  }

  /// Loads the warehouses, suppliers, members and materials.
  Future<void> _loadOptions() async {
    final options = await widget.repository.options();
    if (mounted) setState(() => _options = options);
  }

  /// Loads the currencies and starts a new order on the company's default,
  /// without replacing a currency the draft or the user already chose.
  Future<void> _loadCurrencies() async {
    final currencies = await widget.repository.currencies.catalog();
    if (!mounted) return;
    setState(() {
      _currencies = currencies;
      _currencyId ??= currencies.defaultCurrency?.id;
    });
  }

  // A cash invoice goes to a cost centre's warehouse only.
  List<ScmWarehouseOption> get _warehouseChoices {
    final warehouses = _options?.warehouses ?? const <ScmWarehouseOption>[];
    if (!_cash) return warehouses;
    return warehouses.where((item) => item.costCenterId != null).toList();
  }

  // The chosen warehouse's cost centre decides a cash invoice's categories.
  void _selectWarehouse(String? warehouseId) {
    setState(() => _warehouseId = warehouseId ?? '');
    if (_cash) _loadCategories();
  }

  // Loads what the centre offers and drops a reply for an earlier warehouse.
  Future<void> _loadCategories() async {
    final request = ++_categoryRequest;
    setState(() {
      _categoryId = '';
      _categories = null;
      _error = null;
    });
    final centerId = _warehouseChoices
        .where((item) => item.id == _warehouseId)
        .firstOrNull
        ?.costCenterId;
    if (centerId == null) return;
    try {
      final categories = await widget.repository.cashPurchaseCategories(
        centerId,
      );
      if (!mounted || request != _categoryRequest) return;
      setState(() => _categories = categories);
    } catch (error) {
      if (!mounted || request != _categoryRequest) return;
      setState(() {
        _categories = const [];
        _error = error.toString();
      });
    }
  }

  // Says why there is nothing to choose yet, or that the list is ready.
  String get _categoryPlaceholder {
    if (_warehouseId.isEmpty) return 'اختر المخزن أولًا';
    final categories = _categories;
    if (categories == null) return 'جارٍ تحميل البنود…';
    return categories.isEmpty ? 'لا توجد بنود متاحة لهذا المركز' : 'اختر…';
  }

  /// Releases the text controllers, including those of unsaved lines.
  @override
  void dispose() {
    _notes.dispose();
    _supplierName.dispose();
    _invoiceNo.dispose();
    _transportCost.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  Future<void> _pickImages() async {
    final picked = await _picker.pickMultiImage(
      imageQuality: 85,
      maxWidth: 2400,
      maxHeight: 2400,
      limit: 5,
    );
    if (!mounted || picked.isEmpty) return;
    setState(() => _images = picked.take(5).toList(growable: false));
  }

  // Validate the invoice before serializing prices or uploading attachments.
  Future<void> _save() async {
    if (_linesKey.currentState?.hasOpenDraft == true) {
      setState(() => _error = 'احفظ أو ألغِ البند المفتوح أولًا');
      return;
    }
    if (_lines.isEmpty) {
      setState(() => _error = 'أضف بندًا واحدًا على الأقل');
      return;
    }
    if (!_form.currentState!.validate()) return;
    if (_cash) {
      final problem = cashPurchasePriceError(
        _lines.map((line) => line.unitPrice.text),
      );
      if (problem != null) {
        setState(() => _error = problem);
        return;
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final lines = [
      for (final line in _lines)
        {
          if (!_cash) 'id': line.id,
          'materialId': line.materialId,
          'unitId': line.unitId,
          'quantity': ExactDecimal.parse(line.quantity.text).toString(),
          'unitPrice': ExactDecimal.parse(line.unitPrice.text).toString(),
          if (!_cash) 'requestLineId': line.requestLineId,
          if (!_cash) 'materialQuotationLineId': line.materialQuotationLineId,
          if (line.notes.text.trim().isNotEmpty)
            'notes': line.notes.text.trim(),
        },
    ];
    try {
      if (_cash) {
        await widget.repository.createCashPurchase(
          warehouseId: _warehouseId,
          date: _date.toIso8601String().substring(0, 10),
          categoryId: _categoryId,
          supplierId: _supplierId.isEmpty ? null : _supplierId,
          supplierName: _supplierId.isEmpty ? _supplierName.text : null,
          invoiceNo: _invoiceNo.text,
          transportCost: _transportCost.text,
          notes: _notes.text,
          lines: lines,
          imagePaths: _images.map((item) => item.path).toList(growable: false),
        );
      } else if (widget.document == null) {
        await widget.repository.createOrder(
          warehouseId: _warehouseId,
          date: _date.toIso8601String().substring(0, 10),
          supplierId: _supplierId.isEmpty ? null : _supplierId,
          receiverId: _receiverId.isEmpty ? null : _receiverId,
          deliveryDate: _deliveryDate?.toIso8601String().substring(0, 10),
          currencyId: _currencyId!,
          transportCost: _transportCost.text,
          notes: _notes.text,
          lines: lines,
        );
      } else {
        await widget.repository.updateOrder(
          id: widget.document!.id,
          version: widget.document!.version,
          warehouseId: _warehouseId,
          date: _date.toIso8601String().substring(0, 10),
          supplierId: _supplierId.isEmpty ? null : _supplierId,
          receiverId: _receiverId.isEmpty ? null : _receiverId,
          deliveryDate: _deliveryDate?.toIso8601String().substring(0, 10),
          currencyId: _currencyId!,
          transportCost: _transportCost.text,
          notes: _notes.text,
          lines: lines,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
      // The centre's categories changed after the form opened: offer the
      // current ones and keep the refusal on screen. Nothing is resent.
      if (_cash &&
          error is ApiError &&
          error.code == 'EXPENSE_CATEGORY_NOT_AVAILABLE') {
        final refusal = _error;
        await _loadCategories();
        if (mounted) setState(() => _error ??= refusal);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Shows the fields of a cash invoice or of a purchase order. A failed list
  /// keeps the entries on screen and saving waits for a successful retry.
  @override
  Widget build(BuildContext context) => AppSheetScaffold(
    title: _cash
        ? 'فاتورة شراء نقدي جديدة'
        : widget.document == null
        ? 'أمر شراء جديد'
        : 'تعديل أمر الشراء',
    closeEnabled: !_saving,
    footer: AppSheetActions(
      primaryLabel: _cash
          ? 'حفظ الفاتورة'
          : widget.document == null
          ? 'حفظ الأمر'
          : 'حفظ التعديلات',
      busy: _saving,
      onPrimary: _ready ? _save : null,
      secondaryLabel: 'إلغاء',
      onSecondary: () => Navigator.pop(context),
    ),
    child: _options == null && _loadError == null
        ? const Center(child: MonetizerLoader())
        : Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_loadError ?? _error case final message?)
                  MessagePanel(message: message, onRetry: _loadLists),
                ScmDocumentMasterCard(
                  title: _cash ? 'بيانات الفاتورة' : 'بيانات أمر الشراء',
                  total: _total.money(),
                  currency: _currencyLabel(context),
                  children: [
                    AppSelect<String>(
                      label: 'المخزن *',
                      value: _warehouseId.isEmpty ? null : _warehouseId,
                      options: [
                        for (final item in _warehouseChoices)
                          AppSelectOption(value: item.id, label: item.name),
                      ],
                      validator: (value) =>
                          value == null ? 'اختر المخزن' : null,
                      onChanged: _selectWarehouse,
                    ),
                    const SizedBox(height: 12),
                    _DateField(
                      label: 'التاريخ',
                      value: _date,
                      onChanged: (value) => setState(() => _date = value),
                    ),
                    const SizedBox(height: 12),
                    AppSelect<String>(
                      label: 'المورد',
                      value: _supplierId.isEmpty ? null : _supplierId,
                      options: [
                        for (final item in _options?.suppliers ?? const [])
                          AppSelectOption(value: item.id, label: item.name),
                      ],
                      onChanged: (value) =>
                          setState(() => _supplierId = value ?? ''),
                    ),
                    if (_cash && _supplierId.isEmpty) ...[
                      const SizedBox(height: 12),
                      AppTextField(
                        label: 'اسم مورد غير مسجل',
                        controller: _supplierName,
                      ),
                    ],
                    if (_cash) ...[
                      const SizedBox(height: 12),
                      AppSelect<String>(
                        label: 'بند الصرف *',
                        value: _categoryId.isEmpty ? null : _categoryId,
                        placeholder: _categoryPlaceholder,
                        enabled: _categories?.isNotEmpty ?? false,
                        options: [
                          for (final item
                              in _categories ?? const <ExpenseReference>[])
                            AppSelectOption(
                              value: item.id,
                              label: item.name,
                              subtitle: item.code.isEmpty ? null : item.code,
                            ),
                        ],
                        validator: (value) =>
                            value == null ? 'اختر بند الصرف' : null,
                        onChanged: (value) =>
                            setState(() => _categoryId = value ?? ''),
                      ),
                      const SizedBox(height: 12),
                      AppTextField(
                        label: 'رقم الفاتورة',
                        controller: _invoiceNo,
                      ),
                    ] else ...[
                      const SizedBox(height: 12),
                      AppSelect<String>(
                        label: 'المستلم',
                        value: _receiverId.isEmpty ? null : _receiverId,
                        options: [
                          for (final item in _options?.members ?? const [])
                            AppSelectOption(value: item.id, label: item.name),
                        ],
                        onChanged: (value) =>
                            setState(() => _receiverId = value ?? ''),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _DateField(
                              label: 'تاريخ التوريد',
                              value: _deliveryDate,
                              onChanged: (value) =>
                                  setState(() => _deliveryDate = value),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: AppSelect<String>(
                              label: 'العملة *',
                              value: _currencyId,
                              enabled: _currencies != null,
                              options: [
                                for (final currency
                                    in _currencies?.choicesFor(_currencyId) ??
                                        const <CurrencyOption>[])
                                  AppSelectOption(
                                    value: currency.id,
                                    label: currency.code,
                                    subtitle: currency.nameAr,
                                  ),
                              ],
                              validator: (value) =>
                                  value == null ? 'اختر العملة' : null,
                              onChanged: (value) =>
                                  setState(() => _currencyId = value),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    AppTextField(
                      label: 'مصاريف النقل',
                      controller: _transportCost,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) => setState(() {}),
                      validator: (value) {
                        final amount = ExactDecimal.tryParse(value ?? '');
                        return amount == null ||
                                amount.compareTo(ExactDecimal.zero) < 0
                            ? 'قيمة غير صحيحة'
                            : null;
                      },
                    ),
                    if (_cash) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _pickImages,
                        icon: const Icon(LucideIcons.images, size: 17),
                        label: Text(
                          _images.isEmpty
                              ? 'إرفاق صور الفاتورة'
                              : '${_images.length} صور مرفقة',
                        ),
                      ),
                      if (_images.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            _images.map((item) => item.name).join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: context.tokens.muted,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                    const SizedBox(height: 12),
                    AppTextField(
                      label: 'ملاحظات',
                      controller: _notes,
                      minLines: 2,
                      maxLines: 4,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ScmDocumentLinesCard(
                  key: _linesKey,
                  lines: _lines,
                  materials: _options?.materials ?? const [],
                  priced: true,
                  currency: _currencyLabel(context),
                  onChanged: () => setState(() => _error = null),
                ),
              ],
            ),
          ),
  );
}

class _ReceiptEditSheet extends StatefulWidget {
  const _ReceiptEditSheet({required this.repository, required this.document});

  final ScmRepository repository;
  final ScmDocumentDetail document;

  @override
  State<_ReceiptEditSheet> createState() => _ReceiptEditSheetState();
}

class _ReceiptEditSheetState extends State<_ReceiptEditSheet> {
  final _form = GlobalKey<FormState>();
  final _supplierDeliveryNo = TextEditingController();
  final _notes = TextEditingController();
  late DateTime _date;
  late final List<ScmLineDraft> _lines;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _date = DateTime.parse(widget.document.date);
    _supplierDeliveryNo.text = widget.document.supplierDeliveryNo ?? '';
    _notes.text = widget.document.notes ?? '';
    _lines = widget.document.lines
        .map(
          (line) => ScmLineDraft(
            id: line.id,
            materialId: line.material.id,
            unitId: line.unitRef.id,
            quantity: line.receivedQuantity ?? '',
            notes: line.notes ?? '',
          ),
        )
        .toList();
  }

  @override
  void dispose() {
    _supplierDeliveryNo.dispose();
    _notes.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.updateReceipt(
        id: widget.document.id,
        version: widget.document.version,
        date: _date.toIso8601String().substring(0, 10),
        supplierDeliveryNo: _supplierDeliveryNo.text,
        notes: _notes.text,
        lines: [
          for (final line in _lines)
            {
              'lineId': line.id,
              'receivedQuantity': line.quantity.text.trim().isEmpty
                  ? null
                  : ExactDecimal.parse(line.quantity.text).toString(),
              if (line.notes.text.trim().isNotEmpty)
                'notes': line.notes.text.trim(),
            },
        ],
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppSheetScaffold(
    title: 'تعديل أمر الاستلام',
    closeEnabled: !_saving,
    footer: AppSheetActions(
      primaryLabel: 'حفظ التعديلات',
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
          if (_error != null) MessagePanel(message: _error!, onRetry: _save),
          _DateField(
            label: 'تاريخ الاستلام',
            value: _date,
            onChanged: (value) => setState(() => _date = value),
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: 'رقم إذن المورد',
            controller: _supplierDeliveryNo,
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: 'ملاحظات',
            controller: _notes,
            minLines: 2,
            maxLines: 4,
          ),
          const SizedBox(height: 16),
          Text(
            'الكميات المستلمة',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          for (final (index, source) in widget.document.lines.indexed) ...[
            Text(
              '${source.description} · المطلوب ${source.quantity ?? '—'} ${source.unit}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            AppTextField(
              label: 'المستلم (${source.unit})',
              controller: _lines[index].quantity,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) return null;
                final quantity = ExactDecimal.tryParse(value);
                return quantity == null ||
                        quantity.compareTo(ExactDecimal.zero) < 0
                    ? 'كمية غير صحيحة'
                    : null;
              },
            ),
            const SizedBox(height: 8),
            AppTextField(
              label: 'ملاحظات البند',
              controller: _lines[index].notes,
            ),
            const SizedBox(height: 14),
          ],
        ],
      ),
    ),
  );
}

class _ScmFlowHint extends StatelessWidget {
  const _ScmFlowHint({required this.kind});
  final ScmDocumentKind kind;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: context.tokens.wash,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: context.tokens.line),
    ),
    child: Row(
      children: [
        Icon(LucideIcons.info, size: 18, color: context.tokens.brandStrong),
        const SizedBox(width: 8),
        const Expanded(
          child: Text(
            'أوامر الاستلام تُنشأ تلقائيًا بعد اعتماد أمر الشراء، ثم يسجل أمين المخزن الكميات المستلمة.',
            style: TextStyle(fontSize: 12.5, height: 1.5),
          ),
        ),
      ],
    ),
  );
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) => AppDateField(
    label: label,
    value: value == null
        ? ''
        : '${value!.year}-${value!.month.toString().padLeft(2, '0')}-${value!.day.toString().padLeft(2, '0')}',
    firstDate: DateTime(2020),
    lastDate: DateTime(2100),
    onChanged: (iso) => onChanged(DateTime.parse(iso)),
  );
}

class ScmStockScreen extends StatefulWidget {
  const ScmStockScreen({super.key, required this.repository});
  final ScmRepository repository;

  @override
  State<ScmStockScreen> createState() => _ScmStockScreenState();
}

class _ScmStockScreenState extends State<ScmStockScreen> {
  List<ScmStockBalance>? _items;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await widget.repository.stock();
      if (mounted) setState(() => _items = items);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) => AppScreen(
    title: 'أرصدة المخازن',
    subtitle: '${_items?.length ?? 0} رصيد',
    onRefresh: _load,
    body: [
      const AppNotice(
        icon: LucideIcons.refreshCw,
        tone: AppTone.brand,
        message:
            'الرصيد يتحدث تلقائيًا من أوامر الاستلام المعتمدة وفواتير الشراء النقدي؛ لذلك لا يُضاف رصيد يدويًا.',
      ),
      const SizedBox(height: 14),
      if (_error != null)
        AppErrorPanel(error: _error, onRetry: _load)
      else if (_items == null)
        const AppSkeletonList(rows: 3)
      else if (_items!.isEmpty)
        const AppEmptyState(
          icon: LucideIcons.boxes,
          title: 'لا توجد أرصدة مخزون',
        )
      else
        for (final item in _items!) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: context.tokens.line),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.material.name,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        item.warehouse.name,
                        style: TextStyle(
                          color: context.tokens.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${item.quantity} ${item.unit.name}',
                  style: TextStyle(
                    color: context.tokens.brandStrong,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      const SizedBox(height: 24),
    ],
  );
}

class ScmDirectoryScreen extends StatefulWidget {
  const ScmDirectoryScreen({
    super.key,
    required this.repository,
    required this.kind,
    this.canAdd = false,
  });
  final ScmRepository repository;
  final ScmDirectoryKind kind;

  /// Shows the add button; the server checks the permission again.
  final bool canAdd;

  @override
  State<ScmDirectoryScreen> createState() => _ScmDirectoryScreenState();
}

class _ScmDirectoryScreenState extends State<ScmDirectoryScreen> {
  List<ScmDirectoryEntry>? _items;
  String? _error;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await widget.repository.directory(widget.kind);
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  /// Opens the form of this directory and reloads the list once it is saved.
  Future<void> _add() async {
    if (_opening) return;
    _opening = true;
    try {
      final warehouses = widget.kind == ScmDirectoryKind.warehouses;
      final saved = warehouses ? await _addWarehouse() : await _addSupplier();
      if (saved != true || !mounted) return;
      showAppToast(
        context,
        warehouses ? 'تمت إضافة المخزن' : 'تمت إضافة المورد',
      );
      await _load();
    } catch (error) {
      if (mounted) showAppErrorToast(context, error);
    } finally {
      _opening = false;
    }
  }

  /// Asks for the supplier's details.
  Future<bool?> _addSupplier() => showAppSheet<bool>(
    context,
    tall: true,
    dismissible: false,
    builder: (_) => SupplierSheet(repository: widget.repository),
  );

  /// Offers only the centres still without a warehouse, stopped ones counted.
  Future<bool?> _addWarehouse() async {
    final centers = await widget.repository.costCenters();
    final options = await widget.repository.options();
    final existing = await widget.repository.directory(
      ScmDirectoryKind.warehouses,
    );
    if (!mounted) return null;
    final served = {for (final warehouse in existing) warehouse.costCenterId};
    final free = centers
        .where((center) => !served.contains(center.id))
        .toList(growable: false);
    if (free.isEmpty) {
      showAppToast(
        context,
        'لكل مراكز التكلفة النشطة مخازن بالفعل',
        tone: AppTone.warning,
      );
      return null;
    }
    return showAppSheet<bool>(
      context,
      tall: true,
      dismissible: false,
      builder: (_) => WarehouseSheet(
        repository: widget.repository,
        costCenters: free,
        members: options.members,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final warehouses = widget.kind == ScmDirectoryKind.warehouses;
    final title = warehouses ? 'المخازن' : 'الموردون';
    return AppScreen(
      title: title,
      subtitle: '${_items?.length ?? 0} سجل',
      actions: [
        if (widget.canAdd)
          AppAddButton(
            label: warehouses ? 'مخزن جديد' : 'مورد جديد',
            onPressed: _add,
          ),
      ],
      onRefresh: _load,
      body: [
        if (_error != null)
          AppErrorPanel(error: _error, onRetry: _load)
        else if (_items == null)
          const AppSkeletonList(rows: 3)
        else if (_items!.isEmpty)
          AppEmptyState(
            icon: warehouses ? LucideIcons.warehouse : LucideIcons.truck,
            title: 'لا توجد بيانات $title',
          )
        else
          for (final item in _items!) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: context.tokens.line),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: context.tokens.wash,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      warehouses ? LucideIcons.warehouse : LucideIcons.truck,
                      color: context.tokens.brandStrong,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          [
                            if (item.code.isNotEmpty) item.code,
                            if (item.subtitle != null) item.subtitle!,
                          ].join(' · '),
                          style: TextStyle(
                            color: context.tokens.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!item.active) const AppTag('متوقف', tone: AppTone.danger),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        const SizedBox(height: 24),
      ],
    );
  }
}

ScmLineDraft _draftFromLine(ScmDocumentLine line) => ScmLineDraft(
  id: line.id,
  requestLineId: line.requestLineId,
  materialQuotationLineId: line.materialQuotationLineId,
  materialId: line.material.id,
  unitId: line.unitRef.id,
  quantity: line.quantity ?? '',
  unitPrice: line.unitPrice ?? '',
  notes: line.notes ?? '',
);
