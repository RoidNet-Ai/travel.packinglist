import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_config.dart';
import 'ads_init.dart';

/// One rewarded ad, loaded on demand. Watching it to the reward unlocks
/// one more trip template; every failure path returns false and unlocks
/// nothing.
abstract final class RewardedAdService {
  static Future<bool> show() async {
    if (kIsWeb || !AdConfig.isConfigured) return false;
    await AdsInit.whenReady();
    if (!AdsInit.adsReady.value) return false;
    final done = Completer<bool>();
    RewardedAd.load(
      adUnitId: AdConfig.rewardedUnitId,
      request: AdRequest(nonPersonalizedAds: AdConfig.nonPersonalized),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          debugPrint('${AdsInit.logTag}: rewarded loaded');
          var earned = false;
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdShowedFullScreenContent: (_) =>
                debugPrint('${AdsInit.logTag}: rewarded shown'),
            onAdDismissedFullScreenContent: (ad) {
              ad.dispose();
              if (!done.isCompleted) done.complete(earned);
            },
            onAdFailedToShowFullScreenContent: (ad, error) {
              ad.dispose();
              if (!done.isCompleted) done.complete(false);
            },
          );
          ad.show(
            onUserEarnedReward: (ad, reward) {
              earned = true;
            },
          );
        },
        onAdFailedToLoad: (error) {
          debugPrint('RewardedAd: ${error.code} ${error.message}');
          if (!done.isCompleted) done.complete(false);
        },
      ),
    );
    return done.future.timeout(
      const Duration(minutes: 3),
      onTimeout: () => false,
    );
  }
}
