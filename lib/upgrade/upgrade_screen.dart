import 'package:material_ui/material_ui.dart';

import 'iap_config.dart';

/// Platform billing is intentionally unconfigured until a real store product
/// exists. A later store adapter supplies verified listings and callbacks.
abstract interface class StoreOffers {
  Future<UpgradeOffer?> find(String productId);
}

class NoStoreOffers implements StoreOffers {
  const NoStoreOffers();
  @override
  Future<UpgradeOffer?> find(String productId) async => null;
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

/// Final onboarding step and explicit taps on real locked features only.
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

  // Wire to a user tap only when the corresponding paid feature is real.
  Future<void> openLockedFeature(BuildContext context, {required bool ar}) =>
      _show(context, ar: ar);

  Future<void> _show(BuildContext context, {required bool ar}) async {
    if (_checking) return;
    _checking = true;
    UpgradeOffer? offer;
    try {
      offer = await store.find(IapConfig.lifetimeId);
    } catch (_) {
      return;
    } finally {
      _checking = false;
    }
    if (!context.mounted ||
        offer == null ||
        offer.productId != IapConfig.lifetimeId ||
        offer.priceLabel.trim().isEmpty) {
      return;
    }
    if (ModalRoute.of(context)?.isCurrent != true) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _UpgradeSheet(ar: ar, offer: offer!),
    );
  }
}

class _UpgradeSheet extends StatefulWidget {
  const _UpgradeSheet({required this.ar, required this.offer});
  final bool ar;
  final UpgradeOffer offer;
  @override
  State<_UpgradeSheet> createState() => _UpgradeSheetState();
}

class _UpgradeSheetState extends State<_UpgradeSheet> {
  bool busy = false;
  bool failed = false;
  String t(String en, String ar) => widget.ar ? ar : en;

  Future<void> action(Future<bool> Function() invoke) async {
    setState(() {
      busy = true;
      failed = false;
    });
    var done = false;
    try {
      done = await invoke();
    } catch (_) {
      /* Show retryable in-app state. */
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
          const SizedBox(height: 8),
          Text(t('One payment. No subscription.', 'دفعة واحدة، بلا اشتراك.')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : () => action(widget.offer.purchase),
            child: Text(
              widget.offer.priceLabel.isEmpty
                  ? t('Unlock', 'افتح المزايا')
                  : '${t('Unlock', 'افتح المزايا')} '
                        '${widget.offer.priceLabel}',
            ),
          ),
          TextButton(
            onPressed: busy ? null : () => action(widget.offer.restore),
            child: Text(t('Restore purchases', 'استعادة المشتريات')),
          ),
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: Text(t('Continue free', 'تابع مجانًا')),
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
