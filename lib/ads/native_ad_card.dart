import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import '../upgrade/pro_store.dart';
import 'ad_config.dart';
import 'ads_init.dart';

/// A clearly labelled native ad inside the templates list.
///
/// It never looks like a template card: it carries an "Ad / إعلان" label, a
/// distinct border and the SDK template (which renders AdChoices itself).
/// It collapses to nothing until an ad has actually loaded, retries once
/// after a failure, and subscribers never see it.
class NativeAdCard extends StatefulWidget {
  const NativeAdCard({super.key, required this.label});

  /// Localised "Ad" label shown above the creative.
  final String label;

  @override
  State<NativeAdCard> createState() => _NativeAdCardState();
}

class _NativeAdCardState extends State<NativeAdCard> {
  NativeAd? _ad;
  bool _loaded = false;
  bool _requested = false;
  Timer? _retry;

  void _load() {
    if (_requested || !mounted || kIsWeb) return;
    if (!AdConfig.isConfigured || ProStore.instance.pro) return;
    _requested = true;
    final ad = NativeAd(
      adUnitId: AdConfig.nativeUnitId,
      request: AdRequest(nonPersonalizedAds: AdConfig.nonPersonalized),
      nativeTemplateStyle: NativeTemplateStyle(
        templateType: TemplateType.small,
      ),
      listener: NativeAdListener(
        onAdLoaded: (_) {
          debugPrint('${AdsInit.logTag}: native loaded');
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, error) {
          debugPrint(
            '${AdsInit.logTag}: native ${error.code} ${error.message}',
          );
          ad.dispose();
          if (_ad == ad) _ad = null;
          // One bounded retry: a transient no-fill at launch must not
          // leave the slot dead for the whole session.
          _retry?.cancel();
          _retry = Timer(const Duration(seconds: 30), () {
            _requested = false;
            if (mounted) _load();
          });
        },
      ),
    );
    _ad = ad;
    debugPrint('${AdsInit.logTag}: native requesting ${AdConfig.nativeUnitId}');
    ad.load();
  }

  @override
  void initState() {
    super.initState();
    AdsInit.whenReady().then((_) {
      if (mounted && AdsInit.adsReady.value) _load();
    });
  }

  @override
  void dispose() {
    _retry?.cancel();
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ProStore.instance,
      builder: (context, _) {
        final ad = _ad;
        if (!_loaded || ad == null || ProStore.instance.pro) {
          return const SizedBox.shrink();
        }
        final theme = Theme.of(context);
        return Padding(
          // Clear space from tappable cards above and below, so a tap
          // meant for a template can never land on the ad by accident.
          padding: const EdgeInsets.only(bottom: 18, top: 8),
          child: Container(
            key: const ValueKey('native-ad-card'),
            decoration: BoxDecoration(
              border: Border.all(color: theme.colorScheme.outline),
              borderRadius: BorderRadius.circular(16),
              color: theme.colorScheme.surface,
            ),
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(height: 120, child: AdWidget(ad: ad)),
              ],
            ),
          ),
        );
      },
    );
  }
}
