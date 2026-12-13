import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_packinglist/main.dart';
import 'package:travel_packinglist/packing.dart';

/// Arabic counts agree with the noun: one takes the singular, two the dual,
/// three to ten the plural, eleven and up the singular again, and zero the
/// singular too. The trip line is the one place both counts are shown.
void main() {
  Future<Packing> tripWith(
    WidgetTester tester,
    DateTime? depart,
    DateTime? arrival,
  ) async {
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
    model.depart = depart;
    model.arrival = arrival;
    await model.save();
    await tester.pumpAndSettle();
    return model;
  }

  testWidgets('a trip with no nights says ٠ ليلة, not ٠ ليالٍ', (tester) async {
    await tripWith(tester, DateTime(2027, 1, 12), DateTime(2027, 1, 12));
    expect(find.textContaining('ليلة'), findsWidgets);
    expect(
      find.textContaining('ليالٍ'),
      findsNothing,
      reason: 'zero nights must not take the plural',
    );
  });
}
