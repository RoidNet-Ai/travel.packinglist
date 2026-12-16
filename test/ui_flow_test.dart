import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_packinglist/ads/banner_ad_bar.dart';
import 'package:travel_packinglist/main.dart';
import 'package:travel_packinglist/packing.dart';
import 'package:travel_packinglist/upgrade/iap_config.dart';
import 'package:travel_packinglist/upgrade/upgrade_screen.dart';

/// Guards for Muhammad's 2026-12-15 feedback: step-by-step UI, the banner
/// directly above the bottom bar, a rewarded entry he can actually see
/// before the free templates run out, and the welcome discount behind the
/// first paywall. Each one failed silently before, so each one is pinned.
class FakeOffers implements StoreOffers {
  @override
  bool get configured => true;
  int reads = 0;
  static UpgradeOffer offer(String id, String price) => UpgradeOffer(
    productId: id,
    priceLabel: price,
    purchase: () async => false,
    restore: () async => false,
  );
  @override
  Future<UpgradeOffer?> find(String productId) async => null;
  @override
  Future<List<UpgradeOffer>> findAll() async {
    reads++;
    return [
      offer(IapConfig.weeklyId, 'WEEK'),
      offer(IapConfig.monthlyId, 'MONTH'),
      offer(IapConfig.yearlyId, 'YEAR'),
      offer(IapConfig.yearlyDiscountId, 'DISC-YEAR'),
      offer(IapConfig.lifetimeId, 'LIFE'),
      offer(IapConfig.lifetimeDiscountId, 'DISC-LIFE'),
    ];
  }
}

