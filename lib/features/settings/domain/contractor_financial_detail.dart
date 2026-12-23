import 'settings_models.dart';

class ContractorFinancialDetail {
  const ContractorFinancialDetail({
    required this.contractor,
    required this.due,
    required this.settled,
    required this.debt,
    required this.projectCount,
    required this.extractCount,
  });

  factory ContractorFinancialDetail.fromJson(Map<String, dynamic> json) =>
      ContractorFinancialDetail(
        contractor: ReferenceRecord.fromJson(json),
        due: json['due']?.toString() ?? '0',
        settled: json['settled']?.toString() ?? '0',
        debt: json['debt']?.toString() ?? '0',
        projectCount: (json['projectCount'] as num?)?.toInt() ?? 0,
        extractCount: (json['extractCount'] as num?)?.toInt() ?? 0,
      );

  final ReferenceRecord contractor;
  final String due;
  final String settled;
  final String debt;
  final int projectCount;

  /// Every extract of the contractor; the screen pages them from
  /// /api/contractor-extracts.
  final int extractCount;
}
