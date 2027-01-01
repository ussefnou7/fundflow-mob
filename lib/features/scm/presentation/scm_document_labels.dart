import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/widgets/app_table.dart';
import '../domain/scm_models.dart';

/// How each purchasing document type reads on screen and in the workflow.
extension ScmDocumentKindLabels on ScmDocumentKind {
  /// The list screen's title.
  String get listTitle => switch (this) {
    ScmDocumentKind.requests => 'طلبات الشراء',
    ScmDocumentKind.orders => 'أوامر الشراء',
    ScmDocumentKind.receipts => 'أوامر الاستلام',
    ScmDocumentKind.cashPurchases => 'الفواتير النقدية',
  };

  /// One document of the type.
  String get documentTitle => switch (this) {
    ScmDocumentKind.requests => 'طلب شراء',
    ScmDocumentKind.orders => 'أمر شراء',
    ScmDocumentKind.receipts => 'أمر استلام',
    ScmDocumentKind.cashPurchases => 'فاتورة نقدية',
  };

  IconData get icon => switch (this) {
    ScmDocumentKind.requests => LucideIcons.clipboardList,
    ScmDocumentKind.orders => LucideIcons.fileCheck2,
    ScmDocumentKind.receipts => LucideIcons.packageCheck,
    ScmDocumentKind.cashPurchases => LucideIcons.receiptText,
  };

  /// The document type code the approval engine knows.
  String get workflowDocType => switch (this) {
    ScmDocumentKind.requests => 'PURCHASE_REQUEST',
    ScmDocumentKind.orders => 'PURCHASE_ORDER',
    ScmDocumentKind.receipts => 'RECEIPT',
    ScmDocumentKind.cashPurchases => 'CASH_PURCHASE',
  };

  /// The statuses the server can filter this type by, in life-cycle order.
  List<String> get statuses => switch (this) {
    ScmDocumentKind.requests => const [
      'DRAFT',
      'SUBMITTED',
      'APPROVED',
      'REJECTED',
      'CANCELLED',
    ],
    ScmDocumentKind.orders => const [
      'DRAFT',
      'SUBMITTED',
      'APPROVED',
      'PARTIALLY_RECEIVED',
      'RECEIVED',
      'CLOSED',
      'REJECTED',
      'CANCELLED',
    ],
    ScmDocumentKind.receipts => const [
      'DRAFT',
      'SUBMITTED',
      'CONFIRMED',
      'CANCELLED',
    ],
    ScmDocumentKind.cashPurchases => const ['PENDING', 'POSTED', 'REJECTED'],
  };
}

/// The Arabic name of a purchasing status.
String scmStatusLabel(String status) => switch (status) {
  'DRAFT' => 'مسودة',
  'SUBMITTED' || 'PENDING' => 'بانتظار الموافقة',
  'APPROVED' => 'معتمد',
  'PARTIALLY_RECEIVED' => 'استلام جزئي',
  'RECEIVED' => 'تم الاستلام',
  'CONFIRMED' => 'مؤكد',
  'POSTED' => 'مرحّل',
  'CLOSED' => 'مغلق',
  'REJECTED' => 'مرفوض',
  'CANCELLED' => 'ملغي',
  'REVERSED' => 'معكوس',
  'EXECUTED' => 'نافذ',
  _ => status,
};

/// A purchasing status in the colour of what it means.
class ScmStatusTag extends StatelessWidget {
  const ScmStatusTag(this.status, {super.key});

  final String status;

  /// Waiting reads as a warning, partial receipt as information.
  @override
  Widget build(BuildContext context) => AppTag(
    scmStatusLabel(status),
    tone: switch (status) {
      'APPROVED' ||
      'CONFIRMED' ||
      'POSTED' ||
      'RECEIVED' ||
      'EXECUTED' => AppTone.success,
      'REJECTED' || 'CANCELLED' => AppTone.danger,
      'SUBMITTED' || 'PENDING' => AppTone.warning,
      'PARTIALLY_RECEIVED' => AppTone.info,
      _ => AppTone.neutral,
    },
  );
}
