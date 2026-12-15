# Packing List for Every Trip: listing copy, and where every field lives

Written 14 Dec 2026. The copy itself lives in `fastlane/metadata/`, one file per field, and that is the only copy in this repo. This sheet maps each field to its file and records the console answers. If a value here disagrees with a file under `fastlane/metadata/`, the file is right and this sheet is stale.

Default language on both stores: English (United States). Arabic is an additional language with a full listing of its own, not a translation stub.

## Google Play

| Field | Value | Characters |
| --- | --- | --- |
| App name, en-US (limit 30) | `Travel Packing List: Checklist` | 30 / 30 |
| Short description, en-US (limit 80) | `Travel Packing List: sort items by bag and traveler, then check them off.` | 73 / 80 |
| Full description, en-US (limit 4,000) | `fastlane/metadata/android/en-US/full_description.txt` | 3298 / 4,000 |
| App name, ar (limit 30) | `قائمة تجهيز السفر لكل حقيبة` | 27 / 30 |
| Short description, ar (limit 80) | `قائمة تجهيز السفر: رتّب الأغراض بحسب الحقائب والمسافرين وعلّم ما حزمته.` | 71 / 80 |
| Full description, ar (limit 4,000) | `fastlane/metadata/android/ar/full_description.txt` | 2523 / 4,000 |
| Category | Travel & Local |  |
| Contains ads | yes. Every ad answer on both stores is the ads-on set (see `docs/store/store-forms.md`) |  |
| In-app purchases | **no**. No billing code in this app. |  |
| Privacy policy | https://roidnet-ai.github.io/roidnet-dashboard/legal/app-privacy.html |  |
| Terms of use | https://roidnet-ai.github.io/roidnet-dashboard/legal/app-terms.html |  |
| Support email | none: the app shows no email, so the listing carries none |  |

## App Store

| Field | en-US | ar-SA |
| --- | --- | --- |
| Name | `Packing List for Every Trip` (27 / 30) | `قائمة التجهيز لكل رحلة` (22 / 30) |
| Subtitle | `8 trip templates, offline` (25 / 30) | `قوالب رحلات وقوائم حقائب` (24 / 30) |
| Keywords | `travel,checklist,luggage,umrah,holiday,beach,carry on,vacation,camping,winter,suitcase` (86 / 100 bytes) | `سفر,حقيبة,عمرة,تخييم,شاطئ,شتاء,عائلة,حزم,أمتعة,عودة` (93 / 100 bytes) |
| Description | `description.txt` (1174 / 4,000) | `description.txt` (998 / 4,000) |

| App Store record | Value |
| --- | --- |
| Category | Travel & Local |
| Age rating | 4+ |
| Privacy policy URL | https://roidnet-ai.github.io/roidnet-dashboard/legal/app-privacy.html |
| Support URL | https://roidnet.com/ |
| Default language | English (United States) |

## Contact in the listing

- Privacy policy: https://roidnet-ai.github.io/roidnet-dashboard/legal/app-privacy.html (English and Arabic on one page, written for these ten apps).
- Terms of use: https://roidnet-ai.github.io/roidnet-dashboard/legal/app-terms.html (English and Arabic, same page pair).
- Support email: none: this app shows no email address, so none is put in the listing.
- Support URL for the App Store record: https://roidnet.com/ (the company site, which carries the contact address).
- No phone number goes in any listing field. This app shows no phone number at all.

## Claims in this copy, and where each was checked

| Claim | Checked against |
| --- | --- |
| eight trip templates | `lib/templates.dart`, `enum Trip`: city, beach, winter, Syria, Turkey, Umrah, camping, work |
| three conditions | the same file, `enum Condition`: rain, heat, laundry |

## Language

The UI and the templates are in English and Arabic.

## Ads

The app carries a live Google AdMob banner. The app id and the banner unit are in `lib/ads/ad_config.dart`, and the SDK starts on launch behind Google's UMP consent form. The Play "contains ads" answer and every data-safety and App Privacy answer about the advertising identifier are the ads-on set, recorded in `docs/store/store-forms.md`.
