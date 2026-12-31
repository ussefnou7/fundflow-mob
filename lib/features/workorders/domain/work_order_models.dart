import '../../../core/theme/app_text.dart';

/// «أوامر العمل»: the shapes of /api/work-orders, /api/work-order-phases and
/// /api/work-order-templates. The server's reference is docs/work-orders.md in the backend.

// Reads an optional text field, treating an empty string as missing.
String? _text(Object? value) {
  final text = value?.toString();
  return text == null || text.isEmpty ? null : text;
}

// Reads a JSON number as an exact text so money is never rounded through a double.
String _amount(Object? value) => value?.toString() ?? '0';

/// A person shown on an order: its manager, a responsible or a candidate.
class WorkOrderPerson {
  const WorkOrderPerson({required this.id, this.code, this.name});

  final String id;
  final String? code;
  final String? name;

  /// The name, else the code.
  String get display => name ?? code ?? '—';

  // Reads a person reference from the API.
  factory WorkOrderPerson.fromJson(Map<dynamic, dynamic> json) =>
      WorkOrderPerson(
        id: json['id'].toString(),
        code: _text(json['code']),
        name: _text(json['name']),
      );

  // Reads an optional person reference: null when the API sends none.
  static WorkOrderPerson? maybe(Object? json) =>
      json is Map ? WorkOrderPerson.fromJson(json) : null;
}

/// Where an order stands, derived by the server from its phases.
enum WorkOrderStatus {
  notStarted('NOT_STARTED', 'لم يبدأ', AppTone.neutral),
  inProgress('IN_PROGRESS', 'قيد التنفيذ', AppTone.info),
  completed('COMPLETED', 'مكتمل', AppTone.success);

  const WorkOrderStatus(this.code, this.label, this.tone);
  final String code;
  final String label;
  final AppTone tone;

  // Maps the API code; an unknown code reads as not started.
  static WorkOrderStatus of(Object? code) => values.firstWhere(
    (status) => status.code == code,
    orElse: () => WorkOrderStatus.notStarted,
  );
}

/// The steps of a phase: started by its responsible, delivered, then accepted
/// or returned (back to in progress) by the order's manager.
enum PhaseStatus {
  notStarted('NOT_STARTED', 'لم تبدأ', AppTone.neutral),
  inProgress('IN_PROGRESS', 'قيد التنفيذ', AppTone.info),
  delivered('DELIVERED', 'مُسلَّمة', AppTone.warning),
  accepted('ACCEPTED', 'مقبولة', AppTone.success);

  const PhaseStatus(this.code, this.label, this.tone);
  final String code;
  final String label;
  final AppTone tone;

  // Maps the API code; an unknown code reads as not started.
  static PhaseStatus of(Object? code) => values.firstWhere(
    (status) => status.code == code,
    orElse: () => PhaseStatus.notStarted,
  );
}

/// The file of a phase's last delivery, kept byte for byte on the server.
class DeliveryFile {
  const DeliveryFile({
    required this.id,
    required this.fileName,
    required this.contentType,
    required this.byteSize,
  });

  final String id;
  final String fileName;
  final String contentType;
  final int byteSize;

  /// A PDF opens in the print preview; anything else is an image.
  bool get isPdf => contentType == 'application/pdf';

  // Reads a delivery file's metadata.
  factory DeliveryFile.fromJson(Map<dynamic, dynamic> json) => DeliveryFile(
    id: json['id'].toString(),
    fileName: json['fileName']?.toString() ?? 'file',
    contentType: json['contentType']?.toString() ?? '',
    byteSize: (json['byteSize'] as num?)?.toInt() ?? 0,
  );
}

/// One phase of an order.
class WorkOrderPhase {
  const WorkOrderPhase({
    required this.id,
    required this.workOrderId,
    required this.sortOrder,
    required this.title,
    required this.responsible,
    required this.plannedStart,
    required this.plannedDue,
    required this.status,
    required this.startedAt,
    required this.deliveredAt,
    required this.deliveryLink,
    required this.deliveryFile,
    required this.deliveryNote,
    required this.acceptedAt,
    required this.acceptedBy,
    required this.returnReason,
    required this.overdue,
    required this.version,
  });

