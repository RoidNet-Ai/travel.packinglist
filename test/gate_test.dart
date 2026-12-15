import 'package:flutter_test/flutter_test.dart';
import 'package:travel_packinglist/templates.dart';
import 'package:travel_packinglist/upgrade/iap_config.dart';
import 'package:travel_packinglist/upgrade/pro_store.dart';

/// Two templates are the free app and the rest are the paid tier, so the
/// counts have to leave something to sell, and a build that cannot take a
/// payment must lock nothing.
void main() {
  test('a build with no store key locks nothing', () {
    expect(ProStore.instance.configured, isFalse);
    expect(ProStore.instance.gating, isFalse);
  });

  test('the free templates are fewer than the eight trip types', () {
    expect(Trip.values, hasLength(8));
    expect(IapConfig.freeTemplates, greaterThan(0));
    expect(IapConfig.freeTemplates, lessThan(Trip.values.length));
  });
}
