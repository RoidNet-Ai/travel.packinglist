import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import 'ad_config.dart';
import 'ads_init.dart';

/// The app's banner. The shell places it directly ABOVE the bottom
/// navigation bar (Scaffold.bottomNavigationBar = Column[Banner, NavBar])
/// on every screen: never under or behind the bar, never over a button.
///
/// It collapses to nothing until an ad has actually loaded, so a build with
/// ads off, no consent, no fill or no network leaves no empty box behind. Only
/// the Banner placement is used.
class BannerAdBar extends StatefulWidget {
  const BannerAdBar({super.key});

  @override
  State<BannerAdBar> createState() => _BannerAdBarState();
}

class _BannerAdBarState extends State<BannerAdBar> {
  BannerAd? _ad;
  bool _loaded = false;
  bool _requested = false;
  int _retries = 0;
  Timer? _retryTimer;

  Future<void> _load() async {
    if (_requested || !mounted || kIsWeb) return;
    _requested = true;
    try {
      // A fixed 320x50 banner, not an anchored adaptive one. The adaptive size
      // comes from a platform call made before the request, and a device run that
      // drew no ad also logged nothing at all after ready: exactly what a call
      // that hangs or throws there looks like from the outside. A fixed size has
      // nothing to hang on.
      const chosen = AdSize.banner;
      final ad = BannerAd(
        adUnitId: AdConfig.bannerUnitId,
        size: chosen,
        request: AdRequest(nonPersonalizedAds: AdConfig.nonPersonalized),
        listener: BannerAdListener(
          onAdLoaded: (_) {
            debugPrint(
              '${AdsInit.logTag}: banner loaded ${_ad?.size.width}x${_ad?.size.height}',
            );
            if (mounted) setState(() => _loaded = true);
          },
          onAdFailedToLoad: (ad, error) {
            debugPrint(
              '${AdsInit.logTag}: banner ${error.code} ${error.message}',
            );
            ad.dispose();
            if (_ad == ad) _ad = null;
            // A transient no-fill must not kill the banner for the whole
            // session: retry a few times, spaced out, then stay collapsed.
            if (_retries < 4 && mounted) {
              _retries++;
              _retryTimer?.cancel();
              _retryTimer = Timer(const Duration(seconds: 25), () {
                _requested = false;
                if (mounted && AdsInit.adsReady.value) _load();
              });
            }
          },
        ),
      );
      _ad = ad;
      debugPrint(
        '${AdsInit.logTag}: banner requesting ${AdConfig.bannerUnitId}',
      );
      await ad.load();
    } catch (e) {
      debugPrint('${AdsInit.logTag}: banner load threw $e');
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _ad?.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Awaited, not listened for: the device run showed the flag going true
    // while the banner sat at nothing, so the banner waits on a Future.
    AdsInit.whenReady().then((_) {
      if (mounted && AdsInit.adsReady.value) _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (!_loaded || ad == null) return const SizedBox.shrink();
    // No SafeArea here: the navigation bar below owns the bottom inset,
    // and padding inside the banner would leave a gap between the ad and
    // the bar instead of the ad sitting directly above it.
    return SizedBox(
      width: ad.size.width.toDouble(),
      height: ad.size.height.toDouble(),
      child: AdWidget(ad: ad),
    );
  }
}