  final String id;
  final String workOrderId;
  final int sortOrder;
  final String title;

  /// Null until someone is named; a phase cannot start without one.
  final WorkOrderPerson? responsible;

  /// yyyy-MM-dd
  final String plannedStart;
  final String plannedDue;
  final PhaseStatus status;
  final String? startedAt;
  final String? deliveredAt;

  /// The last delivery is a link or a file, never both; the older ones are kept on the server.
  final String? deliveryLink;
  final DeliveryFile? deliveryFile;
  final String? deliveryNote;
  final String? acceptedAt;
  final WorkOrderPerson? acceptedBy;

  /// The reason of the last return for rework; kept after a later delivery.
  final String? returnReason;

  /// Not accepted and past its due day.
  final bool overdue;
  final int version;

  // Reads a phase from the API.
  factory WorkOrderPhase.fromJson(Map<dynamic, dynamic> json) => WorkOrderPhase(
    id: json['id'].toString(),
    workOrderId: json['workOrderId'].toString(),
    sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
    title: json['title']?.toString() ?? '',
    responsible: WorkOrderPerson.maybe(json['responsible']),
    plannedStart: json['plannedStart']?.toString() ?? '',
    plannedDue: json['plannedDue']?.toString() ?? '',
    status: PhaseStatus.of(json['status']),
    startedAt: _text(json['startedAt']),
    deliveredAt: _text(json['deliveredAt']),
    deliveryLink: _text(json['deliveryLink']),
    deliveryFile: json['deliveryFile'] is Map
        ? DeliveryFile.fromJson(json['deliveryFile'] as Map)
        : null,
    deliveryNote: _text(json['deliveryNote']),
    acceptedAt: _text(json['acceptedAt']),
    acceptedBy: WorkOrderPerson.maybe(json['acceptedBy']),
    returnReason: _text(json['returnReason']),
    overdue: json['overdue'] == true,
    version: (json['version'] as num).toInt(),
  );
}

/// Collection on the order's fixed-price contract; sent only to readers of client contracts.
class WorkOrderMoney {
  const WorkOrderMoney({
    required this.contractNo,
    required this.contractTotal,
    required this.settled,
    required this.advance,
    required this.remaining,
    required this.advanceOutstanding,
  });

  final String contractNo;

  /// Exact amounts as the API sends them.
  final String contractTotal;
  final String settled;
  final String advance;
  final String remaining;

  /// The advance is not collected in full: the «لم يُحصَّل المقدم» warning, which never blocks work.
  final bool advanceOutstanding;

  // Reads the contract collection block.
  factory WorkOrderMoney.fromJson(Map<dynamic, dynamic> json) => WorkOrderMoney(
    contractNo: json['contractNo']?.toString() ?? '',
    contractTotal: _amount(json['contractTotal']),
    settled: _amount(json['settled']),
    advance: _amount(json['advance']),
    remaining: _amount(json['remaining']),
    advanceOutstanding: json['advanceOutstanding'] == true,
  );
}

/// One row of the orders list.
class WorkOrderRow {
  const WorkOrderRow({
    required this.id,
    required this.documentNo,
    required this.title,
    required this.status,
    required this.phaseCount,
    required this.acceptedCount,
    required this.dueDate,
    required this.overdue,
    required this.advanceOutstanding,
  });

  final String id;
  final String documentNo;
  final String title;
  final WorkOrderStatus status;
  final int phaseCount;
  final int acceptedCount;
  final String dueDate;
  final bool overdue;

  /// Null when the viewer may not see contract money or the order has no fixed-price contract.
  final bool? advanceOutstanding;

