import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/core/widgets/app_sheet.dart';
import 'package:fundflow_mob/features/custody/presentation/custody_widgets.dart';

void main() {
  setUpAll(_loadFonts);

  testWidgets('primary actions provide haptics and explicit save states', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final platformCalls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          platformCalls.add(call);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );

    // Keep the loader still for a deterministic visual comparison.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    var pressed = false;
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(AppSpace.md),
                children: [
                  const PageHeader(
                    title: 'رد الفعل على اللمس',
                    subtitle: 'كل حالة تقول بوضوح ما يحدث',
                  ),
                  const SizedBox(height: 18),
                  _StateCard(
                    label: 'جاهز',
                    child: AppSheetActions(
                      primaryLabel: 'حفظ البيانات',
                      onPrimary: () => pressed = true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const _StateCard(
                    label: 'أثناء الإرسال',
                    child: AppSheetActions(
                      primaryLabel: 'حفظ البيانات',
                      busy: true,
                      onPrimary: null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const _StateCard(
                    label: 'تم بنجاح',
                    child: AppSheetActions(
                      primaryLabel: 'حفظ البيانات',
                      success: true,
                      onPrimary: null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('حفظ البيانات').first);
    await tester.pump(const Duration(milliseconds: 200));
    expect(pressed, isTrue);
    expect(
      platformCalls.any(
        (call) =>
            call.method == 'HapticFeedback.vibrate' &&
            call.arguments == 'HapticFeedbackType.lightImpact',
      ),
      isTrue,
    );
    expect(find.text('جارٍ الحفظ…'), findsOneWidget);
    expect(find.text('تم الحفظ'), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image));
    await tester.runAsync(
      () => precacheImage(image.image, tester.element(find.byType(Image))),
    );
    await tester.pump();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/phase2_touch_feedback_390x844.png'),
    );
  });
}

class _StateCard extends StatelessWidget {
  const _StateCard({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpace.md),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      border: Border.all(color: context.tokens.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: TextStyle(
            color: context.tokens.muted,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        child,
      ],
    ),
  );
}

Future<void> _loadFonts() async {
  final cairo = FontLoader('Cairo')
    ..addFont(rootBundle.load('assets/fonts/Cairo.ttf'));
  final lucide = FontLoader('packages/lucide_icons_flutter/Lucide')
    ..addFont(
      rootBundle.load('packages/lucide_icons_flutter/assets/lucide.ttf'),
    );
  await Future.wait([cairo.load(), lucide.load()]);
}
