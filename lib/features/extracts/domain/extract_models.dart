import '../../../core/format/exact_decimal.dart';
import '../../settings/domain/settings_models.dart';

/// A company's own extract line type, as /api/settings/extracts/line-types
/// and the extract form options send it.
class ExtractLineType {
  const ExtractLineType({
    required this.id,
    required this.code,
    required this.name,
    required this.behaviour,
    this.billsClient = true,
    this.systemKey,
    this.locked = false,
    this.active = true,
    this.version = 0,
  });

  /// Reads a type from the extract options or from the settings list; both
  /// send the same names.
  factory ExtractLineType.fromJson(Map<String, dynamic> json) =>
      ExtractLineType(
        id: json['id'].toString(),
        code: json['code']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        behaviour: json['behaviour']?.toString() ?? 'WORK',
        billsClient: json['billsClient'] != false,
        systemKey: json['systemKey']?.toString(),
        locked: json['locked'] == true,
        active: json['active'] != false,
        version: (json['version'] as num?)?.toInt() ?? 0,
      );

  final String id;
  final String code;
  final String name;

  /// WORK, DEDUCTION or SETTLEMENT: the fixed rule under the company's name.
  final String behaviour;

  /// False on a deduction the company keeps off the client's side.
  final bool billsClient;

  /// WORK, RETURN, PENALTY or SETTLEMENT for a seeded type, null for one the
  /// company added.
  final String? systemKey;

  /// True on the settlement, which no company edits.
  final bool locked;

  /// False on a type stopped for new lines; recorded lines keep its name.
  final bool active;
  final int version;
}

/// The extract operations a company allows (/api/settings/extracts/operations
/// and `operations` in the extract options). Every switch is on until the
/// company saves otherwise; one turned off refuses the operation on new work.
class ExtractOperationSettings {
  const ExtractOperationSettings({
    this.settlementEnabled = true,
    this.twoPricesEnabled = true,
    this.marginCollectedEnabled = true,
    this.version = -1,
  });

  factory ExtractOperationSettings.fromJson(Map<String, dynamic>? json) =>
      json == null
      ? const ExtractOperationSettings()
      : ExtractOperationSettings(
          settlementEnabled: json['settlementEnabled'] != false,
          twoPricesEnabled: json['twoPricesEnabled'] != false,
          marginCollectedEnabled: json['marginCollectedEnabled'] != false,
          version: (json['version'] as num?)?.toInt() ?? -1,
        );

  final bool settlementEnabled;

  /// A client rate other than the contractor's on a line.
  final bool twoPricesEnabled;
  final bool marginCollectedEnabled;
  final int version;
}

/// Whether a line of this behaviour takes from what the contractor is owed.
bool extractLineDeducts(String behaviour) => behaviour != 'WORK';

class ExtractItem {
  const ExtractItem({
    required this.id,
    required this.lineTypeId,
    required this.lineTypeName,
    required this.behaviour,
    required this.lineNo,
    required this.description,
    required this.unitId,
    required this.unitName,
    required this.quantity,
    this.status = 'APPROVED',
    this.pendingPercentage,
    this.pendingQuantity,
    this.pendingChange,
    this.pendingMeasurementId,
    this.pendingBatchId,
    this.rate,
    this.clientRate,
    this.percentage,
    this.amount,
    this.billsClient,
  });

  factory ExtractItem.fromJson(Map<String, dynamic> json) => ExtractItem(
    id: json['id'].toString(),
    lineTypeId: json['lineTypeId']?.toString() ?? '',
    lineTypeName: json['lineTypeName']?.toString() ?? '',
    behaviour: json['behaviour']?.toString() ?? 'WORK',
    billsClient: json['billsClient'] as bool?,
    lineNo: (json['lineNo'] as num?)?.toInt() ?? 0,
    description: json['description']?.toString() ?? '',
    unitId: json['unitId'].toString(),
    unitName: json['unitName']?.toString() ?? '',
    quantity: json['quantity']?.toString() ?? '0',
    status: json['status']?.toString() ?? 'APPROVED',
    pendingPercentage: json['pendingPercentage']?.toString(),
    pendingQuantity: json['pendingQuantity']?.toString(),
    pendingChange: json['pendingChange']?.toString(),
    pendingMeasurementId: json['pendingMeasurementId']?.toString(),
    pendingBatchId: json['pendingBatchId']?.toString(),
    rate: json['rate']?.toString(),
    clientRate: json['clientRate']?.toString(),
    percentage: json['percentage']?.toString(),
    amount: json['amount']?.toString(),
  );

