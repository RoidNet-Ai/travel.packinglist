/// The one product this app sells, and what a buyer gets for it.
///
/// A one-time purchase, not a subscription: every competitor in this niche
/// runs auto-renew and their reviews are full of complaints about it, so a
/// single price is the honest offer here.
abstract final class IapConfig {
  static const lifetimeId = 'packing_pack_lifetime';
  static const entitlementId = 'pro';

  /// Trip templates anyone can use without paying. The rest are the paid tier.
  static const int freeTemplates = 2;

  static const titleEn = 'Packing List Plus';
  static const titleAr = 'قائمة السفر بلس';
  static const benefitEn =
      'All eight trip templates, including family visits, Umrah, camping and '
      'work trips.';
  static const benefitAr =
      'قوالب الرحلات الثمانية كلها، ومنها زيارة الأهل والعمرة والتخييم ورحلة '
      'العمل.';
}
