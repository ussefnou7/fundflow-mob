import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/network/api_client.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/features/custody/data/custody_repository.dart';
import 'package:fundflow_mob/features/custody/domain/custody_models.dart';
import 'package:fundflow_mob/features/custody/presentation/custody_ledger.dart';

LedgerItem _line({String? sourceType, String status = 'APPROVED'}) =>
    LedgerItem(
      id: 'e-1',
      ownerId: 'user-1',
      ownerName: 'أحمد محمد',
      centerId: 'site-1',
      center: 'مشروع العاصمة',
      categoryId: 'category-1',
      category: 'خامات',
      entryDate: '2026-12-09',
      amount: '2000.00',
      description: 'فاتورة شراء نقدي CP-26/0001',
      contractor: 'فاتورة',
      approval: 'اعتماد تلقائي',
      settlement: 'غير مصفّى',
      kind: LedgerKind.expense,
      status: status,
      evidenceType: 'INVOICE',
      version: 1,
      sourceType: sourceType,
    );

class _Repo extends CustodyRepository {
  _Repo(this.item) : super(ApiClient(dio: Dio(), cookieJar: CookieJar()));
  final LedgerItem item;

  @override
  Future<LedgerItem> expense(String id) async => item;
}

Future<void> _open(WidgetTester tester, LedgerItem item) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 1400);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showLedgerDetail(
                context,
                item: item,
                repository: _Repo(item),
                actions: const LedgerReviewActions(
                  canReview: true,
                  canReject: true,
                  canCorrect: true,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a hand-entered invoice line keeps every review action', (
    tester,
  ) async {
    await _open(tester, _line());
    expect(find.text('المصدر'), findsNothing);
    expect(find.text('تعديل البند'), findsOneWidget);
    expect(find.text('تصحيح إداري'), findsOneWidget);
    expect(find.text('رفض البند'), findsOneWidget);
  });

  testWidgets('a cash invoice line is rejected, never edited alone', (
    tester,
  ) async {
    await _open(tester, _line(sourceType: 'CASH_PURCHASE'));
    expect(find.text('المصدر'), findsOneWidget);
    expect(find.textContaining('فاتورة نقدية'), findsOneWidget);
    expect(find.text('تعديل البند'), findsNothing);
    expect(find.text('تصحيح إداري'), findsNothing);
    expect(find.text('رفض البند'), findsOneWidget);
    expect(find.text('تعليم Snag'), findsOneWidget);
  });

  testWidgets('a cash invoice line waiting for its chain has no actions', (
    tester,
  ) async {
    await _open(tester, _line(sourceType: 'CASH_PURCHASE', status: 'PENDING'));
    expect(find.textContaining('يُقرَّر مع اعتماد المستند'), findsOneWidget);
    expect(find.text('إجراءات المراجعة'), findsNothing);
  });
}
