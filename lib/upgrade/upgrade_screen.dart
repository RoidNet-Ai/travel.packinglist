import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/type.dart';
import 'iap_config.dart';

/// The store behind the paywall. It answers only with prices the store
/// itself formatted; a build with no store configured opens no sheet with
/// an invented price.
abstract interface class StoreOffers {
  Future<UpgradeOffer?> find(String productId);
  Future<List<UpgradeOffer>> findAll();

  /// True when a real store is wired (SDK key present). Only then does
  /// an empty offer list deserve an unavailable + Retry sheet; a build
  /// with no store at all stays silent.
  bool get configured;
}

class NoStoreOffers implements StoreOffers {
  const NoStoreOffers();
  @override
  bool get configured => false;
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

/// The two welcome-discount products. They never appear on the first
/// paywall: closing that sheet is what reveals them, once, like the rest
/// of the fleet. Closing the welcome sheet goes home and it never repeats
/// in the same session.
const welcomeDiscountIds = <String>{
  IapConfig.yearlyDiscountId,
  IapConfig.lifetimeDiscountId,
};

/// Final onboarding step and explicit taps on real locked features only.
/// The onboarding sheet shows once per install; locked-template taps may
/// reopen it, and subscribers never see it.
class UpgradePrompt {
  UpgradePrompt(this.store, {this.isPro});
  final StoreOffers store;
  final bool Function()? isPro;
  bool _onboardingAttempted = false;
  bool _welcomeShown = false;
  bool _checking = false;

  bool get _pro => isPro?.call() ?? false;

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
    if (_checking || _pro) return;
    _checking = true;
    var offers = const <UpgradeOffer>[];
    try {
      offers = await store.findAll();
    } catch (_) {
      offers = const [];
    } finally {
      _checking = false;
    }
    if (!context.mounted || _pro) return;
    if (offers.isEmpty && !store.configured && onRewardedUnlock == null) {
      return;
    }
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final regular = [
      for (final offer in offers)
        if (!welcomeDiscountIds.contains(offer.productId)) offer,
    ];
    final welcome = [
      for (final offer in offers)
        if (welcomeDiscountIds.contains(offer.productId)) offer,
    ];
    // A store that only returns the discount products still gets a real
    // sheet with real prices; there is just no second sheet behind it.
    final first = regular.isEmpty ? welcome : regular;
    final unlocked = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _UpgradeSheet(
        ar: ar,
        offers: first,
        onRewardedUnlock: onRewardedUnlock,
        onRetry: () async {
          final all = await store.findAll();
          final regular = [
            for (final o in all)
              if (!welcomeDiscountIds.contains(o.productId)) o,
          ];
          return regular.isEmpty
              ? [
                  for (final o in all)
                    if (welcomeDiscountIds.contains(o.productId)) o,
                ]
              : regular;
        },
      ),
    );
    if (unlocked == true || !context.mounted || _pro) return;
    if (regular.isEmpty || welcome.isEmpty || _welcomeShown) return;
    _welcomeShown = true;
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) =>
          _UpgradeSheet(ar: ar, offers: welcome, welcome: true),
    );
  }
}

class _UpgradeSheet extends StatefulWidget {
  const _UpgradeSheet({
    required this.ar,
    required this.offers,
    this.onRewardedUnlock,
    this.welcome = false,
    this.onRetry,
  });
  final bool ar;
  final List<UpgradeOffer> offers;
  final Future<bool> Function()? onRewardedUnlock;

  /// Reloads offers when the store returned none (no Play account,
  /// billing not ready). Prices still only ever come from the store.
  final Future<List<UpgradeOffer>> Function()? onRetry;

  /// The discount sheet behind the first paywall: same plans machinery,
  /// its own title and its own keys so a walk can tell the sheets apart.
  final bool welcome;
  @override
  State<_UpgradeSheet> createState() => _UpgradeSheetState();
}

class _UpgradeSheetState extends State<_UpgradeSheet> {
  bool busy = false;
  bool failed = false;
  late List<UpgradeOffer> offers = widget.offers;
  late String selected = _defaultSelection();
  String t(String en, String ar) => widget.ar ? ar : en;

  String _defaultSelection() {
    final preferred = widget.welcome
        ? IapConfig.yearlyDiscountId
        : IapConfig.yearlyId;
    if (offers.any((o) => o.productId == preferred)) return preferred;
    return offers.isEmpty ? '' : offers.first.productId;
  }

  UpgradeOffer? get _offer {
    for (final o in offers) {
      if (o.productId == selected) return o;
    }
    return null;
  }

