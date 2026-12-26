// The hero's scene lives in a strip beside the text, and its own comment
// promises the two never overlap. The plane is drawn about an anchor with its
// own size and rotation, so "it looks fine at 68px" is not the claim: the claim
// is that its whole outline sits inside the strip at every width and height the
// app builds. That is what this holds.
import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:travel_packinglist/travel_art.dart';

void main() {
  test('the plane fits inside the strip at every width the app uses', () {
    // Compact is 68 and the full strip is 92 (lib/travel_art.dart); the rest of
    // the range covers a text scale or a layout that changes them later.
    var checked = 0;
    final spills = <String>[];
    for (var w = 24.0; w <= 240.0; w += 4) {
      for (var h = 24.0; h <= 900.0; h += 37) {
        checked++;
        final box = planeOutline(Size(w, h));
        if (box.left < 0 || box.top < 0 || box.right > w || box.bottom > h) {
          spills.add(
            'strip ${w}x$h: plane $box',
          );
        }
      }
    }
    expect(checked, greaterThan(500), reason: 'the sweep looked at $checked');
    expect(spills, isEmpty, reason: spills.take(8).join('\n'));
  });

  test('the check can fail: the old anchor puts the plane past the edge', () {
    // The placement this replaced: anchor at end + (0.10w, -0.03h), size 0.52w.
    const w = 68.0, h = 300.0;
    const s = 0.52 * w;
    final oldRight = (0.62 * w + 0.10 * w) + (0.0112 + 0.7439) * s;
    expect(
      oldRight,
      greaterThan(w),
      reason: 'the old anchor is what spilled; if this ever passes, the '
          'measurement of the plane outline is wrong',
    );
    expect(planeOutline(const Size(w, h)).right, lessThanOrEqualTo(w));
  });
}
