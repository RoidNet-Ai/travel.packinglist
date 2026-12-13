import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_packinglist/main.dart';
import 'package:travel_packinglist/packing.dart';

/// A sentence that ends on an Arabic comma, or the Arabic decimal separator
/// used between clauses instead of between digits, reads as unfinished. This
/// walks every screen and checks the text the user actually sees.
final _arabic = RegExp('[\u0600-\u06FF]');
final _digits = RegExp('[\u0660-\u0669\\d]');

List<String> faultsIn(String text) {
  final out = <String>[];
  // "، " is a joiner between two parts and is correct; a comma with nothing
  // after it ends a sentence.
  if (text.endsWith('\u060c')) out.add('sentence ends on a comma: $text');
  if (text.endsWith(',')) out.add('sentence ends on a latin comma: $text');
  for (var i = 0; i < text.length; i++) {
    if (text[i] != '\u066b') continue;
    final before = i > 0 ? text[i - 1] : '';
    final after = i + 1 < text.length ? text[i + 1] : '';
    if (!_digits.hasMatch(before) || !_digits.hasMatch(after)) {
      out.add('decimal separator used as punctuation: $text');
      break;
    }
  }
  if (_arabic.hasMatch(text) && text.contains(',')) {
    out.add('latin comma inside Arabic: $text');
  }
  return out;
}

void main() {
  testWidgets('no screen shows either fault', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'arabic': true});
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setBool('arabic', true);
    final model = Packing(prefs);

    final faults = <String>[];
    void audit(String where) {
      for (final t in tester.widgetList<Text>(find.byType(Text))) {
        final data = t.data;
        if (data == null || !_arabic.hasMatch(data)) continue;
        faults.addAll(faultsIn(data).map((f) => '$where: $f'));
      }
    }

    await tester.pumpWidget(PackingApp(model: model));
    await tester.pumpAndSettle();
    audit('templates');
    await tester.tap(find.text('رحلة إلى الشاطئ'));
    await tester.pumpAndSettle();
    audit('travellers');
    await tester.tap(find.text('التالي'));
    await tester.pumpAndSettle();
    audit('conditions');
    await tester.tap(find.text('جهّز قائمتي'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    model.depart = DateTime(2027, 1, 12);
    model.arrival = DateTime(2027, 1, 15);
    await model.save();
    await tester.pumpAndSettle();
    audit('trip-pass');
    await tester.tap(find.text('افتح قائمة الذهاب'));
    await tester.pumpAndSettle();
    audit('checklist');
    await tester.tap(find.text('العودة'));
    await tester.pumpAndSettle();
    audit('return-list');
    expect(faults, isEmpty, reason: faults.join('\n'));
  });
}
