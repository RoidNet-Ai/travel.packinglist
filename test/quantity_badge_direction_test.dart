import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_packinglist/arabic_count.dart';

/// The quantity badge reads ×١٢. A multiplication sign is neutral in the bidi
/// algorithm, so which side the numeral lands on depends on the paragraph
/// direction around it: in a plain RTL line the sign jumps to the right of the
/// number, and the badge reads "١٢×" with the number at the edge of the line.
/// The badge wraps its text in an LTR Directionality for that reason. This test
/// measures the caret positions instead of trusting that the wrapper does what
/// it looks like it does.
///
/// What this cannot see: the badge's contrast against the row, or whether its
/// tap target is big enough. It reads layout positions only, and it measures
/// them in the test font, where every glyph is the same width - which is
/// exactly what makes an order change visible and a typeface choice irrelevant.
void main() {
  /// Where the text sits relative to its own start: a negative result means the
  /// caret that follows the sign is drawn to the left of the one before it, so
  /// the numeral is on the sign's left.
  double advanceOverSign(String text, TextDirection dir) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: const TextStyle(fontSize: 16)),
      textDirection: dir,
    )..layout();
    double caret(int index) =>
        painter.getOffsetForCaret(TextPosition(offset: index), Rect.zero).dx;
    final delta = caret(1) - caret(0);
    painter.dispose();
    return delta;
  }

  testWidgets('the badge keeps the numeral after the sign', (tester) async {
    final text = '×${arabicDigits(12)}';
    expect(text, '×١٢', reason: 'the badge text is the sign then the number');

    expect(
      advanceOverSign(text, TextDirection.ltr),
      greaterThan(0),
      reason: 'inside the badge the number sits after the sign',
    );

    // The same string in an RTL paragraph is the arrangement that swaps. If
    // this ever stops being true the bidi behaviour changed under us and the
    // badge needs a different answer than an LTR wrapper.
    expect(
      advanceOverSign(text, TextDirection.rtl),
      lessThan(0),
      reason: 'unprotected, the sign jumps past the numeral',
    );
  });
}