  final String id;
  final String lineTypeId;
  final String lineTypeName;

  /// The line's own copy of its type's behaviour from when it was saved.
  final String behaviour;

  /// Null unless the user holds the client price; false when the line stays
  /// off the client's side.
  final bool? billsClient;
  final int lineNo;
  final String description;
  final String unitId;
  final String unitName;
  final String quantity;
  final String status;
  final String? pendingPercentage;

  /// The quantity the pending measurement asks for; null when it keeps the
  /// line's own quantity.
  final String? pendingQuantity;

  /// What approving the pending measurement adds to [amount], as the server
  /// computes it; negative when it takes from it, null without prices.
  final String? pendingChange;
  final String? pendingMeasurementId;

  /// The batch the pending measurement was sent with: it is decided whole,
  /// in its MEASUREMENT_BATCH chain. Null when it was sent alone.
  final String? pendingBatchId;
  final String? rate;
  final String? clientRate;
  final String? percentage;
  final String? amount;
}

/// One measurement waiting for a decision and what approving it does to the
/// extract's net. The amounts are null for whoever does not see prices.
class PendingMeasurement {
  // Holds the batch and its effect as the server sent them.
  const PendingMeasurement({
    required this.lineCount,
    this.batchId,
    this.change,
    this.netAfter,
  });

  // Reads one entry of the extract's `pendingMeasurements`.
  factory PendingMeasurement.fromJson(Map<String, dynamic> json) =>
      PendingMeasurement(
        batchId: json['batchId']?.toString(),
        lineCount: (json['lineCount'] as num?)?.toInt() ?? 0,
        change: json['change']?.toString(),
        netAfter: json['netAfter']?.toString(),
      );

  /// Null for the measurements recorded before batches, decided together.
  final String? batchId;
  final int lineCount;
  final String? change;
  final String? netAfter;
}

class ContractorExtract {
  const ContractorExtract({
    required this.id,
    required this.contractorId,
    required this.contractorName,
    required this.centerId,
    required this.centerName,
    required this.extractNo,
    required this.extractDate,
    required this.status,
    required this.version,
    required this.financialsVisible,
    required this.items,
    this.note,
    this.net,
    this.settled,
    this.outstanding,
    this.createdBy,
    this.approvedBy,
    this.rejectionReason,
    this.assignmentId,
    this.valueAtCompletion,
    this.pendingMeasurements = const [],
    this.pendingItemCount = 0,
  });

  factory ContractorExtract.fromJson(
    Map<String, dynamic> json,
  ) => ContractorExtract(
    id: json['id'].toString(),
    contractorId: json['contractorId'].toString(),
    contractorName: json['contractorName']?.toString() ?? '',
    centerId: json['centerId'].toString(),
    centerName: json['centerName']?.toString() ?? '',
    extractNo: (json['extractNo'] as num?)?.toInt() ?? 0,
    extractDate: json['extractDate']?.toString() ?? '',
    status: json['status']?.toString() ?? 'PENDING',
    note: json['note']?.toString(),
    net: json['net']?.toString(),
    settled: json['settled']?.toString(),
    outstanding: json['outstanding']?.toString(),
    createdBy: json['createdBy']?.toString(),
    approvedBy: json['approvedBy']?.toString(),
    rejectionReason: json['rejectionReason']?.toString(),
    version: (json['version'] as num?)?.toInt() ?? 0,
    assignmentId: json['assignmentId']?.toString(),
    financialsVisible: json['financialsVisible'] == true,
    valueAtCompletion: json['valueAtCompletion']?.toString(),
    pendingMeasurements: (json['pendingMeasurements'] as List? ?? const [])
        .whereType<Map>()
        .map(
          (waiting) =>
              PendingMeasurement.fromJson(Map<String, dynamic>.from(waiting)),
        )
        .toList(growable: false),
    pendingItemCount: (json['pendingItemCount'] as num?)?.toInt() ?? 0,
    items: (json['items'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => ExtractItem.fromJson(Map<String, dynamic>.from(item)))
        .toList(growable: false),
  );

  final String id;
  final String contractorId;
  final String contractorName;
  final String centerId;
  final String centerName;
  final int extractNo;
  final String extractDate;
  final String status;
  final String? note;
  final String? net;
  final String? settled;
  final String? outstanding;
  final String? createdBy;
  final String? approvedBy;
  final String? rejectionReason;
  final int version;
  final String? assignmentId;
  final bool financialsVisible;

  /// What the extract is worth once every work line is complete.
  final String? valueAtCompletion;
  final List<PendingMeasurement> pendingMeasurements;

  /// Added lines waiting for their own review.
  final int pendingItemCount;

  /// Empty in the list, which asks for the summary only.
  final List<ExtractItem> items;
}

class ExtractOptions {
  const ExtractOptions({
    required this.contractors,
    required this.centers,
    required this.units,
    this.lineTypes = const [],
    this.operations = const ExtractOperationSettings(),
  });

