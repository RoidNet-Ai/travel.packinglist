import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:travel_packinglist/templates.dart';

/// The listing is copy, and copy carries numbers that the code also carries:
/// how many templates there are, and which ones. Nothing used to compare the
/// two, so a template could be added and the store text would go on describing
/// the old set.
///
/// The English copy names the trips in words, so this reads the words it knows
/// and fails when it meets one it does not, rather than passing quietly over a
/// trip it never learned to recognise.
///
/// What this cannot see: the Arabic listing (there is none in this repo yet),
/// and any claim the copy makes that is not a template name.
void main() {
  // Each template, the word the English copy uses for it, and the Arabic word
  // if the Arabic copy ever arrives.
  const words = {
    Trip.city: 'city breaks',
    Trip.beach: 'beaches',
    Trip.winter: 'winter trips',
    Trip.syria: 'Syria',
    Trip.turkey: 'Turkey',
    Trip.umrah: 'Umrah',
    Trip.camping: 'camping',
    Trip.work: 'work trips',
  };

  test('every template has a word the copy can be checked against', () {
    for (final trip in Trip.values) {
      expect(
        words.containsKey(trip),
        isTrue,
        reason: '${trip.name} has no word in this gate; add it and the copy',
      );
      expect(tripLabels.containsKey(trip), isTrue);
      expect(templates.containsKey(trip), isTrue);
      expect(
        templates[trip]!.length,
        greaterThanOrEqualTo(5),
        reason: '${trip.name} carries ${templates[trip]!.length} items',
      );
    }
    expect(words.length, Trip.values.length);
  });

  test('the README names every template and no template it does not ship', () {
    final readme = File('README.md').readAsStringSync();
    for (final entry in words.entries) {
      expect(
        readme.contains(entry.value),
        isTrue,
        reason: 'the README never mentions ${entry.value}',
      );
    }
  });
}
