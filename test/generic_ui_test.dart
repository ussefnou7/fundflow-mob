import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/format/app_value.dart';
import 'package:fundflow_mob/core/network/api_error.dart';
import 'package:fundflow_mob/core/network/app_error_text.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/core/widgets/app_buttons.dart';
import 'package:fundflow_mob/core/widgets/app_hero.dart';
import 'package:fundflow_mob/core/widgets/app_text_field.dart';
import 'package:fundflow_mob/core/widgets/app_toast.dart';
import 'package:fundflow_mob/core/widgets/monetizer_loader.dart';
import 'package:fundflow_mob/features/notifications/domain/notification_models.dart';

Widget _app(Widget child) => MaterialApp(
  theme: AppTheme.light(),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      body: Padding(padding: const EdgeInsets.all(16), child: child),
    ),
  ),
);

void main() {
  group('AppValue', () {
    test('money keeps every digit and groups thousands', () {
      expect(
        const AppValue.money('1234567890123.5').display,
        '1,234,567,890,123.50',
      );
      expect(const AppValue.money('-640').display, '-640.00');
      expect(const AppValue.money('12,500.756').display, '12,500.75');
      expect(const AppValue.money('5', currency: 'EGP').unit, 'EGP');
      expect(const AppValue.money('5', currency: '').unit, isNull);
    });

    test('count, percent, text and date format themselves', () {
      expect(const AppValue.count(12500, unit: 'بند').spoken, '12,500 بند');
      expect(const AppValue.percent(62.4).display, '62');
      expect(const AppValue.percent(62.45, digits: 1).unit, '%');
      expect(const AppValue.text('نشط').numeric, isNull);
      expect(AppValue.date('2026-12-06').display, '06/12/2026');
      expect(AppValue.date('غير محدد').display, 'غير محدد');
    });
  });

  test('errors without Arabic text never reach the user', () {
    expect(appErrorText(const ApiError('الرصيد لا يكفي')), 'الرصيد لا يكفي');
    expect(appErrorText(TypeError()), appGenericError);
    expect(appErrorText('Bad state: No element'), appGenericError);
    expect(appErrorText('Exception: تعذر الحفظ'), 'تعذر الحفظ');
  });

  testWidgets('primary button runs once while busy and keeps its size', (
    tester,
  ) async {
    var runs = 0;
    final done = Completer<void>();
    await tester.pumpWidget(
      _app(
        AppPrimaryButton(
          label: 'حفظ',
          onPressed: () {
            runs++;
            return done.future;
          },
        ),
      ),
    );
    final before = tester.getSize(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(runs, 1);
    expect(find.byType(MonetizerLoader), findsOneWidget);
    expect(tester.getSize(find.byType(FilledButton)), before);
    done.complete();
    await tester.pumpAndSettle();
    expect(find.byType(MonetizerLoader), findsNothing);
  });

  testWidgets('hero hides every figure behind the eye', (tester) async {
    await tester.pumpWidget(
      _app(
        const AppHero(
          label: 'الرصيد الحالي',
          value: AppValue.money('17500'),
          concealable: true,
          animate: false,
          metrics: [AppMetric('وارد معلّق', AppValue.money('2500'))],
        ),
      ),
    );
    expect(find.textContaining('17,500', findRichText: true), findsOneWidget);
    await tester.tap(find.byTooltip('إخفاء المبالغ'));
    await tester.pump();
    expect(find.textContaining('17,500', findRichText: true), findsNothing);
    expect(find.textContaining('2,500', findRichText: true), findsNothing);
    expect(find.text('••••••', findRichText: true), findsNWidgets(2));
  });

  testWidgets('text field marks required labels and clears', (tester) async {
    final controller = TextEditingController(text: 'abc');
    await tester.pumpWidget(
      _app(
        AppTextField(label: 'الاسم', required: true, controller: controller),
      ),
    );
    expect(find.text('الاسم *', findRichText: true), findsOneWidget);
    await tester.tap(find.byTooltip('مسح'));
    await tester.pump();
    expect(controller.text, isEmpty);
    expect(find.byTooltip('مسح'), findsNothing);
  });

  testWidgets('toast shows, then removes itself', (tester) async {
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showAppToast(context, 'تم الحفظ'),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('تم الحفظ'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.text('تم الحفظ'), findsNothing);
  });

  testWidgets('a multi-line field with a text keyboard does not crash', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const AppTextField(
          label: 'الوصف',
          maxLines: 3,
          keyboardType: TextInputType.text,
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.keyboardType, TextInputType.multiline);
    expect(field.textInputAction, TextInputAction.newline);
  });

  test('a push and an inbox row point at the same record', () {
    final push = NotificationTarget.fromData('WORKFLOW_PENDING', {
      'companyId': 'c-2',
      'targetType': 'PURCHASE_ORDER',
      'targetId': 'po-1',
      'planId': '',
    });
    expect(push.companyId, 'c-2');
    expect(push.targetType, 'PURCHASE_ORDER');
    expect(push.targetId, 'po-1');
    expect(push.planId, isNull);
    final row = AppNotification.fromJson({
      'id': 'n-1',
      'kind': 'CONTRACTOR_EXTRACT_SUBMITTED',
      'companyId': 'c-1',
      'companyName': 'سكاي هاوس',
      'contractorExtractId': 'ex-9',
      'expenseId': null,
    });
    expect(row.target.contractorExtractId, 'ex-9');
    expect(row.target.expenseId, isNull);
    expect(row.target.companyId, 'c-1');
  });
}
