import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_packinglist/main.dart';
import 'package:travel_packinglist/packing.dart';

/// A line whose first strong character is a digit resolves its paragraph left
/// to right, so ١ من ١٤ can render as fourteen of one. Every Arabic line that
/// begins with a numeral has to carry its direction explicitly.
void main() {
  final startsWithDigit = RegExp(r'^[\u0660-\u0669]');

  testWidgets(
    'no Arabic line starting with a digit is left to resolve itself',
    (tester) async {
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

      final offenders = <String>[];
      void check(String where) {
        for (final w in tester.widgetList<Text>(find.byType(Text))) {
          final data = w.data ?? '';
          if (!startsWithDigit.hasMatch(data)) continue;
          if (w.textDirection == TextDirection.rtl) continue;
          offenders.add('$where: $data');
        }
      }

      check('templates');
      await tester.tap(find.text('رحلة إلى الشاطئ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('التالي'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('جهّز قائمتي'));
      await tester.pumpAndSettle(const Duration(seconds: 1));
      model.depart = DateTime(2027, 1, 12);
      model.arrival = DateTime(2027, 1, 15);
      await model.save();
      await tester.pumpAndSettle();
      check('trip pass');
      await tester.tap(find.text('افتح قائمة الذهاب'));
      await tester.pumpAndSettle();
      check('checklist');

      expect(offenders, isEmpty, reason: offenders.join('\n'));
    },
  );
}
