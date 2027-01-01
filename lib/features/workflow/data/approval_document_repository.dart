import '../../../core/format/app_value.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../../custody/domain/custody_models.dart' show shortDate;
import '../domain/approval_document.dart';

typedef _Json = Map<String, dynamic>;
typedef _Fact = ({String label, String value});

/// Reads the documents decided from «طلبات الموافقة» through the same
/// endpoints as the web, and words them for the approver.
class ApprovalDocumentRepository {
  const ApprovalDocumentRepository(this._client);

  final ApiClient _client;

  /// Loads one document with all its items, or throws: a document is never
  /// returned half read. [subject] is the inbox's description of it, and
  /// [readsTreasuries] says whether the reader may see treasury names.
  Future<ApprovalDocument> document(
    ApprovalDocumentType type,
    String id, {
    String? subject,
    bool readsTreasuries = false,
  }) => switch (type) {
    ApprovalDocumentType.supplierInvoice => _supplierInvoice(id),
    ApprovalDocumentType.supplierPayment => _supplierPayment(
      id,
      readsTreasuries,
    ),
    ApprovalDocumentType.internalSupplyInvoice => _supplyInvoice(id),
    ApprovalDocumentType.internalSupplyPayment => _supplyPayment(
      id,
      readsTreasuries,
    ),
    ApprovalDocumentType.stockCount => _stockCount(id),
    ApprovalDocumentType.variationOrder => _variationOrder(id, subject),
  };

  /// A supplier's invoice with the billed quantities and prices.
  Future<ApprovalDocument> _supplierInvoice(String id) async {
    final invoice = await _get('/scm/supplier-invoices/$id');
    return ApprovalDocument(
      number: _text(invoice['documentNo']),
      status: _text(invoice['status']),
      partyLabel: 'المورد',
      party: _name(invoice['supplier']),
      amount: _money(invoice['totalAmount']),
      amountsHidden: invoice['totalAmount'] == null,
      currencyCode: invoice['currencyCode']?.toString(),
      facts: [
        (
          label: 'رقم فاتورة المورد',
          value: _text(invoice['supplierInvoiceNo']),
        ),
        (label: 'تاريخ الفاتورة', value: _date(invoice['dateTrx'])),
        (label: 'تاريخ الاستحقاق', value: _date(invoice['dueDate'])),
        (label: 'مركز التكلفة', value: _name(invoice['costCenter'])),
        (label: 'المخزن', value: _name(invoice['warehouse'])),
      ],
      linesTitle: 'البنود',
      lines: _pricedLines(invoice),
      totals: _supplierInvoiceTotals(invoice),
      notes: invoice['notes']?.toString(),
    );
  }

  /// A payment beside the supplier invoice it settles.
  Future<ApprovalDocument> _supplierPayment(
    String id,
    bool readsTreasuries,
  ) async {
    final payment = await _get('/scm/supplier-invoice-payments/$id');
    final invoice = await _get(
      '/scm/supplier-invoices/${payment['invoiceId']}',
    );
    return _payment(
      payment: payment,
      invoice: invoice,
      partyLabel: 'المورد',
      party: _name(invoice['supplier']),
      treasury: await _treasuryName(payment['treasuryId'], readsTreasuries),
      totals: _supplierInvoiceTotals(invoice),
    );
  }

  /// An internal supply invoice, from the company's warehouse to a project's.
  Future<ApprovalDocument> _supplyInvoice(String id) async {
    final invoice = await _get('/scm/internal-supply-invoices/$id');
    return ApprovalDocument(
      number: _text(invoice['documentNo']),
      status: _text(invoice['status']),
      partyLabel: 'المشروع',
      party: _name(invoice['project']),
      amount: _money(invoice['totalAmount']),
      amountsHidden: invoice['totalAmount'] == null,
      currencyCode: invoice['currencyCode']?.toString(),
      facts: [
        (label: 'من مخزن', value: _name(invoice['sourceWarehouse'])),
        (label: 'إلى مخزن', value: _name(invoice['projectWarehouse'])),
        (label: 'تاريخ الفاتورة', value: _date(invoice['dateTrx'])),
        (label: 'مقدم الطلب', value: _name(invoice['submittedBy'])),
      ],
      linesTitle: 'البنود',
      lines: _pricedLines(invoice),
      totals: _totalOnly(invoice),
      notes: invoice['notes']?.toString(),
    );
  }

  /// A payment beside its internal supply invoice, and what the project can afford.
  Future<ApprovalDocument> _supplyPayment(
    String id,
    bool readsTreasuries,
  ) async {
    final payment = await _get('/scm/internal-supply-payments/$id');
    final invoice = await _get(
      '/scm/internal-supply-invoices/${payment['invoiceId']}',
    );
    final limit = _map(invoice['paymentLimit']);
    return _payment(
      payment: payment,
      invoice: invoice,
      partyLabel: 'المشروع',
      party: _name(invoice['project']),
      treasury: await _treasuryName(payment['treasuryId'], readsTreasuries),
      totals: _totalOnly(invoice),
      extraFacts: [
        (
          label: 'المتاح من وارد المشروع',
          value: _money(limit['availableAmount']) ?? '',
        ),
      ],
    );
  }

