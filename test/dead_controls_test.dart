import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_packinglist/main.dart';
import 'package:travel_packinglist/packing.dart';

/// Nothing may look like a control and do nothing. Every screen the flow
/// reaches is audited before its test ends.
void main() {
  testWidgets('no screen offers a control that does nothing', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'arabic': true});
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setBool('arabic', true);
    final model = Packing(prefs);

    // Nothing on a screen may look like a control and do nothing. A disabled
    // button renders dimmed and is honest; a ripple, a row or a chevron with
    // no action behind it reads as a broken app. Every screenshot runs this.
    void expectNoDeadControls(String where) {
      final dead = <String>[];
      final tapTarget = find.byWidgetPredicate(
        (w) =>
            (w is InkWell && w.onTap != null) ||
            (w is GestureDetector && w.onTap != null) ||
            (w is IconButton && w.onPressed != null) ||
            (w is ListTile && w.onTap != null) ||
            (w is Checkbox && w.onChanged != null) ||
            (w is Switch && w.onChanged != null),
      );
      // A disabled Material button draws its own ink surface with no handler,
      // and renders dimmed on purpose: that is honest, not dead.
      final insideButton = find.byWidgetPredicate(
        (w) => w is ButtonStyleButton || w is IconButton || w is ListTile,
      );
      // Material paints its own ink surface as an InkWell with no handler on
      // every card and sheet. That one is paint, not a control, so it is
      // recognised by the private _InkFeatures widget above it.
      // Material paints its own ink surface as an InkWell with no handler,
      // and that surface sits directly under _InkFeatures. Anything the app
      // builds lives deeper than that, so depth is what tells them apart.
      bool isPaintSurface(InkWell w) {
        var paint = false;
        var depth = 0;
        find.byWidget(w).evaluate().first.visitAncestorElements((a) {
          depth++;
          if (depth > 3) return false;
          if (a.widget.runtimeType.toString() == '_InkFeatures') {
            paint = true;
            return false;
          }
          return true;
        });
        return paint;
      }

      for (final w in tester.widgetList<InkWell>(find.byType(InkWell))) {
        if (w.onTap != null || isPaintSurface(w)) continue;
        final button = find
            .ancestor(of: find.byWidget(w), matching: insideButton)
            .evaluate();
        if (button.isEmpty) dead.add('$where/InkWell');
      }
      for (final w in tester.widgetList<ListTile>(find.byType(ListTile))) {
        final inside = find
            .descendant(of: find.byWidget(w), matching: tapTarget)
            .evaluate();
        if (w.onTap == null && inside.isEmpty) dead.add('$where/ListTile');
      }
      for (final icon in tester.widgetList<Icon>(find.byType(Icon))) {
        final data = icon.icon;
        final chevron =
            data == Icons.chevron_right ||
            data == Icons.chevron_left ||
            data == Icons.arrow_forward_ios ||
            data == Icons.keyboard_arrow_down ||
            data == Icons.keyboard_arrow_up;
        if (!chevron) continue;
        final under = find
            .ancestor(of: find.byWidget(icon), matching: tapTarget)
            .evaluate();
        if (under.isEmpty) dead.add('$where/chevron');
      }
      expect(dead, isEmpty, reason: 'dead controls: $dead');
    }

    await tester.pumpWidget(PackingApp(model: model));
    await tester.pumpAndSettle();
    expectNoDeadControls('templates');

    await tester.tap(find.text('رحلة إلى الشاطئ'));
    await tester.pumpAndSettle();
    expectNoDeadControls('travellers');

    await tester.tap(find.text('التالي'));
    await tester.pumpAndSettle();
    expectNoDeadControls('conditions');

    await tester.tap(find.text('جهّز قائمتي'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    model.depart = DateTime(2027, 1, 12);
    model.arrival = DateTime(2027, 1, 15);
    await model.save();
    await tester.pumpAndSettle();
    expectNoDeadControls('trip-pass');

    await tester.tap(find.text('افتح قائمة الذهاب'));
    await tester.pumpAndSettle();
    expectNoDeadControls('checklist');

    final back = find.byIcon(Icons.arrow_back);
    if (back.evaluate().isNotEmpty) {
      await tester.tap(back.first);
    } else {
      await tester.pageBack();
    }
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('حول التطبيق'));
    await tester.pumpAndSettle();
    expectNoDeadControls('about');
    await tester.tap(find.text('إغلاق'));
    await tester.pumpAndSettle();

    final trips = find.text('رحلاتي');
    if (trips.evaluate().isNotEmpty) {
      await tester.tap(trips.first);
      await tester.pumpAndSettle();
      expectNoDeadControls('my-trips');
    }

    expect(tester.takeException(), isNull);
  });
}
