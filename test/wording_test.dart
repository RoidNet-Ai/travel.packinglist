import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Two kinds of drift this catches, both of which a reader notices before the
/// developer does:
///
/// 1. One action, two wordings. The same button was labelled إضافة واحد on the
///    traveller counter and أضف واحدًا on the item counter; إنقاص واحد and
///    أنقص واحدًا likewise. Both now read as the imperative, the way Arabic
///    labels a button.
/// 2. Arabic that is grammatical but not what a person says: واحد عن كل يوم
///    for "one per day", and يُحسب حسب عدد الليالي, which says "counted
///    according to according to".
///
/// What this cannot see: it reads the source text, not the screen. A string
/// that is right here can still be clipped or misplaced in the layout, so the
/// emulator frames remain the check for that.
void main() {
  final src = File('lib/main.dart').readAsStringSync();
  final pairs = RegExp(
    r"txt\(\s*'((?:[^'\\]|\\.)*)'\s*,\s*'((?:[^'\\]|\\.)*)'\s*\)",
  ).allMatches(src).map((m) => (en: m[1]!, ar: m[2]!)).toList();

  test('the source still holds the Arabic pairs this file reasons about', () {
    // A silently empty scan is not a pass: if the pattern stops matching, say so.
    expect(
      pairs.length,
      greaterThan(50),
      reason: 'found ${pairs.length} pairs',
    );
  });

  test('one action keeps one Arabic wording', () {
    String? wordingOf(String en) {
      final found = pairs.where((p) => p.en == en).map((p) => p.ar).toSet();
      return found.length == 1 ? found.single : null;
    }

    for (final group in [
      ['Add one', 'One more'],
      ['Remove one', 'One fewer'],
    ]) {
      final wordings = {
        for (final en in group)
          if (wordingOf(en) != null) wordingOf(en)!,
      };
      expect(
        wordings.length,
        1,
        reason: '${group.join(" / ")} are the same action: $wordings',
      );
      expect(
        wordings.single,
        group.first.startsWith('Add') ? 'أضف واحدًا' : 'أنقص واحدًا',
      );
    }
  });

  test('no Arabic phrase repeats a word or leans on عن where لكل belongs', () {
    for (final p in pairs) {
      expect(
        RegExp(r'عن كل يوم').hasMatch(p.ar),
        isFalse,
        reason: '"one per day" reads واحد لكل يوم: ${p.ar}',
      );
      expect(
        RegExp(r'حسب حسب').hasMatch(p.ar),
        isFalse,
        reason: 'the phrase says "according to" twice: ${p.ar}',
      );
    }
    expect(pairs.where((p) => p.en == 'One per day').single.ar, 'واحد لكل يوم');
    expect(
      pairs.where((p) => p.en == 'Follows the trip length').single.ar,
      'يتبع عدد ليالي الرحلة',
    );
  });

  test('every tooltip a test reaches for is a label the app still has', () {
    // The device walk taps by tooltip. When a label is reworded the app runs
    // fine and the walk dies on "Bad state: No element", which looks like a
    // broken build rather than a renamed string. This holds the two together.
    // Any Arabic literal in the app counts, not only the txt() pairs: some
    // labels are built in a conditional, which the pair pattern skips.
    final arabicLiteral = RegExp(
      r"'((?:[^'\\]|\\.)*[\u0600-\u06FF](?:[^'\\]|\\.)*)'",
    );
    final appLabels = arabicLiteral.allMatches(src).map((m) => m[1]!).toSet();
    final tooltips = RegExp(r"find\.byTooltip\(\s*'((?:[^'\\]|\\.)*)'")
        .allMatches(
          [
            File('integration_test/app_test.dart').readAsStringSync(),
            for (final f in Directory('test').listSync())
              if (f is File && f.path.endsWith('.dart')) f.readAsStringSync(),
          ].join('\n'),
        )
        .map((m) => m[1]!)
        .toSet();
    expect(tooltips, isNotEmpty, reason: 'no tooltip lookups were found');
    for (final label in tooltips) {
      expect(
        appLabels,
        contains(label),
        reason: 'no label "$label" in the app',
      );
    }
  });
}
