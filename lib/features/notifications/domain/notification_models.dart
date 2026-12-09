/// What a notification points at, read the same way from a push and from the
/// inbox, so a tap opens the record itself where the app can.
class NotificationTarget {
  const NotificationTarget({
    required this.kind,
    this.companyId,
    this.message,
    this.planId,
    this.custodyRequestId,
    this.contractorExtractId,
    this.expenseId,
    this.ownerId,
    this.operationId,
    this.targetType,
    this.targetId,
  });

  factory NotificationTarget.fromData(
    String kind,
    Map<String, dynamic> data, {
    String? message,
  }) {
    String? text(String key) {
      final value = data[key]?.toString();
      return value == null || value.isEmpty ? null : value;
    }

    return NotificationTarget(
      kind: kind,
      message: message,
      companyId: text('companyId'),
      planId: text('planId'),
      custodyRequestId: text('custodyRequestId'),
      contractorExtractId: text('contractorExtractId'),
      expenseId: text('expenseId'),
      ownerId: text('ownerId'),
      operationId: text('operationId'),
      targetType: text('targetType'),
      targetId: text('targetId'),
    );
  }

  final String kind;
  final String? companyId;
  final String? message;
  final String? planId;
  final String? custodyRequestId;
  final String? contractorExtractId;
  final String? expenseId;
  final String? ownerId;
  final String? operationId;

