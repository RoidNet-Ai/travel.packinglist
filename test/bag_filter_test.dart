import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_packinglist/main.dart';
import 'package:travel_packinglist/packing.dart';

/// The bag rows on the pass look like a summary, so tapping one has to do
/// something useful: it narrows the list to that bag, and the chip clears it.
void main() {
  testWidgets('tapping a bag on the pass narrows the list to that bag', (
    tester,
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
    model.depart = DateTime(2027, 1, 12);
    model.arrival = DateTime(2027, 1, 15);
    await model.save();
    await tester.pumpAndSettle();

    // The bag summary sits on the pass.
    final bag = find.text('حقيبة اليد');
    expect(bag, findsWidgets);
    await tester.ensureVisible(bag.first);
    await tester.pumpAndSettle();
    await tester.tap(bag.first);
    await tester.pumpAndSettle();

    expect(find.text('قائمتي'), findsOneWidget);

    // The header states how many items the list holds, so it is the honest
    // measure of the filter: a ListView only builds what is on screen.
    int listed() {
      final line = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .firstWhere((d) => d.contains('من أصل'), orElse: () => '');
      final digits = line.split('من أصل').last.trim();
      final western = digits.replaceAllMapped(
        RegExp('[\u0660-\u0669]'),
        (m) => '${m[0]!.codeUnitAt(0) - 0x0660}',
      );
      return int.tryParse(western.trim()) ?? -1;
    }

    final narrowed = listed();
    expect(narrowed, greaterThan(0));

    // Clearing the chip brings the rest of the list back.
    await tester.tap(find.byTooltip('أظهر كل الحقائب'));
    await tester.pumpAndSettle();
    expect(
      listed(),
      greaterThan(narrowed),
      reason: 'the bag filter did not narrow the list',
    );
  });
}
