import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_packinglist/main.dart';

/// A percent is a number next to a sign. In Arabic the sign carries its own
/// dots and the zero is itself a dot, so the pair needs a thin space between
/// them and the sign must sit on the left of the number on screen.
void main() {
  test('the Arabic percent keeps a thin space before the number', () {
    expect(pctLabel(0, ar: true), '\u2066٪\u20090\u2069');
    expect(
      pctLabel(45, ar: true),
      '\u2066٪\u200945\u2069'.replaceAll('45', '45'),
    );
    expect(pctLabel(0, ar: true).contains('\u2009'), isTrue);
    expect(pctLabel(0, ar: false), '\u20660%\u2069');
  });

  test('on screen the sign sits left of the number', () {
    final painter = TextPainter(
      text: TextSpan(
        text: pctLabel(0, ar: true),
        style: const TextStyle(fontSize: 14),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    final boxes = painter.getBoxesForSelection(
      const TextSelection(baseOffset: 0, extentOffset: 5),
    );
    expect(boxes, isNotEmpty);
    // Sign (offset 1) must end before the zero (offset 3) begins.
    final sign = painter.getBoxesForSelection(
      const TextSelection(baseOffset: 1, extentOffset: 2),
    );
    final zero = painter.getBoxesForSelection(
      const TextSelection(baseOffset: 3, extentOffset: 4),
    );
    expect(sign, isNotEmpty);
    expect(zero, isNotEmpty);
    expect(
      sign.first.right,
      lessThan(zero.first.left),
      reason: 'the zero is not clear of the sign',
    );
  });
}
