/// The products this app sells, identical in code, Google Play, the App
/// Store and RevenueCat. One US base price per product; the stores equalise
/// it across territories.
abstract final class IapConfig {
  static const weeklyId = 'pro_weekly';
  static const monthlyId = 'pro_monthly';
  static const yearlyId = 'pro_yearly';
  static const yearlyDiscountId = 'pro_yrdisc';
  static const lifetimeId = 'pro_lifetime';

  /// App Store id for the same lifetime plan: pro_lifetime was already
  /// used by a removed IAP there and Apple never releases product ids.
  static const lifetimeIosId = 'pro_lifetime_pack';
  static const lifetimeDiscountId = 'pro_lifetime_discount';
  static const entitlementId = 'pro';

  /// Every product, in paywall order. The discounted yearly plan is the
  /// default selection: best value against the packing-list market.
  static const productIds = <String>[
    weeklyId,
    monthlyId,
    yearlyId,
    yearlyDiscountId,
    lifetimeId,
    lifetimeIosId,
    lifetimeDiscountId,
  ];

  /// Trip templates anyone can use without paying: 35% of the eight
  /// templates, rounded up (3 of 8), under the 100-per-section cap. The
  /// rest are the paid tier; a rewarded ad unlocks one more template.
  static const int freeTemplates = 3;

  static const titleEn = 'Packing List Plus';
  static const titleAr = 'قائمة السفر بلس';
  static const benefitEn =
      'All eight trip templates, including family visits, Umrah, camping '
      'and work trips, with every ad removed.';
  static const benefitAr =
      'قوالب الرحلات الثمانية كلها، ومنها زيارة الأهل والعمرة والتخييم '
      'ورحلة العمل، مع إزالة كل الإعلانات.';
}
