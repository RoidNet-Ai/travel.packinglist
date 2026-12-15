import 'package:flutter_test/flutter_test.dart';
import 'package:travel_packinglist/templates.dart';
import 'package:travel_packinglist/upgrade/iap_config.dart';
import 'package:travel_packinglist/upgrade/pro_store.dart';

/// Three of the eight templates are free (35% rounded up) and the rest
/// are the paid tier. The gate fails closed: a build that cannot prove a
/// purchase keeps the paid templates locked.
void main() {
  test('a build with no store key fails closed', () {
    expect(ProStore.instance.configured, isFalse);
    expect(ProStore.instance.pro, isFalse);
    expect(ProStore.instance.gating, isTrue);
  });

  test('free tier is 35 percent of templates, rounded up', () {
    expect(IapConfig.freeTemplates, 3);
  });

  test('the free templates are fewer than the eight trip types', () {
    expect(Trip.values, hasLength(8));
    expect(IapConfig.freeTemplates, greaterThan(0));
    expect(IapConfig.freeTemplates, lessThan(Trip.values.length));
  });
}
