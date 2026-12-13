import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_packinglist/main.dart';
import 'package:travel_packinglist/packing.dart';
import 'package:travel_packinglist/templates.dart';

/// The party action as a person meets it: the row's own menu.
///
/// The model test proves the copy is right; this proves the entry is offered
/// where the count is set, that tapping it moves the other travellers, and
/// that a single-traveller trip is not offered an action that would do nothing.
void main() {
  /// The trip already exists, so the app opens on it; the list is one tap away
  /// when the trip card comes first.
  Future<void> openList(WidgetTester tester, Packing model) async {
    await tester.pumpWidget(PackingApp(model: model));
    await tester.pumpAndSettle();
    final open = find.text('افتح قائمة الذهاب');
    if (open.evaluate().isNotEmpty) {
      await tester.tap(open);
      await tester.pumpAndSettle();
    }
  }

  Future<Packing> started(WidgetTester tester, int adults) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'arabic': true});
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setBool('arabic', true);
    final model = Packing(prefs);
    await model.start(Trip.beach, adults, 0, {});
    model.depart = DateTime(2027, 1, 12);
    model.arrival = DateTime(2027, 1, 15);
    await model.save();
    return model;
  }

  Item rowFor(Packing model, int person, int entry) => model
      .items(returning: false)
      .firstWhere((i) => i.person == person && i.id.endsWith(':$entry'));

  testWidgets('the menu sets the count for the rest of the party', (
    tester,
  ) async {
    final model = await started(tester, 2);
    final row = rowFor(model, 0, 1);
    await model.setQuantity(row, 6);
    final name = row.entry.$3;
    await openList(tester, model);

    final tile = find.ancestor(
      of: find.text(name).first,
      matching: find.byType(ListTile),
    );
    await tester.tap(
      find.descendant(of: tile, matching: find.byIcon(Icons.more_vert)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('نفس العدد لكل المسافرين'));
    await tester.pumpAndSettle();

    expect(model.quantity(rowFor(model, 0, 1)), 6);
    expect(
      model.quantity(rowFor(model, 1, 1)),
      6,
      reason: 'the second traveller kept the default',
    );
  });

  testWidgets('a single traveller is not offered the party action', (
    tester,
  ) async {
    final model = await started(tester, 1);
    final row = rowFor(model, 0, 1);
    final name = row.entry.$3;
    await openList(tester, model);

    final tile = find.ancestor(
      of: find.text(name).first,
      matching: find.byType(ListTile),
    );
    await tester.tap(
      find.descendant(of: tile, matching: find.byIcon(Icons.more_vert)),
    );
    await tester.pumpAndSettle();
    expect(find.text('نفس العدد لكل المسافرين'), findsNothing);
    // The menu still opens with the actions that make sense alone.
    expect(find.text('إعادة تسمية'), findsOneWidget);
  });
}
