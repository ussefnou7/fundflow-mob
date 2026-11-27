import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';
import 'package:fundflow_mob/core/widgets/app_swipe_action.dart';
import 'package:fundflow_mob/features/custody/presentation/custody_widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

void main() {
  setUpAll(_loadFonts);

  testWidgets('swiping a row reveals a safe review action', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    var opened = false;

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
                  title: 'طلبات الموافقة',
                  subtitle: 'اسحب الطلب لفتحه ومراجعته سريعاً',
                ),
                const SizedBox(height: AppSpace.md),
                AppSwipeAction(
                  key: const ValueKey('swipe-wrapper'),
                  dismissKey: const ValueKey('approval-row-demo'),
                  onAction: () => opened = true,
                  child: const _ApprovalPreview(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final center = tester.getCenter(
      find.byKey(const ValueKey('swipe-wrapper')),
    );
    final gesture = await tester.startGesture(center);
    await gesture.moveBy(const Offset(-40, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-110, 0));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('فتح ومراجعة'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/phase5_swipe_action_390x844.png'),
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(opened, isTrue);
    expect(find.byKey(const ValueKey('approval-row-demo')), findsOneWidget);
  });
}

class _ApprovalPreview extends StatelessWidget {
  const _ApprovalPreview();

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      side: BorderSide(color: context.tokens.line),
    ),
    child: const Padding(
      padding: EdgeInsets.all(AppSpace.md),
      child: Row(
        children: [
          CircleAvatar(child: Icon(LucideIcons.fileCheck2, size: 19)),
          SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'طلب شراء PR-1024',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                Text('مقدم من أحمد محمد · 12,500.00 ج.م'),
              ],
            ),
          ),
        ],
      ),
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