  factory ExtractOptions.fromJson(Map<String, dynamic> json) => ExtractOptions(
    contractors: _records(json['contractors']),
    centers: _records(json['centers']),
    units: _records(json['units']),
    lineTypes: (json['lineTypes'] as List? ?? const [])
        .whereType<Map>()
        .map(
          (type) => ExtractLineType.fromJson(Map<String, dynamic>.from(type)),
        )
        .toList(growable: false),
    operations: ExtractOperationSettings.fromJson(
      json['operations'] is Map
          ? Map<String, dynamic>.from(json['operations'] as Map)
          : null,
    ),
  );

  final List<ReferenceRecord> contractors;
  final List<ReferenceRecord> centers;
  final List<ReferenceRecord> units;

  /// The company's active line types, the settlement included.
  final List<ExtractLineType> lineTypes;

  /// The operations the company allows; the sheets hide what is off.
  final ExtractOperationSettings operations;

  static List<ReferenceRecord> _records(dynamic value) =>
      (value as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) => ReferenceRecord.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(growable: false);
}

/// The payment filter of the extracts list, as the server names it.
const extractOutstanding = 'OUTSTANDING';

class ExtractLineInput {
  const ExtractLineInput({
    required this.lineTypeId,
    required this.description,
    required this.unitId,
    required this.quantity,
    required this.rate,
    this.percentage,
    this.clientRate,
    this.cancelled = false,
  });

  final String lineTypeId;
  final String description;
  final String unitId;
  final String quantity;
  final String rate;
  final String? percentage;
  final String? clientRate;

  /// True keeps the line on the extract as «ملغي» at zero; leaving a line out
  /// of the request deletes it instead.
  final bool cancelled;

  Map<String, dynamic> toJson() => {
    'lineTypeId': lineTypeId,
    'description': description.trim(),
    'unitId': unitId,
    'quantity': ExactDecimal.parse(quantity).toString(),
    'rate': ExactDecimal.parse(rate).toString(),
    if (percentage != null)
      'percentage': ExactDecimal.parse(percentage!).toString(),
    if (clientRate != null)
      'clientRate': ExactDecimal.parse(clientRate!).toString(),
    if (cancelled) 'cancelled': true,
  };
}

/// One measured line as it is sent. A figure left null keeps the line's own.
class MeasurementLineInput {
  // Names the line and the figures that changed on it.
  const MeasurementLineInput({
    required this.itemId,
    this.percentage,
    this.quantity,
  });

  final String itemId;

  /// The cumulative completion as a share from 0 to 1.
  final String? percentage;
  final String? quantity;

  // Builds the request line; both keys are always present, as the web sends them.
  Map<String, dynamic> toJson() => {
    'itemId': itemId,
    'percentage': percentage,
    'quantity': quantity,
  };
}

class AddedExtractItemInput {
  const AddedExtractItemInput({
    required this.description,
    required this.unitId,
    required this.quantity,
    required this.rate,
  });

  final String description;
  final String unitId;
  final String quantity;
  final String rate;

  Map<String, dynamic> toJson() => {
    'description': description.trim(),
    'unitId': unitId,
    'quantity': ExactDecimal.parse(quantity).toString(),
    'rate': ExactDecimal.parse(rate).toString(),
  };
}
