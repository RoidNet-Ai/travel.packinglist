import 'package:flutter_test/flutter_test.dart';
import 'package:travel_packinglist/arabic_count.dart';
import 'package:travel_packinglist/templates.dart';

/// Arabic counts agree with their noun. One is the number itself, two has its
/// own dual, three to ten the plural, eleven and up the singular, and the few
/// and many forms follow the last two digits.
void main() {
  String bags(int n) => arabicCount(
    n,
    one: 'وحقيبة أخرى',
    two: 'وحقيبتان أخريان',
    few: 'حقائب أخرى',
    many: 'حقيبة أخرى',
  );

  test('the form follows the number', () {
    expect(bags(1), 'وحقيبة أخرى');
    expect(bags(2), 'وحقيبتان أخريان');
    expect(bags(3), '3 حقائب أخرى');
    expect(bags(10), '10 حقائب أخرى');
    expect(bags(11), '11 حقيبة أخرى');
    expect(bags(100), '100 حقيبة أخرى');
    expect(bags(101), '101 حقيبة أخرى');
    expect(bags(102), '102 حقيبة أخرى');
    expect(bags(103), '103 حقائب أخرى');
    expect(bags(111), '111 حقيبة أخرى');
  });

  test('the app has three bags, so the more-bags line cannot appear', () {
    expect(
      Bag.values.length,
      lessThanOrEqualTo(3),
      reason:
          'A fourth bag makes the "more bags" line in رحلاتي live for the '
          'first time. That line is now built by arabicCount, but check the '
          'wording on a device before shipping it, because nothing has ever '
          'rendered it.',
    );
  });
}
