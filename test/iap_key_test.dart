// The RevenueCat key must be carried by the app, not only by a build flag.
// Committed, NOT run (no Flutter/Dart SDK in the agent environment).
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_packinglist/upgrade/pro_store.dart';

void main() {
  test('key resolves without a dart-define', () {
    expect(BillingConfig.androidKey, isNotEmpty);
    expect(BillingConfig.androidKey, startsWith('goog_'));
    expect(BillingConfig.iosKey, startsWith('appl_'));
  });
}
