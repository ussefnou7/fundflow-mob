import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/core/widgets/app_date_picker.dart';

void main() {
  testWidgets('an empty date opens on today and «اليوم» picks it', (
    tester,
  ) async {
    String value = '';
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => AppDateField(
                label: 'التاريخ',
                value: value,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
                onChanged: (v) => setState(() => value = v),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(AppDateField));
    await tester.pumpAndSettle();

    final now = DateTime.now();
    final picker = tester.widget<DatePickerDialog>(
      find.byType(DatePickerDialog),
    );
    expect(picker.initialDate, DateTime(now.year, now.month, now.day));
    expect(find.textContaining('2100'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('date-picker-today')));
    await tester.pumpAndSettle();
    String two(int n) => n.toString().padLeft(2, '0');
    expect(value, '${now.year}-${two(now.month)}-${two(now.day)}');
  });
}