  // Reads a list row.
  factory WorkOrderRow.fromJson(Map<dynamic, dynamic> json) => WorkOrderRow(
    id: json['id'].toString(),
    documentNo: json['documentNo']?.toString() ?? '',
    title: json['title']?.toString() ?? '',
    status: WorkOrderStatus.of(json['status']),
    phaseCount: (json['phaseCount'] as num?)?.toInt() ?? 0,
    acceptedCount: (json['acceptedCount'] as num?)?.toInt() ?? 0,
    dueDate: json['dueDate']?.toString() ?? '',
    overdue: json['overdue'] == true,
    advanceOutstanding: json['advanceOutstanding'] as bool?,
  );
}

/// A page of the orders list.
class WorkOrderPage {
  const WorkOrderPage({
    required this.items,
    required this.total,
    required this.size,
  });

  final List<WorkOrderRow> items;
  final int total;
  final int size;

  // Reads a page of rows.
  factory WorkOrderPage.fromJson(Map<String, dynamic> json) => WorkOrderPage(
    items: (json['items'] as List? ?? const [])
        .whereType<Map>()
        .map(WorkOrderRow.fromJson)
        .toList(growable: false),
    total: (json['total'] as num?)?.toInt() ?? 0,
    size: (json['size'] as num?)?.toInt() ?? 20,
  );
}

/// One order with its phases in running order.
class WorkOrder {
  const WorkOrder({
    required this.id,
    required this.documentNo,
    required this.title,
    required this.centerId,
    required this.centerName,
    required this.contractId,
    required this.manager,
    required this.startDate,
    required this.dueDate,
    required this.notes,
    required this.status,
    required this.canManage,
    required this.money,
    required this.phases,
    required this.version,
  });

  final String id;
  final String documentNo;
  final String title;
  final String? centerId;
  final String? centerName;
  final String? contractId;
  final WorkOrderPerson manager;
  final String startDate;
  final String dueDate;
  final String? notes;
  final WorkOrderStatus status;

  /// The viewer is the order's manager or holds WORK_ORDER_MANAGE: edit, accept and return.
  final bool canManage;
  final WorkOrderMoney? money;
  final List<WorkOrderPhase> phases;
  final int version;

  /// Phases the manager has accepted.
  int get acceptedCount =>
      phases.where((phase) => phase.status == PhaseStatus.accepted).length;

  // Reads an order with its phases.
  factory WorkOrder.fromJson(Map<dynamic, dynamic> json) => WorkOrder(
    id: json['id'].toString(),
    documentNo: json['documentNo']?.toString() ?? '',
    title: json['title']?.toString() ?? '',
    centerId: _text(json['centerId']),
    centerName: _text(json['centerName']),
    contractId: _text(json['contractId']),
    manager: WorkOrderPerson.fromJson(json['manager'] as Map),
    startDate: json['startDate']?.toString() ?? '',
    dueDate: json['dueDate']?.toString() ?? '',
    notes: _text(json['notes']),
    status: WorkOrderStatus.of(json['status']),
    canManage: json['canManage'] == true,
    money: json['money'] is Map
        ? WorkOrderMoney.fromJson(json['money'] as Map)
        : null,
    phases: (json['phases'] as List? ?? const [])
        .whereType<Map>()
        .map(WorkOrderPhase.fromJson)
        .toList(growable: false),
    version: (json['version'] as num).toInt(),
  );
}

/// A row of «المراحل»: the viewer's phase with its order's number and title.
class MyPhase {
  const MyPhase({
    required this.workOrderNo,
    required this.workOrderTitle,
    required this.previousPhasesAccepted,
    required this.phase,
  });

  final String workOrderNo;
  final String workOrderTitle;

  /// Every earlier phase is accepted, so this one may start.
  final bool previousPhasesAccepted;
  final WorkOrderPhase phase;

  // Reads a «المراحل» row.
  factory MyPhase.fromJson(Map<dynamic, dynamic> json) => MyPhase(
    workOrderNo: json['workOrderNo']?.toString() ?? '',
    workOrderTitle: json['workOrderTitle']?.toString() ?? '',
    previousPhasesAccepted: json['previousPhasesAccepted'] == true,
    phase: WorkOrderPhase.fromJson(json['phase'] as Map),
  );
}

