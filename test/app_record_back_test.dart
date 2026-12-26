import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/navigation/app_page_route.dart';
import 'package:fundflow_mob/core/navigation/app_record_back.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/core/widgets/app_dialogs.dart';
import 'package:fundflow_mob/core/widgets/app_screen.dart';

// Back closes the visible record only; one left open on a hidden page waits.
void main() {
  testWidgets('a hidden page keeps its open record out of the back', (
    tester,
  ) async {
    final controller = AppRecordBackController();
    addTearDown(controller.dispose);
    var closed = 0;
    // Shows the page holding the record, or hides it as the shell does.
    Widget page({required bool visible, bool open = true}) => MaterialApp(
      home: AppRecordBackScope(
        controller: controller,
        child: TickerMode(
          enabled: visible,
          child: open
              ? AppRecordBack(onBack: () => closed++, child: const Text('سجل'))
              : const Text('القائمة'),
        ),
      ),
    );

    await tester.pumpWidget(page(visible: true));
    expect(controller.closeLatest(), isTrue);
    expect(closed, 1);

    await tester.pumpWidget(page(visible: false));
    expect(controller.closeLatest(), isFalse);

    await tester.pumpWidget(page(visible: true));
    expect(controller.hasOpenRecord, isTrue);
    await tester.pumpWidget(page(visible: true, open: false));
    expect(controller.hasOpenRecord, isFalse);
    expect(closed, 1);
  });

  // With no arrow, the swipe is the only way off a page on an iPhone.
  for (final changed in [false, true]) {
    testWidgets(
      'an iPhone edge swipe leaves a page, unsaved entries: $changed',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            // The app is RTL above its routes, as in main.dart.
            builder: (_, child) =>
                Directionality(textDirection: TextDirection.rtl, child: child!),
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                  AppPageRoute<void>(
                    builder: (_) => AppUnsavedGuard(
                      changed: changed,
                      child: const AppDetailScaffold(
                        title: 'مستند',
                        body: SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
                child: const Text('فتح'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('فتح'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('رجوع'), findsNothing);

        final width =
            tester.view.physicalSize.width / tester.view.devicePixelRatio;
        await tester.timedDragFrom(
          Offset(width - 5, 300),
          Offset(-width * .7, 0),
          const Duration(milliseconds: 300),
        );
        await tester.pumpAndSettle();
        if (changed) {
          expect(find.text('الخروج دون حفظ'), findsOneWidget);
          await tester.tap(find.text('خروج دون حفظ'));
          await tester.pumpAndSettle();
        }
        expect(find.text('مستند'), findsNothing);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }
}
