import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:travel_packinglist/upgrade/iap_config.dart';
import 'package:travel_packinglist/upgrade/upgrade_screen.dart';

class TestOffers implements StoreOffers {
  @override
  bool get configured => result != null;
  TestOffers(this.result);
  final UpgradeOffer? result;
  int reads = 0;
  @override
  Future<UpgradeOffer?> find(String productId) async => result;
  @override
  Future<List<UpgradeOffer>> findAll() async {
    reads++;
    return result == null ? const [] : [result!];
  }
}

void main() {
  for (final available in [false, true]) {
    testWidgets('optional final onboarding offer; available=$available', (
      tester,
    ) async {
      final offers = TestOffers(
        available
            ? UpgradeOffer(
                productId: IapConfig.lifetimeId,
                priceLabel: 'TEST',
                purchase: () async => false,
                restore: () async => false,
              )
            : null,
      );
      final prompt = UpgradePrompt(offers);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => prompt.finishOnboarding(context, ar: false),
                child: const Text('Check item'),
              ),
            ),
          ),
        ),
      );
      expect(offers.reads, 0);
      await tester.tap(find.text('Check item'));
      await tester.pumpAndSettle();
      expect(offers.reads, 1);
      if (available) {
        expect(find.text('Unlock TEST'), findsOneWidget);
        await tester.tap(find.text('Continue free'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Check item'));
        await tester.pumpAndSettle();
        expect(offers.reads, 1);
      }
      expect(find.text(IapConfig.titleEn), findsNothing);
      expect(find.text('Check item'), findsOneWidget);
    });
  }
}