  /// TASK, MEETING, CRM_INSPECTION, CRM_LEAD, or a workflow document type
  /// (PURCHASE_ORDER, CONTRACTOR_EXTRACT…), with [targetId] its id.
  final String? targetType;
  final String? targetId;
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.message,
    required this.dateMismatch,
    required this.createdAt,
    required this.companyId,
    required this.companyName,
    this.custodyRequestId,
    this.planId,
    this.contractorExtractId,
    this.creationDate,
    this.expenseDate,
    this.raw = const {},
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: json['id'].toString(),
        kind: json['kind']?.toString() ?? 'EXPENSE_CREATED',
        message: json['message']?.toString() ?? '',
        dateMismatch: json['dateMismatch'] == true,
        createdAt: json['createdAt']?.toString() ?? '',
        companyId: json['companyId']?.toString() ?? '',
        companyName: json['companyName']?.toString() ?? 'شركة',
        custodyRequestId: json['custodyRequestId']?.toString(),
        planId: json['planId']?.toString(),
        contractorExtractId: json['contractorExtractId']?.toString(),
        creationDate: json['creationDate']?.toString(),
        expenseDate: json['expenseDate']?.toString(),
        raw: json,
      );

  /// The whole inbox row, for [target].
  final Map<String, dynamic> raw;

  NotificationTarget get target =>
      NotificationTarget.fromData(kind, raw, message: message);

  final String id;
  final String kind;
  final String message;
  final bool dateMismatch;
  final String createdAt;
  final String companyId;
  final String companyName;
  final String? custodyRequestId;
  final String? planId;
  final String? contractorExtractId;
  final String? creationDate;
  final String? expenseDate;

  /// One title per kind the backend sends (its `notification_kind_check`). An unknown kind
  /// gets a neutral title, never «بند مصروف جديد».
  String get title => switch (kind) {
    'EXPENSE_CREATED' => 'بند مصروف جديد',
    'EXPENSE_APPROVED' => 'اعتُمد المصروف',
    'EXPENSE_REJECTED' => 'رُفض المصروف',
    'EXPENSE_UPDATED' => 'عُدّل بند المصروف',
    'EXPENSE_CORRECTED' => 'تصحيح إداري لبند المصروف',
    'SETTLED_EXPENSE_REJECTED' => 'رُفض بند مُصفّى',
    'SETTLED_EXPENSE_EDITED' => 'عُدّل بند مُصفّى',
    'CUSTODY_REQUESTED' => 'طلب عهدة جديد',
    'CUSTODY_REQUEST_APPROVED' => 'قُبل طلب العهدة',
    'CUSTODY_REQUEST_REJECTED' => 'رُفض طلب العهدة',
    'CUSTODY_RETURNED' => 'رُدّ مبلغ إلى الخزنة',
    'CUSTODY_TRANSFER_REQUESTED' => 'تحويل عهدة بانتظار الاستلام',
    'CUSTODY_TRANSFER_RECEIVED' => 'استُلم تحويل العهدة',
    'CUSTODY_TRANSFER_CANCELLED' => 'أُلغي تحويل العهدة',
    'CUSTODY_TRANSFER_REJECTED' => 'رُفض تحويل العهدة',
    'CUSTODY_TRANSFER_STALE' => 'تحويل عهدة لم يُستلم بعد',
    'TREASURY_REQUESTED' => 'حركة خزنة بانتظار الموافقة',
    'TREASURY_MOVEMENT_APPROVED' => 'اعتُمدت حركة الخزنة',
    'TREASURY_MOVEMENT_REJECTED' => 'رُفضت حركة الخزنة',
    'TREASURY_OPERATION_REVERSED' => 'أُلغيت حركة الخزنة',
    'CONTRACTOR_EXTRACT_REQUESTED' => 'مستخلص بانتظار الاعتماد',
    'CONTRACTOR_EXTRACT_APPROVED' => 'اعتُمد المستخلص',
    'CONTRACTOR_EXTRACT_REJECTED' => 'رُفض المستخلص',
    'PLAN_ENGINEER_ASSIGNED' => 'إسناد مشروع',
    'PLAN_QC_ASSIGNED' => 'إسناد مراجعة مشروع',
    'PLAN_ITEM_SUBMITTED' => 'بند بانتظار المراجعة',
    'PLAN_ITEM_APPROVED' => 'قُبل بند المشروع',
    'PLAN_ITEM_REJECTED' => 'رُفض بند المشروع',
    'HR_REQUEST_SUBMITTED' => 'طلب بانتظار اعتمادك',
    'HR_REQUEST_APPROVED' => 'اعتُمد طلبك',
    'HR_REQUEST_REJECTED' => 'رُفض طلبك',
    'HR_REQUEST_CANCELLED' => 'أُلغي طلبك',
    'HR_OVERTIME_PENDING' => 'ساعات إضافية بانتظار اعتمادك',
    'HR_DEVICE_PENDING' => 'طلب ربط هاتف بانتظار موافقتك',
    'HR_DEVICE_APPROVED' => 'رُبط هاتفك',
    'HR_DEVICE_REJECTED' => 'رُفض ربط هاتفك',
    'HR_DEVICE_REMOVED' => 'رُبط هاتفك بحساب آخر',
    'HR_PUNCH_PENDING' => 'بصمة بانتظار موافقتك',
    'HR_PUNCH_APPROVED' => 'اعتُمدت بصمتك',
    'HR_PUNCH_REJECTED' => 'رُفض تسجيل حضورك',
    'HR_PUNCH_MISSING' => 'بصمة ناقصة',
    'HR_FACE_RESET' => 'أُعيد ضبط بصمة الوجه',
    'HR_PUNCH_FACE_REJECTED' => 'لم تُطابق بصمة الوجه',
    'HR_SITE_LEFT' => 'موظف غادر موقع البصمة',
    'HR_SITE_BACK' => 'موظف عاد إلى موقع البصمة',
    'HR_SITE_LOCATION_OFF' => 'موقع هاتف موظف مغلق',
    'HR_SITE_NO_CONTACT' => 'انقطع الاتصال بهاتف موظف',
    'HR_SITE_CONTACT_BACK' => 'عاد الاتصال بهاتف موظف',
    'HR_SITE_MOCK' => 'موقع مزيّف على هاتف موظف',
    'WORKFLOW_PENDING' => 'طلب بانتظار موافقتك',
    'WORKFLOW_APPROVED' => 'تمت الموافقة على طلبك',
    'WORKFLOW_REJECTED' => 'رُفض طلبك',
    'WORKFLOW_COMPLETE_PENDING' => 'مستند بانتظار الإكمال',
    'WORKFLOW_STALLED' => 'طلب متوقف بلا معتمِد',
    'SCM_ORDER_DRAFTED' => 'أمر شراء جديد',
    'SCM_RECEIPT_ASSIGNED' => 'أمر استلام مُسند إليك',
    'SCM_RECEIPT_VARIANCE' => 'فرق في الاستلام',
    'MEETING_SCHEDULED' => 'اجتماع جديد',
    'MEETING_RESCHEDULED' => 'تغيّر موعد اجتماع',
    'MEETING_CANCELLED' => 'أُلغي اجتماع',
    'MEETING_REMINDER' => 'تذكير باجتماع',
    'CRM_INSPECTION_ASSIGNED' => 'معاينة مُسندة إليك',
    'CRM_INSPECTION_CANCELLED' => 'أُلغيت معاينة',
    'CRM_FOLLOW_UP_DUE' => 'متابعة مستحقة',
    'TASK_ASSIGNED' => 'مهمة جديدة',
    'TASK_COMPLETED' => 'انتهت مهمة',
    _ => 'إشعار',
  };
}

class NotificationInbox {
  const NotificationInbox({
    required this.items,
    required this.total,
    required this.unreadCount,
    required this.page,
    required this.size,
  });

  factory NotificationInbox.fromJson(Map<String, dynamic> json) =>
      NotificationInbox(
        items: (json['items'] as List? ?? const [])
            .whereType<Map>()
            .map(
              (item) =>
                  AppNotification.fromJson(Map<String, dynamic>.from(item)),
            )
            // HR is not part of this app: its notifications stay on the web.
            .where((item) => !item.kind.startsWith('HR_'))
            .toList(growable: false),
        total: (json['total'] as num?)?.toInt() ?? 0,
        unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
        page: (json['page'] as num?)?.toInt() ?? 0,
        size: (json['size'] as num?)?.toInt() ?? 20,
      );

  final List<AppNotification> items;
  final int total;
  final int unreadCount;
  final int page;
  final int size;
}
