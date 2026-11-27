import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/core/widgets/app_table.dart';
import 'package:fundflow_mob/features/custody/presentation/custody_widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

void main() {
  setUpAll(_loadFonts);

  testWidgets('empty and error states explain the next action visually', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        locale: const Locale('ar'),
        home: Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(AppSpace.md),
              children: [
                const PageHeader(
                  title: 'حالات واضحة',
                  subtitle: 'رسالة قصيرة وخطوة تالية بدل الشاشة الصامتة',
                ),
                const SizedBox(height: AppSpace.sm),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    border: Border.all(
                      color: AppTokens.forBrand(FundFlowBrand.evergreen).line,
                    ),
                  ),
                  child: AppEmptyState(
                    icon: LucideIcons.receiptText,
                    title: 'لا توجد حركات بعد',
                    message: 'أول حركة تضيفها ستظهر هنا ويمكنك متابعتها فوراً.',
                    action: FilledButton.icon(
                      onPressed: () {},
                      icon: const Icon(LucideIcons.plus, size: 17),
                      label: const Text('إضافة حركة'),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                MessagePanel(
                  message: 'Exception: تعذّر الاتصال بالخادم حالياً.',
                  onRetry: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Exception:'), findsNothing);
    expect(find.text('إضافة حركة'), findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/phase4_visual_states_390x844.png'),
    );
  });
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
