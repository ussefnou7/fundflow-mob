import '../../../core/format/app_time.dart';

class CrmRef {
  const CrmRef({required this.id, required this.name, this.code});
  factory CrmRef.fromJson(dynamic value) {
    final json = value is Map
        ? Map<String, dynamic>.from(value)
        : const <String, dynamic>{};
    return CrmRef(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '—',
      code: json['code']?.toString(),
    );
  }
  final String id, name;
  final String? code;
}

String crmEnglishDateTime(String? raw) {
  if (raw == null || raw.isEmpty) return '—';
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return raw;
  final value = parsed.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(value.day)}/${two(value.month)}/${value.year} '
      '${appTime(value)}';
}

String crmOffsetIso(DateTime value) => value.toUtc().toIso8601String();

enum CrmDashboardPeriod { today, week, month }

extension CrmDashboardPeriodApi on CrmDashboardPeriod {
  String get api => name.toUpperCase();
}

class CrmInspectionDashboard {
  const CrmInspectionDashboard({
    required this.period,
    required this.from,
    required this.to,
    required this.kpis,
    required this.today,
    required this.statuses,
    required this.engineers,
    required this.financial,
  });

  factory CrmInspectionDashboard.fromJson(Map<String, dynamic> json) =>
      CrmInspectionDashboard(
        period: CrmDashboardPeriod.values.firstWhere(
          (value) => value.api == json['period']?.toString(),
          orElse: () => CrmDashboardPeriod.today,
        ),
        from: json['from']?.toString() ?? '',
        to: json['to']?.toString() ?? '',
        kpis: CrmDashboardKpis.fromJson(json['kpis']),
        today: (json['today'] as List? ?? const [])
            .whereType<Map>()
            .map(CrmDashboardSchedule.fromJson)
            .toList(growable: false),
        statuses: (json['statuses'] as List? ?? const [])
            .whereType<Map>()
            .map(CrmDashboardStatus.fromJson)
            .toList(growable: false),
        engineers: (json['engineers'] as List? ?? const [])
            .whereType<Map>()
            .map(CrmEngineerPerformance.fromJson)
            .toList(growable: false),
        financial: CrmDashboardFinancial.fromJson(json['financial']),
      );

  final CrmDashboardPeriod period;
  final String from, to;
  final CrmDashboardKpis kpis;
  final List<CrmDashboardSchedule> today;
  final List<CrmDashboardStatus> statuses;
  final List<CrmEngineerPerformance> engineers;
  final CrmDashboardFinancial financial;
}

class CrmDashboardKpis {
  const CrmDashboardKpis({
    required this.total,
    required this.done,
    required this.overdue,
    required this.rescheduled,
    required this.collected,
  });
  factory CrmDashboardKpis.fromJson(dynamic value) {
    final json = value is Map ? value : const {};
    return CrmDashboardKpis(
      total: (json['total'] as num?)?.toInt() ?? 0,
      done: (json['done'] as num?)?.toInt() ?? 0,
      overdue: (json['overdue'] as num?)?.toInt() ?? 0,
      rescheduled: (json['rescheduled'] as num?)?.toInt() ?? 0,
      collected: json['collected']?.toString() ?? '0',
    );
  }
  final int total, done, overdue, rescheduled;
  final String collected;
}

class CrmDashboardSchedule {
  const CrmDashboardSchedule({
    required this.id,
    required this.scheduledAt,
    required this.leadId,
    required this.leadName,
    required this.inspectionType,
    required this.engineer,
    required this.agreedPrice,
    this.area,
  });
  factory CrmDashboardSchedule.fromJson(Map<dynamic, dynamic> json) =>
      CrmDashboardSchedule(
        id: json['id']?.toString() ?? '',
        scheduledAt: json['scheduledAt']?.toString() ?? '',
        leadId: json['leadId']?.toString() ?? '',
        leadName: json['leadName']?.toString() ?? '—',
        area: json['area']?.toString(),
        inspectionType: json['inspectionType']?.toString() ?? '—',
        engineer: json['engineer']?.toString() ?? '—',
        agreedPrice: json['agreedPrice']?.toString() ?? '0',
      );
  final String id, scheduledAt, leadId, leadName;
  final String? area;
  final String inspectionType, engineer, agreedPrice;
}

class CrmDashboardStatus {
  const CrmDashboardStatus({required this.status, required this.count});
  factory CrmDashboardStatus.fromJson(Map<dynamic, dynamic> json) =>
      CrmDashboardStatus(
        status: json['status']?.toString() ?? '',
        count: (json['count'] as num?)?.toInt() ?? 0,
      );
  final String status;
  final int count;
}