/// The contract of a project centre, offered for linking when the viewer may read contracts.
class WorkOrderContractOption {
  const WorkOrderContractOption({
    required this.id,
    required this.contractNo,
    required this.billingType,
    required this.workOrderId,
  });

  final String id;
  final String contractNo;
  final String billingType;

  /// The order already linked to this contract; a contract takes one order only.
  final String? workOrderId;

  // Reads a contract option.
  factory WorkOrderContractOption.fromJson(Map<dynamic, dynamic> json) =>
      WorkOrderContractOption(
        id: json['id'].toString(),
        contractNo: json['contractNo']?.toString() ?? '',
        billingType: json['billingType']?.toString() ?? '',
        workOrderId: _text(json['workOrderId']),
      );
}

/// An active project centre an order may hang on, with its contract.
class WorkOrderCenterOption {
  const WorkOrderCenterOption({
    required this.id,
    required this.code,
    required this.name,
    required this.contract,
  });

  final String id;
  final String code;
  final String name;
  final WorkOrderContractOption? contract;

  // Reads a centre option.
  factory WorkOrderCenterOption.fromJson(Map<dynamic, dynamic> json) =>
      WorkOrderCenterOption(
        id: json['id'].toString(),
        code: json['code']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        contract: json['contract'] is Map
            ? WorkOrderContractOption.fromJson(json['contract'] as Map)
            : null,
      );
}

/// What a new or edited order may link to.
class WorkOrderLinkOptions {
  const WorkOrderLinkOptions({
    required this.contractsShown,
    required this.centers,
  });

  /// False when the company has no contracts module or the viewer may not read contracts.
  final bool contractsShown;
  final List<WorkOrderCenterOption> centers;

  // Reads the link options.
  factory WorkOrderLinkOptions.fromJson(Map<String, dynamic> json) =>
      WorkOrderLinkOptions(
        contractsShown: json['contractsShown'] == true,
        centers: (json['centers'] as List? ?? const [])
            .whereType<Map>()
            .map(WorkOrderCenterOption.fromJson)
            .toList(growable: false),
      );
}

/// A saved list of phases an order can start from.
class PhaseTemplate {
  const PhaseTemplate({
    required this.id,
    required this.name,
    required this.active,
    required this.phaseCount,
  });

  final String id;
  final String name;
  final bool active;
  final int phaseCount;

  // Reads a template; only its name and size matter on the phone.
  factory PhaseTemplate.fromJson(Map<dynamic, dynamic> json) => PhaseTemplate(
    id: json['id'].toString(),
    name: json['name']?.toString() ?? '',
    active: json['active'] == true,
    phaseCount: (json['items'] as List?)?.length ?? 0,
  );
}

/// The fields of a new or edited order.
class WorkOrderInput {
  const WorkOrderInput({
    required this.title,
    required this.centerId,
    required this.contractId,
    required this.managerId,
    required this.startDate,
    required this.dueDate,
    required this.notes,
    this.templateId,
  });

  final String title;
  final String? centerId;
  final String? contractId;
  final String managerId;

  /// yyyy-MM-dd; an empty due date is taken from the contract's end.
  final String startDate;
  final String? dueDate;
  final String? notes;

  /// Only on create: the phases are copied from this template.
  final String? templateId;

  // The JSON body shared by create and edit.
  Map<String, dynamic> toJson() => {
    'title': title.trim(),
    'centerId': centerId,
    'contractId': contractId,
    'managerId': managerId,
    'startDate': startDate,
    'dueDate': dueDate,
    'notes': notes,
  };
}

/// The fields of a new or edited phase.
class PhaseInput {
  const PhaseInput({
    required this.title,
    required this.responsibleId,
    required this.plannedStart,
    required this.plannedDue,
  });

  final String title;
  final String? responsibleId;
  final String plannedStart;
  final String plannedDue;

  // The JSON body shared by create and edit.
  Map<String, dynamic> toJson() => {
    'title': title.trim(),
    'responsibleId': responsibleId,
    'plannedStart': plannedStart,
    'plannedDue': plannedDue,
  };
}
