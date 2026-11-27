import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fundflow_mob/core/navigation/app_page_route.dart';
import 'package:fundflow_mob/core/theme/app_theme.dart';

void main() {
  setUpAll(_loadFonts);

  testWidgets('page transition carries shared content into the detail page', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const _MotionApp());
    await tester.tap(find.text('شركة النور للمقاولات'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(find.byType(Hero), findsWidgets);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/phase3_hero_motion_390x844.png'),
    );
    await tester.pumpAndSettle();
    expect(find.text('تفاصيل المعاينة'), findsOneWidget);
  });

  testWidgets('shared motion is disabled when reduced motion is requested', (
    tester,
  ) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Builder(
          builder: (context) {
            expect(AppMotion.duration(context, AppMotion.enter), Duration.zero);
            return const SizedBox();
          },
        ),
      ),
    );
  });
}

class _MotionApp extends StatelessWidget {
  const _MotionApp();

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    home: const _MotionList(),
  );
}

class _MotionList extends StatelessWidget {
  const _MotionList();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('المعاينات')),
    body: ListView(
      padding: const EdgeInsets.all(AppSpace.md),
      children: [
        const Text(
          'حركة مترابطة وهادئة',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 18),
        Card(
          child: ListTile(
            onTap: () => Navigator.of(
              context,
            ).push(AppPageRoute(builder: (_) => const _MotionDetail())),
            leading: const CircleAvatar(child: Icon(Icons.apartment_rounded)),
            title: const Hero(
              tag: 'motion-customer',
              child: Material(
                color: Colors.transparent,
                child: Text(
                  'شركة النور للمقاولات',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
            subtitle: const Text('معاينة اليوم · ١٠:٣٠ ص'),
          ),
        ),
      ],
    ),
  );
}

class _MotionDetail extends StatelessWidget {
  const _MotionDetail();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leadingWidth: 72,
      leading: TextButton(
        onPressed: () => Navigator.maybePop(context),
        child: const Text('رجوع'),
      ),
      title: const Text('تفاصيل المعاينة'),
    ),
    body: Padding(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Hero(
            tag: 'motion-customer',
            child: Material(
              color: Colors.transparent,
              child: Text(
                'شركة النور للمقاولات',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'البيانات الأساسية تظهر فوراً، ثم تكتمل التفاصيل بهدوء.',
            style: TextStyle(color: context.tokens.muted, height: 1.6),
          ),
        ],
      ),
    ),
  );
}

Future<void> _loadFonts() async {
  final cairo = FontLoader('Cairo')
    ..addFont(rootBundle.load('assets/fonts/Cairo.ttf'));
  await cairo.load();
}
