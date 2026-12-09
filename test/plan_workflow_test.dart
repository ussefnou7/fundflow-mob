import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/features/plans/domain/plan_models.dart';
import 'package:fundflow_mob/features/plans/presentation/plan_form.dart';

void main() {
  test('uses existing permissions and assignment for planning actions', () {
    final plan = ProjectPlan.fromJson({
      'id': 'plan',
      'costCenterId': 'center',
      'projectCode': '001',
      'projectName': 'المشروع',
      'startDate': '2026-12-01',
      'endDate': '2026-12-31',
      'engineerUserId': 'engineer',
      'qcUserId': 'qc',
      'status': 'DRAFTED',
      'version': 0,
      'metrics': {
        for (final key in [
          'total',
          'done',
          'underReview',
          'rejected',
          'overdue',
          'onTime',
          'late',
          'progress',
        ])
          key: 0,
      },
    });
    const engineer = PlanAccess({
      'PROJECT_PLAN_SELF_VIEW',
      'PROJECT_PLAN_SUBMIT',
    }, 'engineer');
    const qc = PlanAccess({
      'PROJECT_PLAN_VIEW',
      'PROJECT_PLAN_QC_REVIEW',
    }, 'qc');
    const manager = PlanAccess({
      'PROJECT_PLAN_VIEW',
      'PROJECT_PLAN_MANAGE',
    }, 'manager');

    expect(engineer.canView && engineer.canWork(plan), isTrue);
    expect(engineer.manage || engineer.canReview(plan), isFalse);
    expect(qc.canView && qc.canReview(plan), isTrue);
    expect(qc.manage || qc.canWork(plan), isFalse);
    expect(manager.canView && manager.manage && manager.canWork(plan), isTrue);
    expect(manager.canReview(plan), isFalse);
    expect(const PlanAccess({}, 'engineer').canView, isFalse);
    expect(
      const PlanAccess({'PROJECT_PLAN_QC_REVIEW'}, 'other-qc').canReview(plan),
      isFalse,
    );
  });

  testWidgets('requires positive days and saves an item without dates', (
    tester,
  ) async {
    PlanJson? saved;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPlanForm(
                context,
                title: 'بند جديد',
                fields: [
                  const PlanField(
                    'durationDays',
                    'عدد الأيام',
                    type: PlanFieldType.duration,
                    required: true,
                  ),
                  ...planDates(null, null, required: false),
                ],
                save: (fields) async => saved = fields,
              ),
              child: const Text('إضافة بند'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('إضافة بند'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(find.text('الحقل مطلوب'), findsOneWidget);
    expect(saved, isNull);

    await tester.enterText(find.byType(TextFormField), '٠');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(find.text('أدخل عدد أيام صحيحًا أكبر من صفر'), findsOneWidget);
    expect(saved, isNull);

    await tester.enterText(find.byType(TextFormField), '٤');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(saved, {'durationDays': 4, 'startDate': null, 'endDate': null});
    expect(find.text('بند جديد'), findsNothing);
  });
}
