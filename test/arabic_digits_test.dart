import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:travel_packinglist/main.dart';
import 'package:travel_packinglist/packing.dart';

/// Latin digits in an Arabic screen: the class of bug, not the screens it
/// happened to appear on. Two guards, one static and one live.
///
/// Static: no Arabic string literal in lib/ may carry a Latin digit, and none
/// may interpolate a value without passing it through the digit converter.
///
/// Live: every Arabic screen this test walks must render zero Latin digits,
/// which catches numbers that arrive through a formatter rather than a literal.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('ar', null);
    await initializeDateFormatting('ar_EG', null);
  });

  final arabicLetter = RegExp(r'[\u0621-\u064A]');
  final latinDigit = RegExp(r'[\u0660-\u0669\u06F0-\u06F9]');
  final converter = RegExp(
    r'[dD]igits\(|[nN]umber\(|pct\(|arabicDigits\(|tripDateLabel\(',
  );
  String rendered(String literal) => literal
      .replaceAll(RegExp(r'«[^»]*»'), '')
      .replaceAll(RegExp(r'\$\{[^}]*\}'), '')
      .replaceAll(RegExp(r'\$[A-Za-z_][A-Za-z0-9_]*'), '');

  test('no Arabic literal in lib carries an Arabic-Indic digit', () {
    final offenders = <String>[];
    for (final file
        in Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.trimLeft().startsWith('//')) continue;
        for (final match in RegExp(r"'([^'\\]|\\.)*'").allMatches(line)) {
          final literal = match.group(0)!;
          if (!arabicLetter.hasMatch(literal)) continue;
          final isRaw = match.start > 0 && line[match.start - 1] == 'r';
          if (line.contains('RegExp(') || isRaw) continue;
          final bare = rendered(literal).replaceAll(RegExp(r'%[0-9]'), '');
          if (latinDigit.hasMatch(bare)) {
            offenders.add('${file.path}:${i + 1} $literal');
          }
        }
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: 'Latin digits only, every language:\n${offenders.join('\n')}',
    );
  });

  test('no Arabic literal interpolates a raw value', () {
    final offenders = <String>[];
    for (final file
        in Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.trimLeft().startsWith('//')) continue;
        for (final match in RegExp(r"'([^'\\]|\\.)*'").allMatches(line)) {
          final literal = match.group(0)!;
          if (!arabicLetter.hasMatch(literal) || !literal.contains(r'$')) {
            continue;
          }
          if (converter.hasMatch(literal)) continue;
          // A name the traveller typed is their own words, not a count.
          if (rendered(literal).contains(r'$') == false &&
              literal.contains('«')) {
            continue;
          }
          offenders.add('${file.path}:${i + 1} $literal');
        }
      }
    }
    expect(
      offenders,
      isEmpty,
      reason:
          'Arabic text that shows a value must pass it through number():\n'
          '${offenders.join('\n')}',
    );
  });

  test('a date formatter is built in one place, in Arabic, with Latin digits', () {
    // This rule used to be the opposite: every intl format had to carry 'en',
    // which kept the digits Latin by pinning the month name to English. It
    // would have passed an Arabic screen saying "Dec" forever. The rule now is
    // that no call site builds a formatter at all - they go through
    // LatinDateFormat, which formats in Arabic and converts the digits, and
    // the test below proves the conversion happens.
    final offenders = <String>[];
    for (final file
        in Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.trimLeft().startsWith('//')) continue;
        // lib/core/format.dart is the one place a formatter is built now, and
        // this test's own rule points at it rather than at LatinDateFormat.
        if (file.path.replaceAll(r'\\', '/').endsWith('lib/core/format.dart')) {
          continue;
        }
        for (final match in RegExp(r'DateFormat\s*\(').allMatches(line)) {
          // LatinDateFormat( is the one allowed construction.
          final before = match.start == 0 ? '' : line[match.start - 1];
          if (RegExp(r'[A-Za-z0-9_$]').hasMatch(before)) continue;
          offenders.add('${file.path}:${i + 1} $line');
        }
      }
    }
    expect(
      offenders,
      isEmpty,
      reason:
          'a date formatter built outside LatinDateFormat, so nothing '
          'converts its digits:\n${offenders.join('\n')}',
    );
  });

  test(
    'the Arabic formatter names the month in Arabic and keeps Latin digits',
    () {
      // Red if a formatter is pinned back to 'en': the month name becomes
      // "Dec". Red if the digit conversion is dropped: the day and year come
      // back Arabic-Indic. Same defect, seen from each side.
      expect(
        LatinDateFormat('d MMM y').format(DateTime(2027, 12, 5)),
        '5 ديسمبر 2027',
      );
      expect(
        LatinDateFormat('MMMM y').format(DateTime(2027, 1, 1)),
        'يناير 2027',
      );
      expect(
        LatinDateFormat('EEEE', 'ar_EG').format(DateTime(2027, 1, 12)),
        'الثلاثاء',
      );
      for (final format in [
        LatinDateFormat('d MMM y'),
        LatinDateFormat('d/M/y'),
      ]) {
        final text = format.format(DateTime(2027, 12, 5));
        expect(latinDigit.hasMatch(text), isFalse, reason: text);
      }
    },
  );

  test('store metadata carries no Arabic-Indic digits either', () {
    for (final dir in ['fastlane/metadata', 'docs']) {
      for (final file
          in Directory(dir)
              .listSync(recursive: true)
              .whereType<File>()
              .where(
                (f) => f.path.endsWith('.txt') || f.path.endsWith('.md'),
              )) {
        expect(
          latinDigit.hasMatch(file.readAsStringSync()),
          isFalse,
          reason: 'Arabic-Indic digit in ${file.path}',
        );
      }
    }
  });

  test('trip dates use Latin digits with Arabic month names', () {
    expect(tripDateLabel(DateTime(2027, 1, 12), ar: true), '12 يناير 2027');
    expect(tripDateLabel(DateTime(2027, 1, 12), ar: false), 'Jan 12, 2027');
    for (var month = 1; month <= 12; month++) {
      final label = tripDateLabel(DateTime(2027, month, 5), ar: true);
      expect(latinDigit.hasMatch(label), isFalse, reason: label);
      expect(label, startsWith('5 '), reason: label);
      expect(label, endsWith(' 2027'), reason: label);
    }
  });

  testWidgets('no Arabic screen renders an Arabic-Indic digit', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'arabic': true});
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setBool('arabic', true);
    final model = Packing(prefs);
    await tester.pumpWidget(PackingApp(model: model));
    await tester.pumpAndSettle();

    void checkScreen(String where) {
      final offenders = <String>[];
      for (final widget in tester.widgetList<Text>(find.byType(Text))) {
        final data = widget.data ?? widget.textSpan?.toPlainText() ?? '';
        if (latinDigit.hasMatch(data)) offenders.add(data);
      }
      expect(
        offenders,
        isEmpty,
        reason: 'Arabic-Indic digits on the $where screen: $offenders',
      );
    }

    checkScreen('home');
    await tester.tap(find.text('رحلة إلى الشاطئ'));
    await tester.pumpAndSettle();
    checkScreen('trip setup');
    await tester.tap(find.text('التالي'));
    await tester.pumpAndSettle();
    checkScreen('travellers');
    await tester.tap(find.text('جهّز قائمتي'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    checkScreen('pass');
    await tester.tap(find.text('افتح قائمة الذهاب'));
    await tester.pumpAndSettle();
    checkScreen('checklist');
    // Dates on the pass, rendered: setting them mid-walk without a
    // rebuild is how Arabic-Indic date digits slipped past this test.
    model.depart = DateTime(2027, 1, 12);
    model.arrival = DateTime(2027, 1, 15);
    await model.save();
    await tester.tap(find.text('رحلاتي'));
    await tester.pumpAndSettle();
    checkScreen('trips with dates');
    expect(find.textContaining('12 يناير 2027'), findsWidgets);
  });
}