  /// Leads with the amount asked for, then what the invoice still owes. The
  /// invoice's items follow, so nobody pays without seeing what for.
  ApprovalDocument _payment({
    required _Json payment,
    required _Json invoice,
    required String partyLabel,
    required String party,
    required String treasury,
    required List<_Fact> totals,
    List<_Fact> extraFacts = const [],
  }) => ApprovalDocument(
    number: _text(payment['documentNo']),
    status: _text(payment['status']),
    partyLabel: partyLabel,
    party: party,
    amountLabel: 'مبلغ السداد',
    amount: _money(payment['amount']),
    amountsHidden: payment['amount'] == null,
    currencyCode: invoice['currencyCode']?.toString(),
    facts: [
      (label: 'الخزنة', value: treasury),
      (label: 'تاريخ السداد', value: _date(payment['paymentDate'])),
      (label: 'الفاتورة', value: _text(invoice['documentNo'])),
      (
        label: 'المتبقي من الفاتورة',
        value: _money(invoice['outstandingAmount']) ?? '',
      ),
      (label: 'المسدد من الفاتورة', value: _money(invoice['paidAmount']) ?? ''),
      (
        label: 'إجمالي السداد المعلق',
        value: _money(invoice['pendingAmount']) ?? '',
      ),
      ...extraFacts,
    ],
    linesTitle: 'بنود الفاتورة',
    lines: _pricedLines(invoice),
    totals: totals,
    notes: payment['notes']?.toString(),
  );

  /// A stock count: each material's counted quantity against the books, the
  /// differences first because they are what approval posts.
  Future<ApprovalDocument> _stockCount(String id) async {
    final detail = await _get('/scm/stock-counts/$id');
    final count = _map(detail['count']);
    // The count carries ids only; the warehouse's balances name them.
    final balances = _maps(
      requireList(
        await _client.get('/scm/stock?warehouseId=${count['warehouseId']}'),
      ),
    );
    final balanceByMaterial = {
      for (final balance in balances)
        _map(balance['material'])['id']?.toString(): balance,
    };
    final countedLines = _maps(detail['lines']);
    bool differs(_Json line) =>
        _sign(line['difference']) != ApprovalLineSign.none;
    final changedLines = countedLines.where(differs).toList();
    final matchingLines = countedLines.where((line) => !differs(line));
    return ApprovalDocument(
      number: _text(count['documentNo']),
      status: _text(count['status']),
      partyLabel: 'المخزن',
      party: balances.isEmpty ? '—' : _name(balances.first['warehouse']),
      facts: [
        (label: 'تاريخ الجرد', value: _date(count['dateTrx'])),
        (
          label: 'خامات بها فرق',
          value: '${changedLines.length} من ${countedLines.length}',
        ),
      ],
      linesTitle: 'الخامات',
      lines: [
        for (final line in changedLines.followedBy(matchingLines))
          _countLine(line, balanceByMaterial[line['materialId']?.toString()]),
      ],
    );
  }

  /// The signed difference, over the book and counted quantities behind it.
  ApprovalDocumentLine _countLine(_Json line, _Json? balance) {
    final sign = _sign(line['difference']);
    final difference = _quantity(line['difference']);
    return ApprovalDocumentLine(
      title: balance == null
          ? 'خامة غير متاحة في رصيد المخزن'
          : _name(balance['material']),
      figure: sign == ApprovalLineSign.surplus ? '+$difference' : difference,
      figureUnit: balance == null ? null : _name(balance['baseUnit']),
      caption:
          'الدفتري ${_quantity(line['bookQuantity'])} · '
          'الفعلي ${_quantity(line['actualQuantity'])}',
      sign: sign,
    );
  }

  /// A change to a client contract, with the contract's value before it.
  Future<ApprovalDocument> _variationOrder(String id, String? subject) async {
    final order = await _get('/variation-orders/$id');
    final contract = await _get(
      '/client-contracts/${order['contractId']}/variation-orders',
    );
    return ApprovalDocument(
      number: _text(order['number']),
      status: _text(order['status']),
      partyLabel: 'سبب التغيير',
      party: _text(order['reason']),
      amount: _money(order['totalAmount']),
      amountsHidden: order['totalAmount'] == null,
      facts: [
        (label: 'الموضوع', value: subject ?? ''),
        (label: 'عرض السعر', value: _text(order['quotationReference'])),
        (label: 'أصل العقد', value: _money(contract['originalValue']) ?? ''),
        (
          label: 'قيمة العقد الحالية',
          value: _money(contract['currentTotal']) ?? '',
        ),
        (label: 'مقدم الطلب', value: _text(order['submittedByName'])),
        (label: 'تاريخ الإرسال', value: _date(order['submittedAt'])),
      ],
      linesTitle: 'البنود',
      lines: [for (final item in _maps(order['items'])) _variationLine(item)],
      totals: _totalOnly(order),
    );
  }