class CrmEngineerPerformance {
  const CrmEngineerPerformance({
    required this.engineerId,
    required this.engineer,
    required this.inspections,
    required this.done,
    required this.cancelledOrNoShow,
    required this.agreed,
    required this.collected,
  });
  factory CrmEngineerPerformance.fromJson(Map<dynamic, dynamic> json) =>
      CrmEngineerPerformance(
        engineerId: json['engineerId']?.toString() ?? '',
        engineer: json['engineer']?.toString() ?? '—',
        inspections: (json['inspections'] as num?)?.toInt() ?? 0,
        done: (json['done'] as num?)?.toInt() ?? 0,
        cancelledOrNoShow: (json['cancelledOrNoShow'] as num?)?.toInt() ?? 0,
        agreed: json['agreed']?.toString() ?? '0',
        collected: json['collected']?.toString() ?? '0',
      );
  final String engineerId, engineer, agreed, collected;
  final int inspections, done, cancelledOrNoShow;
}

class CrmDashboardFinancial {
  const CrmDashboardFinancial({
    required this.agreed,
    required this.collected,
    required this.expenses,
    required this.net,
  });
  factory CrmDashboardFinancial.fromJson(dynamic value) {
    final json = value is Map ? value : const {};
    return CrmDashboardFinancial(
      agreed: json['agreed']?.toString() ?? '0',
      collected: json['collected']?.toString() ?? '0',
      expenses: json['expenses']?.toString() ?? '0',
      net: json['net']?.toString() ?? '0',
    );
  }
  final String agreed, collected, expenses, net;
}

class CrmPage<T> {
  const CrmPage({
    required this.items,
    required this.total,
    required this.page,
    required this.size,
  });
  final List<T> items;
  final int total, page, size;
}

class CrmLeadSummary {
  const CrmLeadSummary({
    required this.id,
    required this.name,
    required this.mobile,
    required this.status,
    required this.version,
    this.altMobile,
    this.address,
    this.projectType,
    this.owner,
    this.source,
    this.nextFollowUpAt,
    this.lastContactAt,
    this.createdAt,
  });
  factory CrmLeadSummary.fromJson(Map<String, dynamic> json) => CrmLeadSummary(
    id: json['id']?.toString() ?? '',
    name: json['name']?.toString() ?? '—',
    mobile: json['mobile']?.toString() ?? '',
    altMobile: json['altMobile']?.toString(),
    address: json['address']?.toString(),
    projectType: json['projectType'] == null
        ? null
        : CrmRef.fromJson(json['projectType']),
    status: json['status']?.toString() ?? 'NEW',
    owner: json['owner'] == null ? null : CrmRef.fromJson(json['owner']),
    source: json['source'] == null ? null : CrmRef.fromJson(json['source']),
    nextFollowUpAt: json['nextFollowUpAt']?.toString(),
    lastContactAt: json['lastContactAt']?.toString(),
    createdAt: json['createdAt']?.toString(),
    version: (json['version'] as num?)?.toInt() ?? 0,
  );
  final String id, name, mobile, status;
  final String? altMobile, address, nextFollowUpAt, lastContactAt, createdAt;
  final CrmRef? owner, source, projectType;
  final int version;
}

class CrmBehaviour {
  const CrmBehaviour({
    required this.inspections,
    required this.clientCancellations,
    required this.clientReschedules,
    required this.companyCancellations,
    required this.noShows,
    required this.noAnswers,
  });
  factory CrmBehaviour.fromJson(dynamic value) {
    final json = value is Map ? value : const {};
    int count(String key) => (json[key] as num?)?.toInt() ?? 0;
    return CrmBehaviour(
      inspections: count('inspections'),
      clientCancellations: count('clientCancellations'),
      clientReschedules: count('clientReschedules'),
      companyCancellations: count('companyCancellations'),
      noShows: count('noShows'),
      noAnswers: count('noAnswers'),
    );
  }
  final int inspections,
      clientCancellations,
      clientReschedules,
      companyCancellations,
      noShows,
      noAnswers;
}

class CrmLeadDetail extends CrmLeadSummary {
  const CrmLeadDetail({
    required super.id,
    required super.name,
    required super.mobile,
    required super.status,
    required super.version,
    required this.behaviour,
    super.altMobile,
    super.address,
    super.projectType,
    super.owner,
    super.source,
    super.nextFollowUpAt,
    super.lastContactAt,
    super.createdAt,
    this.notes,
    this.lostReason,
  });
  factory CrmLeadDetail.fromJson(Map<String, dynamic> json) {
    final base = CrmLeadSummary.fromJson(json);
    return CrmLeadDetail(
      id: base.id,
      name: base.name,
      mobile: base.mobile,
      status: base.status,
      version: base.version,
      behaviour: CrmBehaviour.fromJson(json['behaviour']),
      altMobile: base.altMobile,
      address: base.address,
      projectType: base.projectType,
      owner: base.owner,
      source: base.source,
      nextFollowUpAt: base.nextFollowUpAt,
      lastContactAt: base.lastContactAt,
      createdAt: base.createdAt,
      notes: json['notes']?.toString(),
      lostReason: json['lostReason']?.toString(),
    );
  }
  final CrmBehaviour behaviour;
  final String? notes, lostReason;
}

