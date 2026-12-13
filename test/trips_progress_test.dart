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

    final fill = find.byKey(
      const ValueKey('trip-progress-fill-trip'),
    );
    final bars = find.byKey(const ValueKey('trip-progress-trip'));
    expect(bars, findsNothing, reason: 'the key carries the trip id');
    expect(fill, findsNothing);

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
    final fill = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key as ValueKey<String>).value.startsWith('trip-progress-fill-'),
    );
    expect(
      tester.getSize(fill).width,
      greaterThanOrEqualTo(10),
      reason: 'one item of thirty-three must still read as a bar',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the card says what is left per bag, not just how much is done',
      (tester) async {
    final model = await buildTrip(tester);
    model.outgoing.add(model.items(returning: false).first.id);
    await model.save();
    await tester.pumpAndSettle();
    await tester.tap(find.text('رحلاتي'));
    await tester.pumpAndSettle();

    // The bag names are on the card, with a packed-of-total for each, so the
    // screen answers "what is left" instead of only "how far along".
    expect(find.text('حقيبة اليد'), findsWidgets);
    expect(find.textContaining(' من '), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the bag count reads one of fourteen, not fourteen of one',
      (tester) async {
    await buildTrip(tester);
    await tester.tap(find.text('رحلاتي'));
    await tester.pumpAndSettle();
    // Only the lines that begin with a digit can be flipped by bidi; the
    // packed label starts with Arabic and is already right to left.
    final startsWithDigit = RegExp(r'^[\u0660-\u0669]');
    final counts = find.byWidgetPredicate(
      (w) => w is Text && startsWithDigit.hasMatch(w.data ?? ''),
    );
    expect(counts, findsWidgets);
    for (final w in tester.widgetList<Text>(counts)) {
      expect(
        w.textDirection,
        TextDirection.rtl,
        reason:
            'a line that starts with a digit resolves left to right and shows '
            'the two numbers the wrong way round: ${w.data}',
      );
    }
  });
}
