import 'package:material_ui/material_ui.dart';
import 'package:travel_packinglist/main.dart';
import 'package:flutter_test/flutter_test.dart';

/// In Arabic, "تم تجهيز 5 من أصل 18" is a run of digits inside RTL text.
/// Digits are weak-directional, so a naive string can reorder the two numbers
/// and read "18 من أصل 5" - a lie about how much is packed. This measures
/// where each number actually lands instead of trusting the eye.
List<double> _lefts(String text) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: const TextStyle(fontSize: 16, fontFamily: 'Almarai'),
    ),
    textDirection: TextDirection.rtl,
  )..layout();
  final lefts = <double>[];
  var offset = 0;
  var inRun = false;
  for (final ch in text.characters) {
    final isDigit =
        '\u0660\u0661\u0662\u0663\u0664\u0665\u0666\u0667\u0668\u0669'.contains(
          ch,
        );
    if (isDigit && !inRun) {
      final boxes = painter.getBoxesForSelection(
        TextSelection(baseOffset: offset, extentOffset: offset + 1),
      );
      lefts.add(boxes.isEmpty ? double.nan : boxes.first.left);
    }
    inRun = isDigit;
    offset += ch.length;
  }
  return lefts;
}

void main() {
  test('the checked count stays on the right of the total in Arabic', () {
    const text = 'تم تجهيز 5 من أصل 18';
    final lefts = _lefts(text).where((v) => !v.isNaN).toList();
    expect(lefts.length, 2, reason: 'two numbers laid out');
    // RTL: the first number in the sentence sits further right (larger x).
    expect(lefts[0], greaterThan(lefts[1]));
  });

  test('the percent sign stays after its number in Arabic', () {
    // Exactly how the ticket builds it: an isolate around number + sign.
    final text = '${pctLabel(3, ar: true)} جاهزة';
    final painter = TextPainter(
      text: TextSpan(text: text, style: const TextStyle(fontSize: 16)),
      textDirection: TextDirection.rtl,
    )..layout();
    double leftOf(String needle) {
      final at = text.indexOf(needle);
      final boxes = painter.getBoxesForSelection(
        TextSelection(baseOffset: at, extentOffset: at + 1),
      );
      return boxes.isEmpty ? double.nan : boxes.first.left;
    }

    // On screen the sign has to sit to the LEFT of the number, so reading
    // right to left gives "3٪" with the number first, the way Arabic UIs
    // write it. Without the isolate the pair landed the other way round.
    expect(leftOf('٪'), lessThan(leftOf('\u0663')));
  });

  test('the English line keeps the sign after its number', () {
    const text = '0% packed';
    final painter = TextPainter(
      text: const TextSpan(text: text, style: TextStyle(fontSize: 16)),
      textDirection: TextDirection.ltr,
    )..layout();
    double leftOf(String needle) {
      final at = text.indexOf(needle);
      final boxes = painter.getBoxesForSelection(
        TextSelection(baseOffset: at, extentOffset: at + 1),
      );
      return boxes.isEmpty ? double.nan : boxes.first.left;
    }

    // The Arabic fix must not have dragged English along with it.
    expect(leftOf('%'), greaterThan(leftOf('0')));
  });
}
