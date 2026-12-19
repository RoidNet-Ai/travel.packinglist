import 'package:flutter/foundation.dart';

/// The AdMob identifiers this app is wired to, read from its own record on
/// account pub-1953373847953177.
///
/// They are committed here rather than passed in at build time. The fleet's
/// silent failure was a build that fell back to Google's test publisher: it
/// looked wired, served nothing and earned nothing. There is no fallback here.
/// [isConfigured] is the one thing the rest of the app reads, and an id that is
/// missing, malformed or Google's test publisher turns ads off.
class AdConfig {
  AdConfig._();

  /// Google's test publisher. Nothing in this app may point at it.
  static const String testPublisher = 'ca-app-pub-3940256099942544';

  /// The app records: travel.packinglist, Android ca-app-pub-1953373847953177~5751291485
  /// and iOS ca-app-pub-1953373847953177~6650933471.
  static const String androidAppId = 'ca-app-pub-1953373847953177~5751291485';
  static const String iosAppId = 'ca-app-pub-1953373847953177~6650933471';

  /// The five usual units of each record, verified live in AdMob.
  static const String androidBannerUnitId =
      'ca-app-pub-1953373847953177/4216341822';
  static const String iosBannerUnitId =
      'ca-app-pub-1953373847953177/1534338160';
  static const String androidInterstitialUnitId =
      'ca-app-pub-1953373847953177/3038991529';
  static const String iosInterstitialUnitId =
      'ca-app-pub-1953373847953177/5337851805';
  static const String androidRewardedUnitId =
      'ca-app-pub-1953373847953177/4711165840';
  static const String iosRewardedUnitId =
      'ca-app-pub-1953373847953177/7145757497';
  static const String androidNativeUnitId =
      'ca-app-pub-1953373847953177/9412828182';
  static const String iosNativeUnitId =
      'ca-app-pub-1953373847953177/4024770136';
  static const String androidAppOpenUnitId =
      'ca-app-pub-1953373847953177/1812046475';
  static const String iosAppOpenUnitId =
      'ca-app-pub-1953373847953177/9032060942';

  static String get rewardedUnitId =>
      isIos ? iosRewardedUnitId : androidRewardedUnitId;

  static String get interstitialUnitId =>
      isIos ? iosInterstitialUnitId : androidInterstitialUnitId;

  static String get nativeUnitId =>
      isIos ? iosNativeUnitId : androidNativeUnitId;

  static String get appOpenUnitId =>
      isIos ? iosAppOpenUnitId : androidAppOpenUnitId;

  /// Ads are non-personalised on iOS, always: no tracking permission is asked
  /// for and no advertising identifier is used, so the app needs no prompt and
  /// no tracking declaration.
  static bool nonPersonalized = true;

  static bool get isIos => defaultTargetPlatform == TargetPlatform.iOS;

  static String get appId => isIos ? iosAppId : androidAppId;


  /// Proof builds (ADMOB_PROOF=true) serve Google's public test units so the
  /// Ads serve check can prove the ad path end to end: SDK ready, request made,
  /// creative drawn. A release build cannot take this path - both values are
  /// compile-time constants - so this is not an unused branch, it is compiled out.
  static const bool proofMode =
      bool.fromEnvironment('ADMOB_PROOF') && !kReleaseMode;

  static const String _proofBannerAndroid =
      'ca-app-pub-3940256099942544/6300978111';
  static const String _proofBannerIos =
      'ca-app-pub-3940256099942544/2934735716';

  static String get bannerUnitId => proofMode
      ? (isIos ? _proofBannerIos : _proofBannerAndroid)
      : (isIos ? iosBannerUnitId : androidBannerUnitId);

  /// Capture builds run with ads off. A store screenshot may not carry an ad,
  /// and a debug device run otherwise draws Google's test creative across the
  /// bottom of every frame. The flag defaults to false, so the shipped build is
  /// untouched and only the screenshot job passes --dart-define=CAPTURE_MODE=true.
  static const bool captureMode = bool.fromEnvironment('CAPTURE_MODE');

  /// True only when every identifier this app uses is a real one.
  static bool get isConfigured =>
      !captureMode &&
      isReal(androidAppId) &&
      isReal(iosAppId) &&
      isReal(androidBannerUnitId) &&
      isReal(iosBannerUnitId) &&
      isReal(androidRewardedUnitId) &&
      isReal(iosRewardedUnitId) &&
      isReal(androidInterstitialUnitId) &&
      isReal(iosInterstitialUnitId) &&
      isReal(androidNativeUnitId) &&
      isReal(iosNativeUnitId) &&
      isReal(androidAppOpenUnitId) &&
      isReal(iosAppOpenUnitId);

  static final RegExp _shape = RegExp(r'^ca-app-pub-\d{16}[~/]\d+$');

  /// A real AdMob id: the publisher and unit shape, and not the test publisher.
  static bool isReal(String id) =>
      _shape.hasMatch(id) && (proofMode || !id.startsWith(testPublisher));
}