  Future<void> retry() async {
    final reload = widget.onRetry;
    if (reload == null) return;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final fresh = await reload();
      if (!mounted) return;
      setState(() {
        offers = fresh;
        selected = _defaultSelection();
        busy = false;
        failed = fresh.isEmpty;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        busy = false;
        failed = true;
      });
    }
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
      Navigator.pop(context, true);
    } else {
      setState(() {
        busy = false;
        failed = true;
      });
    }
  }

  Widget planCard(UpgradeOffer offer) {
    final theme = Theme.of(context);
    final chosen = offer.productId == selected;
    final label = _planLabels[offer.productId];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        key: ValueKey('plan-${offer.productId}'),
        borderRadius: BorderRadius.circular(18),
        onTap: busy ? null : () => setState(() => selected = offer.productId),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: chosen
                ? theme.colorScheme.primaryContainer
                : theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: chosen
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant,
              width: chosen ? 2.5 : 1.2,
            ),
          ),
          child: Row(
            children: [
              Icon(
                chosen
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked_outlined,
                size: 28,
                color: chosen
                    ? theme.colorScheme.primary
                    : theme.colorScheme.outline,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  t(label?.$1 ?? offer.productId, label?.$2 ?? offer.productId),
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                offer.priceLabel,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final prefix = widget.welcome ? 'welcome' : 'paywall';
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  widget.welcome
                      ? Icons.local_offer_outlined
                      : Icons.luggage_outlined,
                  size: 34,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.welcome
                        ? t('Special welcome offer', 'عرض ترحيبي خاص')
                        : t(IapConfig.titleEn, IapConfig.titleAr),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  key: ValueKey('$prefix-close'),
                  tooltip: t('Close', 'إغلاق'),
                  onPressed: busy ? null : () => Navigator.pop(context, false),
                  icon: const Icon(Icons.close, size: 28),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              widget.welcome
                  ? t(
                      'One-time welcome prices on the yearly and lifetime '
                          'plans. All eight templates, no ads.',
                      'أسعار ترحيبية لمرة واحدة على الخطتين السنوية '
                          'ومدى الحياة. القوالب الثمانية كلها، بلا إعلانات.',
                    )
                  : t(IapConfig.benefitEn, IapConfig.benefitAr),
              style: const TextStyle(fontSize: 17, height: 1.35),
            ),
            const SizedBox(height: 18),
            for (final offer in offers) planCard(offer),
            if (offers.isEmpty) ...[
              Text(
                t(
                  'Plans are unavailable right now. Check your '
                      'connection and try again; the free templates '
                      'stay open.',
                  'الخطط غير متاحة الآن. تحقق من الاتصال وحاول مجددًا؛ '
                      'القوالب المجانية تبقى مفتوحة.',
                ),
                key: const ValueKey('paywall-unavailable'),
                style: const TextStyle(fontSize: 17, height: 1.35),
              ),
              const SizedBox(height: 12),
              FilledButton(
                key: const ValueKey('paywall-retry'),
                onPressed: busy ? null : retry,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  textStyle: packingButtonLabel(
                    widget.ar,
                    17,
                    FontWeight.w800,
                  ),
                ),
                child: Text(
                  busy
                      ? t('Loading plans...', 'جارٍ تحميل الخطط...')
                      : t('Try again', 'حاول مجددًا'),
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (_offer != null)
              FilledButton(
                key: ValueKey('$prefix-unlock'),
                onPressed: busy ? null : () => action(_offer!.purchase),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(58),
                  textStyle: packingButtonLabel(
                    widget.ar,
                    18,
                    FontWeight.w800,
                  ),
                ),
                child: Text(
                  '${t('Unlock', 'افتح المزايا')} ${_offer!.priceLabel}',
                ),
              ),
            if (widget.onRewardedUnlock != null) ...[
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                key: const ValueKey('paywall-rewarded'),
                onPressed: busy ? null : () => action(widget.onRewardedUnlock!),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  textStyle: packingButtonLabel(
                    widget.ar,
                    17,
                    FontWeight.w700,
                  ),
                ),
                icon: busy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : const Icon(Icons.play_circle_outline, size: 26),
                label: Text(
                  busy
                      ? t('Loading ad...', 'جارٍ تحميل الإعلان...')
                      : t(
                          'Watch a video, unlock this template',
                          'شاهد فيديو وافتح هذا القالب',
                        ),
                ),
              ),
            ],
            if (failed) ...[
              const SizedBox(height: 10),
              Text(
                t(
                  'Nothing was unlocked. You can retry or continue for free.',
                  'لم تُفتح المزايا. يمكنك المحاولة مجددًا أو المتابعة مجانًا.',
                ),
                style: TextStyle(
                  fontSize: 16,
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (_offer != null)
              TextButton(
                key: ValueKey('$prefix-restore'),
                onPressed: busy ? null : () => action(_offer!.restore),
                child: Text(
                  t('Restore purchases', 'استعادة المشتريات'),
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            TextButton(
              key: ValueKey('$prefix-continue-free'),
              onPressed: busy ? null : () => Navigator.pop(context, false),
              child: Text(
                t('Continue free', 'تابع مجانًا'),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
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
          ],
        ),
      ),
    );
  }
}
