import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// This app's own RevenueCat public keys are built in (project projc35d44ab,
/// read 2026-12-18: the project holding exactly this app's seven products and
/// both the default and welcome offerings). A public key is meant to ship
/// inside the app; it can only read this project's offerings, never the
/// account. A build can still override them with
/// `--dart-define=RC_ANDROID_KEY=goog_xxx`, and an empty define falls back
/// here instead of blanking the key, so a build from anywhere carries a
/// working key.
abstract final class BillingConfig {
  static const String _androidDefine = String.fromEnvironment('RC_ANDROID_KEY');
  static const String _iosDefine = String.fromEnvironment('RC_IOS_KEY');
  static const String _androidBuiltIn = 'goog_CpYhyyJfpMvPpwIbsyMSmQxyZfJ';
  static const String _iosBuiltIn = 'appl_bfalNtwrMnTyvFObFhKeVqHGksK';
  static const String androidKey = _androidDefine == ''
      ? _androidBuiltIn
      : _androidDefine;
  static const String iosKey = _iosDefine == '' ? _iosBuiltIn : _iosDefine;
  static const String entitlement = 'pro';

  static String get apiKey {
    if (kIsWeb) return '';
    return defaultTargetPlatform == TargetPlatform.iOS ? iosKey : androidKey;
  }
}

enum PurchaseOutcome { success, cancelled, failed, unavailable }

/// The one store the app talks to, so a purchase made on the paywall is seen
/// by every screen that holds content back. A [ChangeNotifier] rather than a
/// framework: the apps in this fleet keep different state layers and this has
/// to work the same in all of them.
class ProStore extends ChangeNotifier {
  ProStore._();

  static final ProStore instance = ProStore._();

  bool _configured = false;
  bool _pro = false;
  bool _busy = false;
  bool _started = false;
  String? _error;
  final Map<String, String> _prices = <String, String>{};

  bool get configured => _configured;
  bool get pro => _pro;
  bool get busy => _busy;
  String? get error => _error;

  /// Fail-closed: paid content stays locked unless a purchase is proven,
  /// even when RevenueCat cannot initialise. A cached entitlement from an
  /// earlier verified purchase still unlocks offline.
  bool get gating => !_pro;

  bool _isPro(CustomerInfo info) =>
      info.entitlements.active.containsKey(BillingConfig.entitlement);

  void _setPro(bool pro) {
    if (_pro == pro) return;
    _pro = pro;
    unawaitedCache(pro);
    notifyListeners();
  }

  Future<void> unawaitedCache(bool pro) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('pro_cached', pro);
    } catch (_) {
      // A cache write failure never changes the gate.
    }
  }

  /// Test hook: pretend the store resolved an entitlement, so a widget test can
  /// walk the paid screens without a store, a device or an account.
  @visibleForTesting
  void debugSetPro(bool value) => _setPro(value);

  /// Reads the entitlement the store holds, not the app's own cache.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('pro_cached') ?? false) _setPro(true);
    } catch (_) {
      // No cache is the locked state, which is the safe one.
    }
    final key = BillingConfig.apiKey;
    if (key.isEmpty) {
      debugPrint('billing: no SDK key for this platform, store is off');
      return;
    }
    try {
      await Purchases.configure(PurchasesConfiguration(key));
      _configured = true;
      Purchases.addCustomerInfoUpdateListener((info) => _setPro(_isPro(info)));
      _setPro(_isPro(await Purchases.getCustomerInfo()));
    } catch (e) {
      _configured = false;
      debugPrint('billing: could not reach the store: $e');
    }
    notifyListeners();
  }

  Package? _packageFor(Offerings all, String productId) {
    for (final offering in all.all.values) {
      for (final package in offering.availablePackages) {
        final id = package.storeProduct.identifier;
        // Google appends the base plan to subscription ids, so a lifetime
        // product matches exactly while a subscription matches by prefix.
        if (id == productId || id.startsWith('$productId:')) return package;
      }
    }
    return null;
  }

  /// The store's own formatted price, or null when the store has no such
  /// product. The app never invents a price.
  Future<String?> priceFor(String productId) async {
    if (!_configured) return null;
    final cached = _prices[productId];
    if (cached != null) return cached;
    try {
      final package = _packageFor(await Purchases.getOfferings(), productId);
      final price = package?.storeProduct.priceString;
      if (price == null || price.trim().isEmpty) return null;
      _prices[productId] = price;
      return price;
    } catch (e) {
      debugPrint('billing: offerings failed: $e');
      return null;
    }
  }

  /// Store-formatted prices for every product the store actually offers.
  Future<Map<String, String>> pricesFor(List<String> productIds) async {
    final out = <String, String>{};
    for (final id in productIds) {
      final price = await priceFor(id);
      if (price != null && price.trim().isNotEmpty) out[id] = price;
    }
    return out;
  }

  Future<PurchaseOutcome> buy(String productId) async {
    if (!_configured) return PurchaseOutcome.unavailable;
    if (_busy) return PurchaseOutcome.failed;
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      final package = _packageFor(await Purchases.getOfferings(), productId);
      if (package == null) return PurchaseOutcome.unavailable;
      final result = await Purchases.purchase(PurchaseParams.package(package));
      _setPro(_isPro(result.customerInfo));
      return _pro ? PurchaseOutcome.success : PurchaseOutcome.failed;
    } on PlatformException catch (e) {
      final code = PurchasesErrorHelper.getErrorCode(e);
      if (code == PurchasesErrorCode.purchaseCancelledError) {
        return PurchaseOutcome.cancelled;
      }
      _error = 'purchase';
      debugPrint('billing: purchase failed: $code');
      return PurchaseOutcome.failed;
    } catch (e) {
      _error = 'purchase';
      debugPrint('billing: purchase failed: $e');
      return PurchaseOutcome.failed;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> restore() async {
    if (!_configured) return false;
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      _setPro(_isPro(await Purchases.restorePurchases()));
      return _pro;
    } catch (e) {
      _error = 'restore';
      debugPrint('billing: restore failed: $e');
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }
}
