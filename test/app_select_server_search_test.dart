import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/core/widgets/app_select.dart';

void main() {
  // A server search gets every keystroke, and the menu shows the reply as is,
  // even an option whose label does not contain the typed text (a code match).
  testWidgets(
    'a server-searched select passes the text on and keeps the reply unfiltered',
    (tester) async {
      final searched = <String>[];
      var options = const [
        AppSelectOption(value: 'p1', label: 'برج النخيل', subtitle: 'PRJ-1'),
      ];
      late StateSetter rebuild;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                return AppSelect<String>(
                  label: 'مشروع السلفة',
                  options: options,
                  onChanged: (_) {},
                  onSearch: searched.add,
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('اختر…'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'PRJ-2');
      rebuild(
        () => options = const [
          AppSelectOption(
            value: 'p2',
            label: 'مجمع الياسمين',
            subtitle: 'PRJ-2',
          ),
        ],
      );
      await tester.pumpAndSettle();

      expect(searched, ['PRJ-2']);
      expect(find.text('مجمع الياسمين'), findsOneWidget);
      expect(find.text('برج النخيل'), findsNothing);
    },
  );
}
