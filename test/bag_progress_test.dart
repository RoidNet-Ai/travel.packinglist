import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_packinglist/main.dart' hide arabicDigits;
import 'package:travel_packinglist/arabic_count.dart' show arabicDigits;
import 'package:travel_packinglist/packing.dart';
import 'package:travel_packinglist/templates.dart';

/// A family packs one bag at a time. The list said how much of the whole trip
/// was done; each section now says how far its own bag has got, in Arabic
/// numerals like every other count.
void main() {
  testWidgets('each bag section counts its own items', (tester) async {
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
    await tester.tap(find.text('افتح قائمة الذهاب'));
    await tester.pumpAndSettle();

    // Every bag section says how far that bag has got, in Arabic numerals.
    expect(find.text('حقيبة اليد'), findsOneWidget);
    // Counted from the list, not written down: a template that gains an item
    // must not leave this asserting yesterday's number.
    final dayItems = model
        .items(returning: false)
        .where((i) => i.entry.$1 == Bag.day)
        .length;
    expect(
      find.text('${arabicDigits(0)} من ${arabicDigits(dayItems)}'),
      findsOneWidget,
    );
    // The header still carries the trip total, which is a different number.
    expect(find.textContaining('من أصل'), findsOneWidget);
  });
}