class CrmInspection {
  /// Carries the server’s inspection details and any eligible custody holders.
  const CrmInspection({
    required this.id,
    required this.lead,
    required this.scheduledAt,
    required this.engineer,
    required this.agreedPrice,
    required this.status,
    required this.expensesTotal,
    required this.version,
    this.address,
    this.inspectionType,
    this.assignedEngineers,
    this.locationUrl,
    this.mapsUrl,
    this.area,
    this.expectedHours,
    this.notes,
    this.replacesId,
    this.replacedById,
    this.cancelledBySide,
    this.cancelReason,
    this.canCollect = false,
    this.canAddExpense = false,
    this.canEditReport = false,
    this.reportPhotos = const [],
    this.collectedAmount,
    this.custodyHolder,
    this.custodyHolderOptions = const [],
    this.net,
    this.engineerReport,
    this.closedAt,
    this.expenses = const [],
  });

  /// Reads the inspection, leaving holder choices empty on older servers.
  factory CrmInspection.fromJson(Map<String, dynamic> json) => CrmInspection(
    id: json['id']?.toString() ?? '',
    lead: CrmLeadSummary.fromJson(
      Map<String, dynamic>.from(json['lead'] as Map? ?? const {}),
    ),
    scheduledAt: json['scheduledAt']?.toString() ?? '',
    address: json['address']?.toString(),
    inspectionType: json['inspectionType'] == null
        ? null
        : CrmRef.fromJson(json['inspectionType']),
    assignedEngineers: (json['engineers'] as List?)
        ?.whereType<Map>()
        .map(CrmRef.fromJson)
        .toList(growable: false),
    locationUrl: json['locationUrl']?.toString(),
    mapsUrl: json['mapsUrl']?.toString(),
    area: json['area']?.toString(),
    expectedHours: json['expectedHours']?.toString(),
    notes: json['notes']?.toString(),
    replacesId: json['replacesId']?.toString(),
    replacedById: json['replacedById']?.toString(),
    cancelledBySide: json['cancelledBySide']?.toString(),
    cancelReason: json['cancelReason']?.toString(),
    canCollect: json['canCollect'] == true,
    canAddExpense: json['canAddExpense'] == true,
    canEditReport: json['canEditReport'] == true,
    reportPhotos: (json['reportPhotos'] as List? ?? const [])
        .whereType<Map>()
        .map(
          (photo) => CrmInspectionReportPhoto(
            id: photo['id'].toString(),
            fileName: photo['fileName']?.toString() ?? 'صورة التقرير',
          ),
        )
        .toList(growable: false),
    engineer: CrmRef.fromJson(json['engineer']),
    agreedPrice: json['agreedPrice']?.toString() ?? '0',
    status: json['status']?.toString() ?? '',
    collectedAmount: json['collectedAmount']?.toString(),
    custodyHolder: json['custodyHolder'] == null
        ? null
        : CrmRef.fromJson(json['custodyHolder']),
    custodyHolderOptions: (json['custodyHolderOptions'] as List? ?? const [])
        .whereType<Map>()
        .map(CrmRef.fromJson)
        .toList(growable: false),
    expensesTotal: json['expensesTotal']?.toString() ?? '0',
    net: json['net']?.toString(),
    engineerReport: json['engineerReport']?.toString(),
    closedAt: json['closedAt']?.toString(),
    expenses: (json['expenses'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => CrmExpense.fromJson(Map<String, dynamic>.from(item)))
        .toList(growable: false),
    version: (json['version'] as num?)?.toInt() ?? 0,
  );
  final String id, scheduledAt, agreedPrice, status, expensesTotal;
  final CrmLeadSummary lead;
  final CrmRef engineer;
  final String? address, collectedAmount, net, engineerReport, closedAt;
  final CrmRef? inspectionType;

  /// Whose custody holds the net; null when it did not go to a custody.
  final CrmRef? custodyHolder;

  /// Filled only when the signed-in user must name who received the money.
  final List<CrmRef> custodyHolderOptions;

  /// The choices of the collection form, keeping the present holder in a correction.
  List<CrmRef> get custodyHolderChoices {
    final holder = custodyHolder;
    final holderIsMissing =
        holder != null &&
        !custodyHolderOptions.any((user) => user.id == holder.id);
    return custodyHolderOptions.isNotEmpty && holderIsMissing
        ? [holder, ...custodyHolderOptions]
        : custodyHolderOptions;
  }

  final List<CrmRef>? assignedEngineers;
  List<CrmRef> get engineers => assignedEngineers ?? [engineer];
  String get engineerNames => engineers.map((user) => user.name).join('، ');
  final String? locationUrl, mapsUrl, area, expectedHours, notes;
  final String? replacesId, replacedById, cancelledBySide, cancelReason;
  final bool canCollect, canAddExpense, canEditReport;
  final List<CrmInspectionReportPhoto> reportPhotos;
  final List<CrmExpense> expenses;
  final int version;
}

class CrmInspectionReportPhoto {
  const CrmInspectionReportPhoto({required this.id, required this.fileName});
  final String id, fileName;
}

class CrmExpense {
  const CrmExpense({
    required this.id,
    required this.expenseType,
    required this.amount,
    required this.version,
    this.note,
    this.attachmentName,
  });
  factory CrmExpense.fromJson(Map<String, dynamic> json) => CrmExpense(
    id: json['id']?.toString() ?? '',
    expenseType: json['expenseType']?.toString() ?? '—',
    amount: json['amount']?.toString() ?? '0',
    note: json['note']?.toString(),
    attachmentName: json['attachmentName']?.toString(),
    version: (json['version'] as num?)?.toInt() ?? 0,
  );
  final String id, expenseType, amount;
  final String? note, attachmentName;
  final int version;
}

class CrmFollowUp {
  const CrmFollowUp({
    required this.id,
    required this.channel,
    required this.occurredAt,
    required this.actor,
    this.outcome,
    this.note,
    this.nextFollowUpAt,
    this.inspectionId,
    this.inspectionAt,
  });
  factory CrmFollowUp.fromJson(Map<String, dynamic> json) => CrmFollowUp(
    id: json['id']?.toString() ?? '',
    channel: json['channel']?.toString() ?? '',
    occurredAt: json['occurredAt']?.toString() ?? '',
    actor: CrmRef.fromJson(json['actor']),
    outcome: json['outcome']?.toString(),
    note: json['note']?.toString(),
    nextFollowUpAt: json['nextFollowUpAt']?.toString(),
    inspectionId: (json['inspection'] as Map?)?['id']?.toString(),
    inspectionAt: (json['inspection'] as Map?)?['scheduledAt']?.toString(),
  );
  final String id, channel, occurredAt;
  final CrmRef actor;
  final String? outcome, note, nextFollowUpAt, inspectionId, inspectionAt;
}

const crmLeadStatusLabels = <String, String>{
  'NEW': 'جديد',
  'CONTACTED': 'تم التواصل',
  'INSPECTION_BOOKED': 'معاينة محجوزة',
  'INSPECTED': 'تمت المعاينة',
  'IN_MEETINGS': 'في الاجتماعات',
  'WON': 'تم الاتفاق',
  'LOST': 'مرفوض',
};
const crmInspectionStatusLabels = <String, String>{
  'BOOKED': 'محجوزة',
  'DONE': 'تمت المعاينة',
  'CANCELLED': 'ملغاة',
  'RESCHEDULED': 'مؤجلة',
  'NO_SHOW': 'لم يحضر',
};

const crmFollowUpChannelLabels = <String, String>{
  'CALL': 'اتصال',
  'WHATSAPP': 'واتساب',
  'VISIT': 'زيارة',
  'OTHER': 'أخرى',
  'SOURCE': 'ورد مجددًا من المصدر',
};

const crmFollowUpOutcomeLabels = <String, String>{
  'ANSWERED': 'تم الرد',
  'NO_ANSWER': 'لم يرد',
  'CALL_LATER': 'اتصال لاحقًا',
  'NOT_INTERESTED': 'غير مهتم',
  'QUOTE_SENT': 'تم إرسال عرض السعر',
  'AWAITING_DECISION': 'في انتظار قرار العميل',
  'QUOTE_CHANGE_REQUESTED': 'طلب تعديل على العرض',
  'MEETING_REQUESTED': 'طلب اجتماع',
};

const meetingTypeLabels = <String, String>{
  'IN_PERSON': 'حضوري',
  'ONLINE': 'أونلاين',
  'PHONE': 'هاتف',
};

const meetingStatusLabels = <String, String>{
  'SCHEDULED': 'مجدول',
  'DONE': 'تم',
  'CANCELLED': 'ملغى',
  'RESCHEDULED': 'أعيدت جدولته',
};
