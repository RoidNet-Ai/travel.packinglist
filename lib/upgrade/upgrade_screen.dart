import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'iap_config.dart';

/// The store behind the paywall. It answers only with prices the store
/// itself formatted; a build with no store configured opens no sheet with
/// an invented price.
abstract interface class StoreOffers {
  Future<UpgradeOffer?> find(String productId);
  Future<List<UpgradeOffer>> findAll();
}

class NoStoreOffers implements StoreOffers {
  const NoStoreOffers();
  @override
  Future<UpgradeOffer?> find(String productId) async => null;
  @override
  Future<List<UpgradeOffer>> findAll() async => const [];
}

class UpgradeOffer {
  const UpgradeOffer({
    required this.productId,
    required this.priceLabel,
    required this.purchase,
    required this.restore,
  });
  final String productId;
  final String priceLabel;
  final Future<bool> Function() purchase;
  final Future<bool> Function() restore;
}

const _planLabels = <String, (String, String)>{
  IapConfig.weeklyId: ('Weekly', 'أسبوعي'),
  IapConfig.monthlyId: ('Monthly', 'شهري'),
  IapConfig.yearlyId: ('Yearly', 'سنوي'),
  IapConfig.yearlyDiscountId: ('Yearly, discounted', 'سنوي مخفّض'),
  IapConfig.lifetimeIosId: ('Lifetime', 'مدى الحياة'),
  IapConfig.lifetimeId: ('Lifetime', 'مدى الحياة'),
  IapConfig.lifetimeDiscountId: ('Lifetime, discounted', 'مدى الحياة مخفّض'),
};

/// Final onboarding step and explicit taps on real locked features only.
/// The onboarding sheet shows once per install; locked-template taps may
/// reopen it, and subscribers never see it.
class UpgradePrompt {
  UpgradePrompt(this.store);
  final StoreOffers store;
  bool _onboardingAttempted = false;
  bool _checking = false;

  Future<void> finishOnboarding(
    BuildContext context, {
    required bool ar,
  }) async {
    if (_onboardingAttempted) return;
    _onboardingAttempted = true;
    await _show(context, ar: ar);
  }

  /// A tap on a locked template. [onRewardedUnlock] runs only after a
  /// rewarded ad was watched to its reward.
  Future<void> openLockedFeature(
    BuildContext context, {
    required bool ar,
    Future<bool> Function()? onRewardedUnlock,
  }) => _show(context, ar: ar, onRewardedUnlock: onRewardedUnlock);

  Future<void> _show(
    BuildContext context, {
    required bool ar,
    Future<bool> Function()? onRewardedUnlock,
  }) async {
    if (_checking) return;
    _checking = true;
    var offers = const <UpgradeOffer>[];
    try {
      offers = await store.findAll();
    } catch (_) {
      offers = const [];
    } finally {
      _checking = false;
    }
    if (!context.mounted) return;
    if (offers.isEmpty && onRewardedUnlock == null) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _UpgradeSheet(
        ar: ar,
        offers: offers,
        onRewardedUnlock: onRewardedUnlock,
      ),
    );
  }
}

class _UpgradeSheet extends StatefulWidget {
  const _UpgradeSheet({
    required this.ar,
    required this.offers,
    this.onRewardedUnlock,
  });
  final bool ar;
  final List<UpgradeOffer> offers;
  final Future<bool> Function()? onRewardedUnlock;
  @override
  State<_UpgradeSheet> createState() => _UpgradeSheetState();
}

class _UpgradeSheetState extends State<_UpgradeSheet> {
  bool busy = false;
  bool failed = false;
  late String selected =
      widget.offers.any((o) => o.productId == IapConfig.yearlyDiscountId)
      ? IapConfig.yearlyDiscountId
      : (widget.offers.isEmpty ? '' : widget.offers.first.productId);
  String t(String en, String ar) => widget.ar ? ar : en;

  UpgradeOffer? get _offer {
    for (final o in widget.offers) {
      if (o.productId == selected) return o;
    }
    return null;
  }

  Future<void> action(Future<bool> Function() invoke) async {
    setState(() {
      busy = true;
      failed = false;
    });
    var done = false;
    try {
      done = await invoke();
    } catch (_) {
      // Show the retryable in-app state below.
    }
    if (!mounted) return;
    if (done) {
      Navigator.pop(context);
    } else {
      setState(() {
        busy = false;
        failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t(IapConfig.titleEn, IapConfig.titleAr),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(t(IapConfig.benefitEn, IapConfig.benefitAr)),
          const SizedBox(height: 16),
          RadioGroup<String>(
            groupValue: selected,
            onChanged: (v) {
              if (!busy) setState(() => selected = v ?? selected);
            },
            child: Column(
              children: [
                for (final offer in widget.offers)
                  RadioListTile<String>(
                    value: offer.productId,
                    title: Text(
                      t(
                        _planLabels[offer.productId]?.$1 ?? offer.productId,
                        _planLabels[offer.productId]?.$2 ?? offer.productId,
                      ),
                    ),
                    subtitle: Text(offer.priceLabel),
                  ),
              ],
            ),
          ),
          if (_offer != null)
            FilledButton(
              onPressed: busy ? null : () => action(_offer!.purchase),
              child: Text(
                '${t('Unlock', 'افتح المزايا')} ${_offer!.priceLabel}',
              ),
            ),
          if (widget.onRewardedUnlock != null)
            OutlinedButton.icon(
              onPressed: busy ? null : () => action(widget.onRewardedUnlock!),
              icon: const Icon(Icons.play_circle_outline),
              label: Text(
                t(
                  'Watch an ad to unlock this template',
                  'شاهد إعلانًا لفتح هذا القالب',
                ),
              ),
            ),
          if (_offer != null)
            TextButton(
              onPressed: busy ? null : () => action(_offer!.restore),
              child: Text(t('Restore purchases', 'استعادة المشتريات')),
            ),
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: Text(t('Continue free', 'تابع مجانًا')),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              TextButton(
                onPressed: () => launchUrl(
                  Uri.parse(
                    'https://roidnet.com/links/app-terms.html'
                    '?utm_source=travel.packinglist',
                  ),
                  mode: LaunchMode.externalApplication,
                ),
                child: Text(t('Terms of Use (EULA)', 'شروط الاستخدام')),
              ),
              TextButton(
                onPressed: () => launchUrl(
                  Uri.parse(
                    'https://roidnet.com/links/app-privacy.html'
                    '?utm_source=travel.packinglist',
                  ),
                  mode: LaunchMode.externalApplication,
                ),
                child: Text(t('Privacy policy', 'سياسة الخصوصية')),
              ),
            ],
          ),
          if (failed)
            Text(
              t(
                'Nothing was unlocked. You can retry or continue for free.',
                'لم تُفتح المزايا. يمكنك المحاولة مجددًا أو المتابعة مجانًا.',
              ),
            ),
        ],
      ),
    ),
  );
}
