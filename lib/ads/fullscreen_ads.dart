import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../upgrade/pro_store.dart';
import 'ad_config.dart';
import 'ads_init.dart';

/// Interstitial and app-open ads, preloaded with backoff and hard caps.
///
/// Google-policy shape: an interstitial only at a natural break the caller
/// names (leaving a finished list, starting a new trip, after sharing),
/// at most once per 3 minutes and 3 times a day; an app-open only on a
/// warm return from the background (never first launch, never onboarding,
/// never a short peek), at most once per 20 minutes. Nothing ever shows
/// over the paywall — callers simply do not invoke these there — and Pro
/// removes both. Every failure is a log line, never a crash or a hang.
abstract final class FullScreenAds {
  static DateTime _lastFullScreenClosed = DateTime.fromMillisecondsSinceEpoch(
    0,
  );
  static bool _showing = false;

  static bool get _blocked =>
      kIsWeb || !AdConfig.isConfigured || ProStore.instance.pro || _showing;

  static AdRequest get _request =>
      AdRequest(nonPersonalizedAds: AdConfig.nonPersonalized);

  static Future<bool> get _ready async {
    await AdsInit.whenReady();
    return AdsInit.adsReady.value;
  }

  static void _closed(String kind) {
    _showing = false;
    _lastFullScreenClosed = DateTime.now();
    debugPrint('${AdsInit.logTag}: $kind closed');
  }

  /// The interstitial cap as a pure decision, so tests pin it without a
  /// device: 3 minutes between shows, 3 per day.
  static bool interstitialCapAllows({
    required DateTime now,
    required int lastShownMs,
    required int shownToday,
  }) {
    if (now.millisecondsSinceEpoch - lastShownMs < 180 * 1000) return false;
    return shownToday < 3;
  }

  /// The app-open cap as a pure decision: warm return only (backgrounded
  /// at least 30 seconds), at most once per 20 minutes, ad under 4 hours.
  static bool appOpenCapAllows({
    required DateTime now,
    required DateTime? pausedAt,
    required int lastShownMs,
    required DateTime? loadedAt,
  }) {
    if (pausedAt == null) return false;
    if (now.difference(pausedAt).inSeconds < 30) return false;
    if (now.millisecondsSinceEpoch - lastShownMs < 20 * 60 * 1000) {
      return false;
    }
    if (loadedAt == null) return false;
    return now.difference(loadedAt).inHours < 4;
  }

  static void preloadAll() {
    unawaited(preloadInterstitial());
    unawaited(preloadAppOpen());
  }

  // ---------------- interstitial ----------------
  static InterstitialAd? _interstitial;
  static bool _interLoading = false;
  static int _interRetry = 2;
  static const _interLastKey = 'ads.inter.last';
  static const _interDayKey = 'ads.inter.day';
  static const _interCountKey = 'ads.inter.count';

  static String get _today {
    final now = DateTime.now();
    return '${now.year}-${now.month}-${now.day}';
  }

  static Future<bool> _interAllowed() async {
    // Fail closed: no readable cap state, no interstitial.
    try {
      return await _interAllowedInner();
    } catch (e) {
      debugPrint('${AdsInit.logTag}: interstitial cap unreadable $e');
      return false;
    }
  }

  static Future<bool> _interAllowedInner() async {
    final prefs = SharedPreferencesAsync();
    final last = await prefs.getInt(_interLastKey) ?? 0;
    final count = (await prefs.getString(_interDayKey)) == _today
        ? (await prefs.getInt(_interCountKey) ?? 0)
        : 0;
    return interstitialCapAllows(
      now: DateTime.now(),
      lastShownMs: last,
      shownToday: count,
    );
  }

