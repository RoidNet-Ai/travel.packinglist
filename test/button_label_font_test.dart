// A button label is drawn in the family its ButtonStyle names, and a
// ButtonStyle.textStyle is applied as the root style for that label: it does
// not inherit the theme's fontFamily. A bare `TextStyle(fontSize: 18)` there
// therefore resolves to the default face, which on this app is the bundled
// Noto Sans - a Latin-only cut. Arabic set in it draws as hollow boxes.
//
// THE DEFECT THIS EXISTS FOR. The Arabic build's rewarded-video card shipped a
// row of empty squares where "شاهد فيديو وافتح قالبًا" should be, while the
// sentence directly under it, an ordinary Text, was Arabic and correct. The
// glyph-coverage gate passed it: that gate asks whether the app's faces
// together carry every character, and Almarai carries all of it. The question
// it never asked is which face a given style actually selects.
//
// The rule here is narrow on purpose. Only styles inside FilledButton /
// OutlinedButton / TextButton / ElevatedButton styleFrom, or inside a
// ButtonStyle, are checked: a Text's textStyle does inherit the theme family,
// so dropping the family there is not the same bug.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show FontWeight;
import 'package:travel_packinglist/core/type.dart' show packingButtonLabel;

/// The source span of each `styleFrom(` / `ButtonStyle(` call, parens matched.
List<(int, String)> _styleSpans(String src) {
  final spans = <(int, String)>[];
  for (final marker in ['styleFrom(', 'ButtonStyle(']) {
    var i = src.indexOf(marker);
    while (i != -1) {
      var depth = 0;
      var j = i + marker.length - 1;
      for (; j < src.length; j++) {
        if (src[j] == '(') {
          depth++;
        } else if (src[j] == ')') {
          depth--;
          if (depth == 0) break;
        }
      }
      spans.add((i, src.substring(i, j + 1)));
      i = src.indexOf(marker, i + marker.length);
    }
  }
  return spans;
}

int _lineOf(String src, int offset) =>
    '\n'.allMatches(src.substring(0, offset)).length + 1;

void main() {
  test('every button style names the family its label is drawn in', () {
    final files =
        Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    expect(files, isNotEmpty, reason: 'no sources found, so nothing was checked');

    var styles = 0;
    final offenders = <String>[];
    for (final file in files) {
      final src = file.readAsStringSync();
      for (final (at, span) in _styleSpans(src)) {
        var i = span.indexOf('textStyle:');
        while (i != -1) {
          styles++;
          final open = span.indexOf('(', i);
          var depth = 0;
          var j = open;
          for (; j < span.length; j++) {
            if (span[j] == '(') {
              depth++;
            } else if (span[j] == ')') {
              depth--;
              if (depth == 0) break;
            }
          }
          // From `textStyle:` itself, so a call's own name is part of what
          // is examined, not only its argument list.
          final expr = open == -1 ? '' : span.substring(i, j + 1);
          // Either the style names a family itself, or it is built by the one
          // helper that names it (lib/core/type.dart), which is the point of
          // having the helper.
          if (!expr.contains('fontFamily') &&
              !expr.contains('packingButtonLabel(')) {
            offenders.add(
              '${file.path}:${_lineOf(src, at + i)} '
              '${expr.replaceAll(RegExp(r'\s+'), ' ').trim()}',
            );
          }
          i = span.indexOf('textStyle:', i + 1);
        }
      }
    }

    // The helper has to keep naming a family, or every call above passes on a
    // technicality.
    final helper = File('lib/core/type.dart').readAsStringSync();
    expect(
      helper.contains("fontFamily: ar ? 'Almarai' : 'Noto Sans'"),
      isTrue,
      reason: 'lib/core/type.dart no longer names the app family, so every '
          'button label built through it is drawn in the default face',
    );

    // A count, so a scan that matched nothing cannot pass as a clean sheet.
    expect(
      styles,
      greaterThan(4),
      reason: 'only $styles button text styles were found, too few to be the '
          'app\'s buttons',
    );
    expect(
      offenders.toSet(),
      isEmpty,
      reason:
          'these button label styles name no font family, so their labels are '
          'drawn in the default face and Arabic in them is tofu:\n'
          '${offenders.toSet().join('\n')}',
    );
  });

  test('the helper resolves each language to the face that can draw it', () {
    final ar = packingButtonLabel(true, 18, FontWeight.w800);
    expect(ar.fontFamily, 'Almarai');
    expect(ar.fontFamilyFallback, contains('Almarai'));
    final en = packingButtonLabel(false, 18, FontWeight.w800);
    expect(en.fontFamily, 'Noto Sans');
    expect(
      en.fontFamilyFallback,
      contains('Almarai'),
      reason: 'the English face is the Latin-only cut, so a stray Arabic '
          'character in an English label has to reach Almarai through the '
          'fallback rather than draw as a box',
    );
  });
}
