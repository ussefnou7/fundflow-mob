/// The documents that have no screen of their own on mobile: they are read in
/// full, and decided, from «طلبات الموافقة».
enum ApprovalDocumentType {
  supplierInvoice('SUPPLIER_INVOICE', 'فاتورة مورد'),
  supplierPayment('SUPPLIER_INVOICE_PAYMENT', 'سداد فاتورة مورد'),
  internalSupplyInvoice('INTERNAL_SUPPLY_INVOICE', 'فاتورة توريد داخلي'),
  internalSupplyPayment('INTERNAL_SUPPLY_PAYMENT', 'سداد فاتورة توريد داخلي'),
  stockCount('STOCK_COUNT', 'جرد مخزن'),
  variationOrder('VARIATION_ORDER', 'أمر تغيير');

  const ApprovalDocumentType(this.code, this.title);

  /// The document type code the approval engine knows.
  final String code;

  /// One document of the type, as page title.
  final String title;

  /// The type behind an approval row, or null for any other document.
  static ApprovalDocumentType? fromCode(String code) =>
      values.where((type) => type.code == code).firstOrNull;

  /// Whether the server lets these permissions read the whole document. A
  /// payment is read with its invoice, so it needs what the invoice needs.
  bool canBeReadWith(Set<String> permissions) {
    const orderReaders = {
      'SCM_ORDERS_VIEW',
      'SCM_ORDERS_MANAGE',
      'SCM_ORDERS_APPROVE',
    };
    const supplierPayers = {'TREASURY_OPERATE', 'TREASURY_APPROVE'};
    const supplyReaders = {
      'SCM_INTERNAL_SUPPLY_VIEW',
      'SCM_INTERNAL_SUPPLY_MANAGE',
      'SCM_INTERNAL_SUPPLY_APPROVE',
    };
    final accepted = switch (this) {
      supplierInvoice => orderReaders,
      supplierPayment => {...orderReaders, ...supplierPayers},
      internalSupplyInvoice || internalSupplyPayment => supplyReaders,
      stockCount => const {'SCM_STOCK_VIEW'},
      variationOrder => const {'CLIENT_CONTRACT_VIEW'},
    };
    return accepted.any(permissions.contains);
  }
}

/// What a line's figure says beyond its size: a counted shortage or surplus.
enum ApprovalLineSign { none, surplus, shortage }

/// One item of a document, already worded for reading.
class ApprovalDocumentLine {
  const ApprovalDocumentLine({
    required this.title,
    required this.figure,
    this.figureUnit,
    this.caption,
    this.sign = ApprovalLineSign.none,
  });

  final String title, figure;
  final String? figureUnit, caption;
  final ApprovalLineSign sign;
}

/// A document as its approver reads it. Amounts are the server's own; the app
/// never adds them up.
class ApprovalDocument {
  const ApprovalDocument({
    required this.number,
    required this.status,
    required this.partyLabel,
    required this.party,
    required this.linesTitle,
    required this.facts,
    required this.lines,
    this.amountLabel = 'الإجمالي',
    this.amount,
    this.currencyCode,
    this.totals = const [],
    this.notes,
    this.amountsHidden = false,
  });

  final String number, status, partyLabel, party, linesTitle, amountLabel;

  /// The formatted value being decided; null when the document has none or
  /// the reader may not see it ([amountsHidden]).
  final String? amount, currencyCode, notes;
  final List<({String label, String value})> facts, totals;
  final List<ApprovalDocumentLine> lines;

  /// The server withheld the amounts from this reader.
  final bool amountsHidden;
}
