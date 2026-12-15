// Every character the app can put on screen has to be drawn by a face the app
// carries. The theme names Almarai for Arabic and Noto Sans for English, each
// with the other behind it, so nothing falls through to the device font; this
// holds the copy to those two files. A character neither face maps draws as a
// hollow box on the phone, and a box in a screenshot is cheap to miss.
//
// The strings are literals in lib/ rather than an ARB table: this app writes its
// two languages side by side at the call site, so the literals are the shipped
// copy.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// The codepoints a TrueType file actually maps, read from its cmap table.
///
/// Format 4 is resolved through idRangeOffset and idDelta rather than read as a
/// flat start..end range: a code inside a segment can still map to glyph 0, and
/// treating the range as coverage would pass text the font cannot draw. Format
/// 12 groups that start at glyph 0 are skipped for the same reason.
class _Face {
  _Face(this.path) {
    _read(File(path).readAsBytesSync());
  }

  final String path;
  final Set<int> codePoints = <int>{};

  int _u16(ByteData d, int o) => d.getUint16(o, Endian.big);
  int _u32(ByteData d, int o) => d.getUint32(o, Endian.big);

  void _read(Uint8List bytes) {
    final d = ByteData.sublistView(bytes);
    final tables = <String, int>{};
    final count = _u16(d, 4);
    for (var i = 0; i < count; i++) {
      final rec = 12 + i * 16;
      tables[String.fromCharCodes(bytes.sublist(rec, rec + 4))] = _u32(
        d,
        rec + 8,
      );
    }
    final cmap = tables['cmap'];
    if (cmap == null) throw StateError('$path has no cmap table');
    final subtables = _u16(d, cmap + 2);
    for (var i = 0; i < subtables; i++) {
      final rec = cmap + 4 + i * 8;
      final sub = cmap + _u32(d, rec + 4);
      switch (_u16(d, sub)) {
        case 4:
          final segX2 = _u16(d, sub + 6);
          final segs = segX2 ~/ 2;
          final endBase = sub + 14;
          final startBase = endBase + segX2 + 2;
          final deltaBase = startBase + segX2;
          final rangeBase = deltaBase + segX2;
          for (var s = 0; s < segs; s++) {
            final start = _u16(d, startBase + s * 2);
            final end = _u16(d, endBase + s * 2);
            if (start == 0xFFFF) continue;
            final delta = d.getInt16(deltaBase + s * 2, Endian.big);
            final rangeOffset = _u16(d, rangeBase + s * 2);
            for (var c = start; c <= end; c++) {
              var glyph = rangeOffset == 0
                  ? (c + delta) & 0xFFFF
                  : _u16(d, rangeBase + s * 2 + rangeOffset + (c - start) * 2);
              if (rangeOffset != 0 && glyph != 0) {
                glyph = (glyph + delta) & 0xFFFF;
              }
              if (glyph != 0) codePoints.add(c);
            }
          }
        case 12:
          final groups = _u32(d, sub + 12);
          for (var g = 0; g < groups; g++) {
            final go = sub + 16 + g * 12;
            final start = _u32(d, go);
            final end = _u32(d, go + 4);
            final glyph = _u32(d, go + 8);
            if (glyph == 0) continue;
            for (var c = start; c <= end; c++) {
              codePoints.add(c);
            }
          }
      }
    }
    if (codePoints.isEmpty) throw StateError('$path has an empty cmap');
  }
}

/// The string literals in a Dart source file, with the line each starts on.
/// A small scanner rather than a regular expression: the copy is full of quotes
/// and apostrophes, and a pattern for it is one escaping mistake away from
/// quietly matching nothing, which is the failure this test cannot afford.
List<(int, String)> _literals(File file) {
  final source = file.readAsStringSync();
  final out = <(int, String)>[];
  var line = 1;
  var i = 0;
  while (i < source.length) {
    final ch = source[i];
    if (ch == '\n') {
      line++;
      i++;
      continue;
    }
    if (ch != "'" && ch != '"') {
      i++;
      continue;
    }
    final quote = ch;
    final startLine = line;
    final start = i;
    i++;
    while (i < source.length) {
      final c = source[i];
      if (c == '\\') {
        i += 2;
        continue;
      }
      if (c == '\n') {
        // An unterminated literal: not a string, so leave it alone.
        break;
      }
      if (c == quote) {
        out.add((startLine, source.substring(start, i + 1)));
        i++;
        break;
      }
      i++;
    }
  }
  return out;
}

void main() {
  // Built inside each test: reading a file at the top level runs before any
  // test exists, and an assertion there has nowhere to report to.
  List<_Face> faces() => [
    _Face('assets/fonts/Almarai-Regular.ttf'),
    _Face('assets/fonts/Almarai-Bold.ttf'),
    _Face('assets/fonts/NotoSans-Regular.ttf'),
  ];

  test('every character in the shipped copy is carried by a shipped face', () {
    final covered = <int>{for (final f in faces()) ...f.codePoints};
    final files =
        Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    expect(
      files,
      isNotEmpty,
      reason: 'no sources found, so nothing was checked',
    );

    var strings = 0;
    var characters = 0;
    final missing = <String>[];
    for (final file in files) {
      for (final (line, text) in _literals(file)) {
        strings++;
        characters += text.length;
        for (final rune in text.runes) {
          if (!covered.contains(rune)) {
            final hex = rune.toRadixString(16).toUpperCase().padLeft(4, '0');
            final shown = text.length > 48
                ? '${text.substring(0, 48)}...'
                : text;
            missing.add('U+$hex in ${file.path}:$line "$shown"');
          }
        }
      }
    }

    // Counts, so a read that found nothing cannot pass as a clean sheet.
    expect(
      strings,
      greaterThan(400),
      reason:
          'only $strings literals were read, which is too few to be the '
          'shipped copy',
    );
    expect(
      characters,
      greaterThan(8000),
      reason: 'only $characters characters were read',
    );
    expect(
      missing.toSet(),
      isEmpty,
      reason:
          'these characters are in the shipped copy and in no face the app '
          'carries, so they draw as hollow boxes:\n${missing.toSet().join('\n')}',
    );
  });

  test('the check can fail: a face does not carry what it does not have', () {
    final f = faces();
    expect(
      f[2].codePoints.contains(0x0627),
      isFalse,
      reason:
          'Noto Sans has no Arabic, so a parser that read nothing could '
          'not pass this',
    );
    expect(
      f[0].codePoints.contains(0x1F600),
      isFalse,
      reason: 'Almarai has no emoji',
    );
    expect(
      f[0].codePoints.contains(0x2013),
      isTrue,
      reason: 'the en dash the app uses in a date range',
    );
  });
}
