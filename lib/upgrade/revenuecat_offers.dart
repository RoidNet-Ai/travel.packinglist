import 'iap_config.dart';
import 'pro_store.dart';
import 'upgrade_screen.dart';

/// The real store behind [StoreOffers]. It answers only with prices the
/// store itself formatted, so a build with no store configured (or no such
/// product) opens no sheet at all rather than a sheet with invented prices.
class RevenueCatOffers implements StoreOffers {
  const RevenueCatOffers();

  @override
  bool get configured => ProStore.instance.configured;

  @override
  Future<UpgradeOffer?> find(String productId) async {
    final store = ProStore.instance;
    if (!store.configured) return null;
    final price = await store.priceFor(productId);
    if (price == null || price.trim().isEmpty) return null;
    return UpgradeOffer(
      productId: productId,
      priceLabel: price,
      purchase: () async =>
          await store.buy(productId) == PurchaseOutcome.success,
      restore: () => store.restore(),
    );
  }

  @override
  Future<List<UpgradeOffer>> findAll() async {
    final store = ProStore.instance;
    if (!store.configured || store.pro) return const [];
    final prices = await store.pricesFor(IapConfig.productIds);
    return [
      for (final id in IapConfig.productIds)
        if (prices[id] != null)
          UpgradeOffer(
            productId: id,
            priceLabel: prices[id]!,
            purchase: () async =>
                await store.buy(id) == PurchaseOutcome.success,
            restore: () => store.restore(),
          ),
    ];
  }
}
