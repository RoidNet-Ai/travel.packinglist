import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_packinglist/main.dart';
import 'package:travel_packinglist/packing.dart';

/// The trips screen used to say "0 of 33 packed" in words only, on a card with
/// nothing else on it. The bar is what a person reads at a glance when picking
/// which trip to open, and it has to move when the trip does.
void main() {
  Future<Packing> buildTrip(WidgetTester tester) async {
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
    return model;
  }

  testWidgets('a fresh trip shows an empty bar, and the bar fills as it is '
      'packed', (tester) async {
    await buildTrip(tester);
    await tester.tap(find.text('رحلاتي'));
    await tester.pumpAndSettle();

    final bars = find.byType(LinearProgressIndicator);
    expect(bars, findsOneWidget);
    expect(
      tester.widget<LinearProgressIndicator>(bars).value,
      0,
      reason: 'a trip with nothing packed must not show progress',
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('the bar moves once something in the trip is packed', (
    tester,
  ) async {
    final model = await buildTrip(tester);
    model.outgoing.add(model.items(returning: false).first.id);
    await model.save();
    await tester.pumpAndSettle();
    await tester.tap(find.text('رحلاتي'));
    await tester.pumpAndSettle();
    final moved = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(moved.value, greaterThan(0));
    expect(tester.takeException(), isNull);
  });
}
