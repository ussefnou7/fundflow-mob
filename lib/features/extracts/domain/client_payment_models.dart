/// «سداد العميل للمقاول»: the client paying a contractor directly on a
/// project (GET /api/contractor-client-payments). It enters its approval
/// chain as it is recorded (CONTRACTOR_CLIENT_PAYMENT).
class ClientPayment {
  const ClientPayment({
    required this.id,
    required this.contractorId,
    required this.contractorName,
    required this.centerId,
    required this.paymentDate,
    required this.amount,
    required this.note,
    required this.status,
    required this.version,
    this.reference,
    this.createdBy,
    this.approvedBy,
    this.rejectedBy,
    this.rejectionReason,
  });

  factory ClientPayment.fromJson(Map<String, dynamic> json) => ClientPayment(
    id: json['id'].toString(),
    contractorId: json['contractorId']?.toString() ?? '',
    contractorName: json['contractorName']?.toString() ?? '',
    centerId: json['centerId']?.toString() ?? '',
    paymentDate: json['paymentDate']?.toString() ?? '',
    amount: json['amount']?.toString() ?? '0',
    note: json['note']?.toString() ?? '',
    status: json['status']?.toString() ?? 'PENDING',
    version: (json['version'] as num?)?.toInt() ?? 0,
    reference: json['reference']?.toString(),
    createdBy: json['createdBy']?.toString(),
    approvedBy: json['approvedBy']?.toString(),
    rejectedBy: json['rejectedBy']?.toString(),
    rejectionReason: json['rejectionReason']?.toString(),
  );

  final String id;
  final String contractorId;
  final String contractorName;
  final String centerId;
  final String paymentDate;
  final String amount;
  final String note;

  /// PENDING, APPROVED or REJECTED.
  final String status;
  final int version;
  final String? reference;
  final String? createdBy;
  final String? approvedBy;
  final String? rejectedBy;
  final String? rejectionReason;
}