  static Future<void> preloadInterstitial() async {
    if (_blocked || _interstitial != null || _interLoading) return;
    if (!await _ready) return;
    if (_blocked || _interstitial != null || _interLoading) return;
    if (!await _interAllowed()) return;
    _interLoading = true;
    await InterstitialAd.load(
      adUnitId: AdConfig.interstitialUnitId,
      request: _request,
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitial = ad;
          _interLoading = false;
          _interRetry = 2;
          debugPrint('${AdsInit.logTag}: interstitial loaded');
        },
        onAdFailedToLoad: (error) {
          _interLoading = false;
          debugPrint(
            '${AdsInit.logTag}: interstitial failed ${error.code} '
            '${error.message} retry=${_interRetry}s',
          );
          final wait = _interRetry;
          _interRetry = wait >= 64 ? 64 : wait * 2;
          Future<void>.delayed(Duration(seconds: wait), preloadInterstitial);
        },
      ),
    );
  }

  /// Show at a natural break only. [reason] is for the log, so a device
  /// run can prove which break carried the ad.
  static Future<void> maybeShowInterstitial(String reason) async {
    if (_blocked || !AdsInit.adsReady.value) return;
    if (DateTime.now().difference(_lastFullScreenClosed).inSeconds < 30) {
      return;
    }
    if (!await _interAllowed()) return;
    final ad = _interstitial;
    if (ad == null) {
      unawaited(preloadInterstitial());
      return;
    }
    _interstitial = null;
    final prefs = SharedPreferencesAsync();
    final count = (await prefs.getString(_interDayKey)) == _today
        ? (await prefs.getInt(_interCountKey) ?? 0)
        : 0;
    await prefs.setInt(_interLastKey, DateTime.now().millisecondsSinceEpoch);
    await prefs.setString(_interDayKey, _today);
    await prefs.setInt(_interCountKey, count + 1);
    _showing = true;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) =>
          debugPrint('${AdsInit.logTag}: interstitial shown ($reason)'),
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _closed('interstitial');
        unawaited(preloadInterstitial());
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint(
          '${AdsInit.logTag}: interstitial show failed ${error.message}',
        );
        ad.dispose();
        _closed('interstitial');
        unawaited(preloadInterstitial());
      },
    );
    try {
      await ad.show();
    } catch (e) {
      debugPrint('${AdsInit.logTag}: interstitial show threw $e');
      _showing = false;
    }
  }

  // ---------------- app open ----------------
  static AppOpenAd? _appOpen;
  static DateTime? _appOpenLoadedAt;
  static bool _aoLoading = false;
  static int _aoRetry = 2;
  static DateTime? _pausedAt;
  static bool _firstResume = true;
  static const _aoLastKey = 'ads.appopen.last';

  static Future<void> preloadAppOpen() async {
    if (_blocked || _appOpen != null || _aoLoading) return;
    if (!await _ready) return;
    if (_blocked || _appOpen != null || _aoLoading) return;
    _aoLoading = true;
    await AppOpenAd.load(
      adUnitId: AdConfig.appOpenUnitId,
      request: _request,
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) {
          _appOpen = ad;
          _appOpenLoadedAt = DateTime.now();
          _aoLoading = false;
          _aoRetry = 2;
          debugPrint('${AdsInit.logTag}: appopen loaded');
        },
        onAdFailedToLoad: (error) {
          _aoLoading = false;
          debugPrint(
            '${AdsInit.logTag}: appopen failed ${error.code} '
            '${error.message} retry=${_aoRetry}s',
          );
          final wait = _aoRetry;
          _aoRetry = wait >= 64 ? 64 : wait * 2;
          Future<void>.delayed(Duration(seconds: wait), preloadAppOpen);
        },
      ),
    );
  }

  static void onPaused() {
    _pausedAt = DateTime.now();
    unawaited(preloadAppOpen());
  }

  /// Warm return only: never the first resume, never during onboarding
  /// ([onboardingDone] false), never after a short background peek or
  /// right after another full-screen ad.
  static Future<void> onResumed({required bool onboardingDone}) async {
    if (_firstResume) {
      _firstResume = false;
      unawaited(preloadAppOpen());
      return;
    }
    if (_blocked || !onboardingDone || !AdsInit.adsReady.value) return;
    if (DateTime.now().difference(_lastFullScreenClosed).inSeconds < 60) {
      return;
    }
    final prefs = SharedPreferencesAsync();
    final last = await prefs.getInt(_aoLastKey) ?? 0;
    final ad = _appOpen;
    if (!appOpenCapAllows(
      now: DateTime.now(),
      pausedAt: _pausedAt,
      lastShownMs: last,
      loadedAt: _appOpenLoadedAt,
    )) {
      if (ad != null &&
          _appOpenLoadedAt != null &&
          DateTime.now().difference(_appOpenLoadedAt!).inHours >= 4) {
        ad.dispose();
        _appOpen = null;
        _appOpenLoadedAt = null;
      }
      unawaited(preloadAppOpen());
      return;
    }
    if (ad == null) {
      unawaited(preloadAppOpen());
      return;
    }
    _appOpen = null;
    _appOpenLoadedAt = null;
    await prefs.setInt(_aoLastKey, DateTime.now().millisecondsSinceEpoch);
    _showing = true;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) =>
          debugPrint('${AdsInit.logTag}: appopen shown'),
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _closed('appopen');
        unawaited(preloadAppOpen());
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint('${AdsInit.logTag}: appopen show failed ${error.message}');
        ad.dispose();
        _closed('appopen');
        unawaited(preloadAppOpen());
      },
    );
    try {
      await ad.show();
    } catch (e) {
      debugPrint('${AdsInit.logTag}: appopen show threw $e');
      _showing = false;
    }
  }
}

/// Feeds app lifecycle into [FullScreenAds]: pause stamps the background
/// time and preloads, resume offers the app-open ad under its caps.
class AdsLifecycleObserver with WidgetsBindingObserver {
  AdsLifecycleObserver({required this.onboardingDone});

  final bool Function() onboardingDone;

  void attach() => WidgetsBinding.instance.addObserver(this);
  void detach() => WidgetsBinding.instance.removeObserver(this);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        FullScreenAds.onPaused();
      case AppLifecycleState.resumed:
        unawaited(FullScreenAds.onResumed(onboardingDone: onboardingDone()));
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }
}
