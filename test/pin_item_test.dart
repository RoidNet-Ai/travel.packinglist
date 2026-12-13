import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_packinglist/main.dart';
import 'package:travel_packinglist/packing.dart';

/// PackPoint's own tips tell people to drag items into their own order. On a
/// forty-row list a drag is a bad way to say "this one first", so the options
/// menu moves an item to the top of its bag, and moves it back again.
void main() {
  Future<void> openList(WidgetTester tester, Packing model) async {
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
  }

  testWidgets('an item can be moved to the top of its bag and put back', (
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
    await openList(tester, model);

    // The third row of the hand bag moves above the first two.
    final titles = model
        .items(returning: false)
        .where((i) => i.entry.$1.name == 'day')
        .map((i) => i.id)
        .toList();
    final third = titles[2];
    await model.togglePinned(third);
    await tester.pumpWidget(PackingApp(model: model));
    await tester.pumpAndSettle();
    expect(model.pinned.contains(third), isTrue);
    // It really is above the row that used to be first.
    final pinnedTop = tester.getTopLeft(find.byKey(ValueKey(third))).dy;
    final firstTop = tester.getTopLeft(find.byKey(ValueKey(titles[0]))).dy;
    expect(pinnedTop, lessThan(firstTop));

    // The menu offers the way back once the item is pinned.
    final menu = find.descendant(
      of: find.byKey(ValueKey(third)),
      matching: find.byTooltip('خيارات الغرض'),
    );
    await tester.ensureVisible(menu);
    await tester.pumpAndSettle();
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.text('أعده إلى موضعه'), findsOneWidget);
    await tester.tap(find.text('أعده إلى موضعه'));
    await tester.pumpAndSettle();
    expect(model.pinned.contains(third), isFalse);
  });
}
