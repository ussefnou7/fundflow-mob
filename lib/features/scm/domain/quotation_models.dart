import '../../../core/format/exact_decimal.dart';
import 'scm_models.dart';

/// Reads a list of JSON objects with [read], skipping anything that is not an object.
List<T> _listOf<T>(dynamic value, T Function(Map<String, dynamic>) read) =>
    (value as List? ?? const [])
        .whereType<Map>()
        .map((item) => read(Map<String, dynamic>.from(item)))
        .toList(growable: false);

/// An approved estimate with a cost centre, which quotations can be recorded on.
class QuotableEstimate {
  /// Describes the estimate whose currency its quotations are recorded in.
  const QuotableEstimate({
    required this.id,
    required this.projectName,
    required this.costCenter,
    required this.currencyId,
    required this.currencyCode,
    required this.assignee,
  });

  /// Reads the estimate as `GET /scm/quotations/estimates` returns it.
  /// Only estimates asked for quotations («طلب عروض أسعار») are listed.
  factory QuotableEstimate.fromJson(Map<String, dynamic> json) =>
      QuotableEstimate(
        id: json['id']?.toString() ?? '',
        projectName: json['projectName']?.toString() ?? '—',
        costCenter: ScmRef.fromJson(json['costCenter']),
        currencyId: json['currencyId']?.toString(),
        currencyCode: json['currencyCode']?.toString() ?? '',
        assignee: ScmRef.fromJson(json['assignee']),
      );

  final String id, projectName;

  /// Sent with a new quotation; [currencyCode] is only its label.
  final String? currencyId;
  final String currencyCode;
  final ScmRef costCenter;

  /// The purchasing user named on the request for quotations.
  final ScmRef assignee;
}

/// The quotation approved on an item for one type.
class ApprovedQuotation {
  const ApprovedQuotation({
    required this.id,
    required this.documentNo,
    required this.party,
    required this.totalAmount,
  });

  /// Reads the approved quotation, or null when the item has none of this type.
  static ApprovedQuotation? fromJson(dynamic value) {
    if (value is! Map) return null;
    final json = Map<String, dynamic>.from(value);
    return ApprovedQuotation(
      id: json['id']?.toString() ?? '',
      documentNo: json['documentNo']?.toString() ?? '',
      party: ScmRef.fromJson(json['party']),
      totalAmount: json['totalAmount']?.toString() ?? '0',
    );
  }

  final String id, documentNo, totalAmount;
  final ScmRef party;
}

/// An estimate item with the estimate's figures and where its quotations stand.
class QuotationBoardItem {
  const QuotationBoardItem({
    required this.id,
    required this.sortOrder,
    required this.description,
    required this.unit,
    required this.materialQuotationCount,
    required this.contractorQuotationCount,
    this.quantity,
    this.unitCost,
    this.totalCost,
    this.approvedMaterialQuotation,
    this.approvedContractorQuotation,
  });

  /// Reads one board row as the server sends it.
  factory QuotationBoardItem.fromJson(Map<String, dynamic> json) =>
      QuotationBoardItem(
        id: json['id']?.toString() ?? '',
        sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
        description: json['description']?.toString() ?? '—',
        unit: ScmRef.fromJson(json['unit']),
        quantity: json['quantity']?.toString(),
        unitCost: json['unitCost']?.toString(),
        totalCost: json['totalCost']?.toString(),
        materialQuotationCount:
            (json['materialQuotationCount'] as num?)?.toInt() ?? 0,
        approvedMaterialQuotation: ApprovedQuotation.fromJson(
          json['approvedMaterialQuotation'],
        ),
        contractorQuotationCount:
            (json['contractorQuotationCount'] as num?)?.toInt() ?? 0,
        approvedContractorQuotation: ApprovedQuotation.fromJson(
          json['approvedContractorQuotation'],
        ),
      );

  final String id, description;
  final int sortOrder, materialQuotationCount, contractorQuotationCount;
  final ScmRef unit;

  /// The estimate's quantity, unit cost and the item's actual cost (التكلفة الفعلية); null while unknown.
  final String? quantity, unitCost, totalCost;
  final ApprovedQuotation? approvedMaterialQuotation,
      approvedContractorQuotation;
}

/// One estimate's items and the sum of their actual cost.
class QuotationBoard {
  const QuotationBoard({
    required this.estimate,
    required this.totalCost,
    required this.items,
  });

  /// Reads `GET /scm/quotations/estimates/{id}`.
  factory QuotationBoard.fromJson(Map<String, dynamic> json) => QuotationBoard(
    estimate: QuotableEstimate.fromJson(
      Map<String, dynamic>.from(json['estimate'] as Map? ?? const {}),
    ),
    totalCost: json['totalCost']?.toString() ?? '0',
    items: _listOf(json['items'], QuotationBoardItem.fromJson),
  );

  final QuotableEstimate estimate;
  final String totalCost;
  final List<QuotationBoardItem> items;
}

/// One line of a quotation of either type, in the shape the cards show.
class QuotationLine {
  const QuotationLine({
    required this.id,
    required this.title,
    required this.unit,
    required this.quantity,
    required this.price,
    required this.amount,
    this.materialId,
    this.notes,
  });

  /// A material quotation line: material, unit, quantity, unit price and line total.
  factory QuotationLine.fromMaterialJson(Map<String, dynamic> json) =>
      QuotationLine(
        id: json['id']?.toString() ?? '',
        title: ScmRef.fromJson(json['material']).name,
        materialId: ScmRef.fromJson(json['material']).id,
        unit: ScmRef.fromJson(json['unit']),
        quantity: json['quantity']?.toString() ?? '0',
        price: json['unitPrice']?.toString() ?? '0',
        amount: json['lineTotal']?.toString() ?? '0',
        notes: json['notes']?.toString(),
      );

