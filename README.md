# Travel Packing List

Offline packing for families. Pick a trip template, enter how many adults and children are travelling, then choose any conditions that apply. Check items off by bag or traveller. The outgoing and return lists have separate checkmarks and the return list adds a room sweep. Missed-item notes show up on the next trip.

Includes original English and Arabic templates for city breaks, beaches, winter trips, camping, work trips, family visits in Syria or Turkey, and Umrah. Lists and notes are stored on the device. No weather feed, destination lookup, account, analytics, or ads. Privacy and terms links open in the browser.

Android / iOS ID: `com.roidnet.travel.packinglist`. This is development code, not a store release. Android CI builds a bundle with the default debug signing key for compile verification only. Production signing is not configured.

## Optional upgrade (staged, disabled)

A bilingual, dismissible upgrade sheet is staged as the final step of first-time setup, before entering the first generated list. It never interrupts normal checklist use, launch, or resume. The locked-feature entry point is reserved for actual paid features; none are currently displayed. The production `NoStoreOffers` provider returns no listing, so this version offers no purchase, exposes no price, and keeps the whole existing flow free. The proposed product is a one-time, non-consumable unlock; its ID is in `lib/upgrade/iap_config.dart`. Before enabling an actual adapter, implement the proposed paid features, configure matching products and entitlements in both stores and the billing service, and test purchase and restore in their sandboxes.