  /// The sale amount, and either the cost behind it or that it is a lump sum.
  ApprovalDocumentLine _variationLine(_Json item) {
    final isDryCost = item['pricingMethod'] == 'DRY_COST';
    final pricing = isDryCost
        ? '${_quantity(item['quantity'])} ${_text(item['unitName'])}'
              ' × ${_unitPrice(item['unitCost'])} تكلفة'
        : 'مبلغ شامل';
    return ApprovalDocumentLine(
      title: _text(item['description']),
      figure: _money(item['saleAmount']) ?? '—',
      caption: [_text(item['workGroupName']), pricing].join(' · '),
    );
  }

  /// Invoice items: the total over «quantity unit × price», or the quantity
  /// alone when the server withheld the prices.
  List<ApprovalDocumentLine> _pricedLines(_Json invoice) => [
    for (final line in _maps(invoice['lines'])) _pricedLine(line),
  ];

  /// Words one invoice item.
  ApprovalDocumentLine _pricedLine(_Json line) {
    final quantity = _quantity(line['quantity']);
    final unit = _name(line['unit']);
    final lineTotal = _money(line['lineTotal']);
    final notes = _text(line['notes']);
    if (lineTotal == null) {
      return ApprovalDocumentLine(
        title: _name(line['material']),
        figure: quantity,
        figureUnit: unit,
        caption: notes,
      );
    }
    return ApprovalDocumentLine(
      title: _name(line['material']),
      figure: lineTotal,
      caption: [
        '$quantity $unit × ${_unitPrice(line['unitPrice'])}',
        if (notes.isNotEmpty) notes,
      ].join(' · '),
    );
  }

  /// The supplier's transport cost, when charged, over the invoice total.
  List<_Fact> _supplierInvoiceTotals(_Json invoice) {
    final transportCost = invoice['transportCost']?.toString();
    final chargesTransport = (num.tryParse(transportCost ?? '') ?? 0) != 0;
    return [
      if (chargesTransport)
        (label: 'مصاريف النقل', value: formatMoney(transportCost!)),
      ..._totalOnly(invoice),
    ];
  }

  /// The document's total, or nothing when it is hidden from the reader.
  List<_Fact> _totalOnly(_Json document) {
    final total = _money(document['totalAmount']);
    return [if (total != null) (label: 'الإجمالي', value: total)];
  }

  /// The paying treasury's name. Someone who may not read treasuries is told
  /// so instead of seeing the fact disappear.
  Future<String> _treasuryName(Object? treasuryId, bool readsTreasuries) async {
    if (!readsTreasuries) return 'غير متاحة لصلاحياتك';
    final treasuries = _maps(requireList(await _client.get('/treasuries')));
    final treasury = treasuries
        .where((item) => item['id']?.toString() == treasuryId?.toString())
        .firstOrNull;
    return treasury == null ? '—' : _text(treasury['name']);
  }

  /// Reads one JSON object of the active company.
  Future<_Json> _get(String path) async => requireMap(await _client.get(path));
}

/// A nested object, empty when the server sent none.
_Json _map(Object? value) => value is Map ? _Json.from(value) : const {};

/// The objects of a list, empty when the server sent none.
List<_Json> _maps(Object? value) => [
  for (final item in value is List ? value : const [])
    if (item is Map) _Json.from(item),
];

/// Plain text, empty when missing so that its fact is left out.
String _text(Object? value) => value?.toString() ?? '';

/// The name of a referenced record, empty when there is none.
String _name(Object? value) => _text(_map(value)['name']);

/// A date for reading, empty when missing.
String _date(Object? value) => value == null ? '' : shortDate(value.toString());

/// A formatted amount, or null when the server withheld it.
String? _money(Object? value) =>
    value == null ? null : formatMoney(value.toString());

/// A quantity without its storage zeros, or a dash when missing.
String _quantity(Object? value) =>
    value == null ? '—' : formatQuantity(value.toString());

/// A unit price with every digit that counts, or a dash when missing.
String _unitPrice(Object? value) =>
    value == null ? '—' : formatUnitPrice(value.toString());

/// Whether a counted difference adds to the stock, takes from it or neither.
ApprovalLineSign _sign(Object? difference) {
  final value = num.tryParse(difference?.toString() ?? '') ?? 0;
  if (value == 0) return ApprovalLineSign.none;
  return value > 0 ? ApprovalLineSign.surplus : ApprovalLineSign.shortage;
}