  /// A contractor quotation line: description, unit, quantity, rate and amount.
  factory QuotationLine.fromContractorJson(Map<String, dynamic> json) =>
      QuotationLine(
        id: json['id']?.toString() ?? '',
        title: json['description']?.toString() ?? '—',
        unit: ScmRef.fromJson(json['unit']),
        quantity: json['quantity']?.toString() ?? '0',
        price: json['rate']?.toString() ?? '0',
        amount: json['amount']?.toString() ?? '0',
      );

  final String id, title, quantity, price, amount;
  final ScmRef unit;

  /// Set on material lines only.
  final String? materialId;
  final String? notes;
}

/// The two quotation types; each has its own table, approval type and path.
enum QuotationType {
  material('materials', 'MATERIAL_QUOTATION'),
  contractor('contractors', 'CONTRACTOR_QUOTATION');

  const QuotationType(this.path, this.docType);

  /// The segment under `/scm/quotations`.
  final String path;

  /// The approval engine's document type.
  final String docType;
}

/// A material or contractor quotation as one card shows it.
class Quotation {
  /// Describes one recorded offer with its total in its own currency.
  const Quotation({
    required this.type,
    required this.id,
    required this.documentNo,
    required this.date,
    required this.estimateId,
    required this.estimateItemId,
    required this.party,
    required this.totalAmount,
    required this.currencyId,
    required this.currencyCode,
    required this.status,
    required this.lines,
    required this.version,
    this.validUntil,
    this.notes,
    this.reason,
    this.hasPurchaseOrder = false,
  });

  /// Reads a quotation of [type]; the party is the supplier or the contractor.
  factory Quotation.fromJson(QuotationType type, Map<String, dynamic> json) {
    final material = type == QuotationType.material;
    final trail = Map<String, dynamic>.from(json['trail'] as Map? ?? const {});
    return Quotation(
      type: type,
      id: json['id']?.toString() ?? '',
      documentNo: json['documentNo']?.toString() ?? '',
      date: json['dateTrx']?.toString() ?? '',
      estimateId: json['estimateId']?.toString() ?? '',
      estimateItemId: json['estimateItemId']?.toString() ?? '',
      party: ScmRef.fromJson(json[material ? 'supplier' : 'contractor']),
      validUntil: json['validUntil']?.toString(),
      totalAmount: json['totalAmount']?.toString() ?? '0',
      currencyId: json['currencyId']?.toString(),
      currencyCode: json['currencyCode']?.toString() ?? '',
      notes: json['notes']?.toString(),
      status: json['status']?.toString() ?? 'DRAFT',
      reason:
          trail['rejectionReason']?.toString() ??
          trail['cancelReason']?.toString(),
      hasPurchaseOrder: json['hasPurchaseOrder'] == true,
      lines: _listOf(
        json['lines'],
        material
            ? QuotationLine.fromMaterialJson
            : QuotationLine.fromContractorJson,
      ),
      version: (json['version'] as num?)?.toInt() ?? 0,
    );
  }

  final QuotationType type;
  final String id, documentNo, date, estimateId, estimateItemId;
  final ScmRef party;
  final String totalAmount, currencyCode, status;

  /// Sent back when the draft is edited; [currencyCode] is only its label.
  final String? currencyId;
  final String? validUntil, notes;

  /// Why it was rejected or cancelled, when it was.
  final String? reason;

  /// A purchase order drafted from it still counts; material quotations only.
  final bool hasPurchaseOrder;
  final List<QuotationLine> lines;
  final int version;

  bool get isDraft => status == 'DRAFT';
  bool get isApproved => status == 'APPROVED';

  /// It waits for a decision, the only time its card shows the approval panel.
  bool get awaitingApproval => status == 'SUBMITTED';
}

/// One item with every quotation recorded on it.
class ItemQuotations {
  const ItemQuotations({
    required this.estimate,
    required this.item,
    required this.materialQuotations,
    required this.contractorQuotations,
  });

  /// Reads `GET /scm/quotations/items/{id}`.
  factory ItemQuotations.fromJson(Map<String, dynamic> json) => ItemQuotations(
    estimate: QuotableEstimate.fromJson(
      Map<String, dynamic>.from(json['estimate'] as Map? ?? const {}),
    ),
    item: QuotationBoardItem.fromJson(
      Map<String, dynamic>.from(json['item'] as Map? ?? const {}),
    ),
    materialQuotations: _listOf(
      json['materialQuotations'],
      (value) => Quotation.fromJson(QuotationType.material, value),
    ),
    contractorQuotations: _listOf(
      json['contractorQuotations'],
      (value) => Quotation.fromJson(QuotationType.contractor, value),
    ),
  );

  final QuotableEstimate estimate;
  final QuotationBoardItem item;
  final List<Quotation> materialQuotations, contractorQuotations;
}

/// The pickers only quotations need: the company's active contractors and units.
class QuotationOptions {
  const QuotationOptions({required this.contractors, required this.units});

  /// Reads `GET /scm/quotations/options`.
  factory QuotationOptions.fromJson(Map<String, dynamic> json) =>
      QuotationOptions(
        contractors: _listOf(json['contractors'], ScmRef.fromJson),
        units: _listOf(json['units'], ScmRef.fromJson),
      );

  final List<ScmRef> contractors, units;
}

/// How far a quotation is above (positive) or below (negative) the item's actual cost, for display.
ExactDecimal? differenceFromActualCost(String totalAmount, String? actualCost) {
  final total = ExactDecimal.tryParse(totalAmount);
  final cost = actualCost == null ? null : ExactDecimal.tryParse(actualCost);
  if (total == null || cost == null) return null;
  return total + -cost;
}