Future<Packing> pumpApp(
  WidgetTester tester, {
  bool ar = false,
  Future<bool> Function()? rewardedShow,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({'arabic': ar});
  final prefs = await SharedPreferences.getInstance();
  await prefs.clear();
  await prefs.setBool('arabic', ar);
  final model = Packing(prefs);
  await tester.pumpWidget(PackingApp(model: model, rewardedShow: rewardedShow));
  await tester.pumpAndSettle();
  return model;
}

void main() {
  testWidgets('banner sits directly above the bottom navigation bar', (
    tester,
  ) async {
    await pumpApp(tester);
    final banner = find.byType(BannerAdBar);
    final nav = find.byKey(const ValueKey('main-nav'));
    expect(banner, findsOneWidget);
    expect(nav, findsOneWidget);
    // Unloaded, the banner is zero-height and flush with the bar's top:
    // above it, never under or behind it, and no empty box left behind.
    expect(tester.getSize(banner).height, 0);
    expect(
      tester.getRect(banner).bottom,
      lessThanOrEqualTo(tester.getRect(nav).top + 0.5),
    );
    expect(tester.getRect(nav).bottom, 844);
    // Source guard, so a refactor cannot quietly swap the order back.
    final src = File('lib/main.dart').readAsStringSync();
    final shell = src.substring(src.indexOf('bottomNavigationBar:'));
    expect(
      shell.indexOf('BannerAdBar'),
      lessThan(shell.indexOf('NavigationBar(')),
      reason: 'Column[Banner, NavigationBar] is the contract',
    );
  });

  testWidgets('step one is named, counted and offers the rewarded video', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.byKey(const ValueKey('step-indicator')), findsOneWidget);
    expect(find.text('Choose the trip'), findsOneWidget);
    expect(find.text('Review the items'), findsOneWidget);
    expect(find.text('Pack the bag'), findsOneWidget);
    expect(find.text('3 of 8 templates free, 5 locked'), findsOneWidget);
    // Visible before the free templates run out, not buried in a paywall.
    expect(find.byKey(const ValueKey('rewarded-card')), findsOneWidget);
    expect(find.text('Watch a video, unlock a template'), findsOneWidget);
    // A free template moves to step two.
    await tester.tap(find.byKey(const ValueKey('template-beach')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Step 2:'), findsOneWidget);
    expect(find.byKey(const ValueKey('step-next')), findsOneWidget);
  });

  testWidgets('rewarded success opens one locked template and keeps it', (
    tester,
  ) async {
    final model = await pumpApp(tester, rewardedShow: () async => true);
    await tester.tap(find.byKey(const ValueKey('rewarded-button')));
    await tester.pumpAndSettle();
    expect(find.text('4 of 8 templates free, 4 locked'), findsOneWidget);
    expect(find.byKey(const ValueKey('rewarded-message')), findsOneWidget);
    expect(
      model.prefs.getStringList('rewarded_templates'),
      contains('syria'),
      reason: 'the first locked template is the one the video opens',
    );
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('rewarded failure opens nothing and says so', (tester) async {
    final model = await pumpApp(tester, rewardedShow: () async => false);
    await tester.tap(find.byKey(const ValueKey('rewarded-button')));
    await tester.pumpAndSettle();
    expect(find.text('3 of 8 templates free, 5 locked'), findsOneWidget);
    expect(find.textContaining('did not finish'), findsWidgets);
    expect(model.prefs.getStringList('rewarded_templates'), isNull);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('closing the first paywall reveals the welcome discount once', (
    tester,
  ) async {
    final offers = FakeOffers();
    final prompt = UpgradePrompt(offers);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Column(
              children: [
                TextButton(
                  onPressed: () => prompt.finishOnboarding(context, ar: false),
                  child: const Text('onboard'),
                ),
                TextButton(
                  onPressed: () => prompt.openLockedFeature(context, ar: false),
                  child: const Text('locked'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('onboard'));
    await tester.pumpAndSettle();
    // First sheet: regular plans only, discount prices nowhere on it.
    expect(find.text('YEAR'), findsOneWidget);
    expect(find.text('DISC-YEAR'), findsNothing);
    expect(find.text('DISC-LIFE'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('paywall-continue-free')));
    await tester.pumpAndSettle();
    // Closing it reveals the welcome sheet with both discount products.
    expect(find.text('Special welcome offer'), findsOneWidget);
    expect(find.text('DISC-YEAR'), findsOneWidget);
    expect(find.text('DISC-LIFE'), findsOneWidget);
    expect(find.text('WEEK'), findsNothing);
    expect(find.byKey(const ValueKey('welcome-restore')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('welcome-continue-free')));
    await tester.pumpAndSettle();
    expect(find.text('onboard'), findsOneWidget);
    // Onboarding paywall never repeats, and neither does the welcome sheet.
    await tester.tap(find.text('onboard'));
    await tester.pumpAndSettle();
    expect(offers.reads, 1);
    expect(find.text('Special welcome offer'), findsNothing);
    await tester.tap(find.text('locked'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('paywall-close')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('paywall-close')));
    await tester.pumpAndSettle();
    expect(find.text('Special welcome offer'), findsNothing);
    expect(find.text('locked'), findsOneWidget);
  });

  testWidgets('subscribers never see the paywall or the welcome sheet', (
    tester,
  ) async {
    final offers = FakeOffers();
    final prompt = UpgradePrompt(offers, isPro: () => true);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => prompt.finishOnboarding(context, ar: false),
              child: const Text('onboard'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('onboard'));
    await tester.pumpAndSettle();
    expect(offers.reads, 0);
    expect(find.text(IapConfig.titleEn), findsNothing);
  });

  testWidgets('settings is one tap away and switches language', (tester) async {
    await pumpApp(tester, ar: true);
    await tester.tap(find.byKey(const ValueKey('nav-settings')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-language')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-restore')), findsOneWidget);
    expect(find.textContaining('1.0.3'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('settings-language')));
    await tester.pumpAndSettle();
    expect(find.text('Language'), findsOneWidget);
  });

  test('settings version label matches pubspec', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('version: $appVersionLabel+'));
  });
}
