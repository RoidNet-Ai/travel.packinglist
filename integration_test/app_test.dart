import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'device_wait.dart';

import 'package:material_ui/material_ui.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_packinglist/main.dart';
import 'package:travel_packinglist/packing.dart';

/// Runs on a real Android device: walks the Arabic flow and captures the
/// screens so a person can look at what the app actually renders.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // How this walk addresses things: by what they say, never by where they sit
  // in a list. A row is opened through its own label or through the badge it
  // just grew, because the checklist reorders after a save: the run that taught
  // this saved twelve, then pressed "the first tile" and hit a different item
  // whose count was one, where there is no minus to tap. That failure is
  // intermittent, which is worse than constant, because it passes often enough
  // to be trusted.

  /// Tap a label, and when it is not on the screen say what the screen does
  /// show. A bare "found 0 widgets" costs another dispatch to explain; the
  /// labels the tree actually built answer the question in the same run.
  Future<void> tapLabel(
    WidgetTester tester,
    String label, {
    Finder? then,
  }) async {
    final target = find.text(label);
    if (target.evaluate().isEmpty) {
      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .where((d) => d.trim().isNotEmpty)
          .toList();
      fail('no "$label" on this screen. it shows: $texts');
    }
    await tester.tap(target.first);
    if (then == null) {
      await tester.pumpAndSettle();
      return;
    }
    // The tap can write through a platform channel (a save, a preference, a
    // stored trip) and a settle returns before that finishes, so wait for the
    // screen the tap was supposed to reach and name it if it never arrives.
    await until(tester, then);
  }

  testWidgets('Arabic flow on device', (tester) async {
    await binding.convertFlutterSurfaceToImage();
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setBool('arabic', true);
    final model = Packing(prefs);

    await tester.pumpWidget(PackingApp(model: model));
    await tester.pumpAndSettle();

    // On device the style Flutter hands the platform is what the OS draws
    // with, so this is the status bar check that a screenshot cannot show:
    // the CI capture is the Flutter surface only, without the system bar.
    void expectStatusBarContrast() {
      final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
      );
      final bar = Theme.of(tester.element(find.byType(AppBar).first))
          .appBarTheme
          .backgroundColor!;
      expect(
        region.value.statusBarIconBrightness,
        bar.computeLuminance() >= 0.5 ? Brightness.dark : Brightness.light,
        reason: 'status bar icons would vanish on the app bar',
      );
    }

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

    Future<void> shot(String name) async {
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      expectNoDeadControls(name);
      await binding.takeScreenshot(name);
    }

    expectStatusBarContrast();
    await shot('01-templates');

    await tapLabel(tester, 'رحلة إلى الشاطئ', then: find.text('الأطفال'));
    // Two counters sit on this step, adults and children. Address the one this
    // frame is about by its own label: "the last add button on screen" happens
    // to be the children one today and would silently become the adults one if
    // the step ever listed them the other way round.
    final childrenCounter = find.ancestor(
      of: find.text('الأطفال'),
      matching: find.byType(Card),
    );
    expect(childrenCounter, findsOneWidget);
    await tester.tap(
      find.descendant(
        of: childrenCounter,
        matching: find.byTooltip('أضف واحدًا'),
      ),
    );
    await tester.pumpAndSettle();
    await shot('02-travellers');

    await tapLabel(tester, 'التالي', then: find.text('أيام حارة'));
    await tapLabel(tester, 'أيام حارة', then: find.text('جهّز قائمتي'));
    await shot('03-conditions');

    await tester.tap(find.text('جهّز قائمتي'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    model.depart = DateTime(2027, 1, 12);
    model.arrival = DateTime(2027, 1, 15);
    await model.save();
    // The pass renders from what was just stored, so wait for the button that
    // leaves it rather than for a settle.
    await until(tester, find.text('افتح قائمة الذهاب'));
    await shot('04-trip-pass');

    await tapLabel(
      tester,
      'افتح قائمة الذهاب',
      then: find.byType(ListTile).first,
    );
    await shot('05-checklist');
    expectStatusBarContrast();

    // The count between the plus and the minus has to read as a value on a
    // real screen: capture it at one and at twelve.
    // Take the row's name before touching it: the count is what the next three
    // frames are about, and the name is the only handle that survives the
    // reorder a save causes.
    final rowTitle =
        (tester.widget<ListTile>(find.byType(ListTile).first).title as Text)
            .data;
    expect(rowTitle, isNotNull);
    await tester.longPress(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    await shot('05b-quantity-one');
    for (var i = 0; i < 11; i++) {
      await tester.tap(find.byTooltip('أضف واحدًا'));
      await tester.pumpAndSettle();
    }
    await shot('05c-quantity-twelve');
    // Save the twelve so the row behind the sheet carries the ×١٢ badge: the
    // badge is the one place a neutral sign sits beside an Arabic-Indic
    // numeral, and it has to be seen on a screen rather than reasoned about.
    await tapLabel(tester, 'حفظ', then: find.text('×١٢'));
    await shot('05d-quantity-badge');
    // The badge is the way back into that row, and tapping it walks the
    // decrement path the frames never touched. Long-pressing "the first tile"
    // is not the same thing: after a save the list can reorder, and the walk
    // then opens a different item whose count is one, where there is no minus
    // to tap at all.
    // The name alone is not an address: a shared item appears under each
    // traveller, so the same text can sit in two rows. And "any badge" is not
    // an address either: a three-night trip puts ×٣ on every per-day item. What
    // is unique is the value just saved, so twelve is the address and the name
    // is the check that it landed on the row this walk edited.
    final badge = find.text('×١٢');
    expect(
      badge,
      findsOneWidget,
      reason: 'only the row saved to twelve shows twelve',
    );
    final savedRow = find.ancestor(of: badge, matching: find.byType(ListTile));
    expect(savedRow, findsOneWidget);
    expect(
      find.descendant(of: savedRow, matching: find.text(rowTitle!)),
      findsOneWidget,
      reason: 'the counted row is the one this walk edited',
    );
    await tester.tap(badge);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('أنقص واحدًا'));
    await tester.pumpAndSettle();
    await tapLabel(tester, 'حفظ', then: find.text('العودة'));

    await tapLabel(tester, 'العودة', then: find.byTooltip('حول التطبيق'));
    await shot('06-return-list');

    await tester.tap(find.byTooltip('حول التطبيق'));
    await tester.pumpAndSettle();
    await shot('07-about');
    await tapLabel(tester, 'إغلاق', then: find.byType(BackButton));

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    // A bar that only ever shows zero proves nothing about a bar. Pack one
    // thing before the list is opened, so the frame shows it has moved.
    model.outgoing.add(model.items(returning: false).first.id);
    await model.save();
    await until(tester, find.text('رحلاتي'));
    await tapLabel(tester, 'رحلاتي', then: find.byTooltip('اللغة'));
    await shot('08-my-trips');

    // The Arabic percent fix must not have moved the English order: the same
    // line in English still has to read "0% packed" on the device.
    await tester.tap(find.byTooltip('اللغة'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('% packed'), findsOneWidget);
    // The screenshot caught "Change" touching its icon at 8x. This keeps the
    // gap honest in English, where the row lays out left to right.
    final hint = tester.getRect(find.text('Change').first);
    final icon = tester.getRect(
      find.byIcon(Icons.edit_calendar_outlined).first,
    );
    final gap = icon.left >= hint.left
        ? icon.left - hint.right
        : hint.left - icon.right;
    expect(gap, greaterThanOrEqualTo(6));
    await shot('09-trip-pass-en');
  });
}
