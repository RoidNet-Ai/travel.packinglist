import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_packinglist/main.dart';
import 'package:travel_packinglist/packing.dart';
import 'package:travel_packinglist/templates.dart';

/// A competitor's reviewer could not find where to change the trip dates short
/// of rebuilding the trip. Both legs have to open the picker from the row.
void main() {
  testWidgets('either trip date opens the picker from its own row', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'arabic': true});
    final prefs = await SharedPreferences.getInstance();
    final model = Packing(prefs);
    await model.start(Trip.beach, 2, 0, {});
    final key = GlobalKey();
    final capture = Platform.environment['QA_SHOTS'] == '1';
    if (capture) {
      await tester.runAsync(() async {
        for (final (family, path) in [
          ('Almarai', 'assets/fonts/Almarai-Regular.ttf'),
          ('Almarai', 'assets/fonts/Almarai-Bold.ttf'),
          (
            'MaterialIcons',
            '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ),
        ]) {
          final bytes = ByteData.sublistView(File(path).readAsBytesSync());
          await (FontLoader(family)..addFont(Future.value(bytes))).load();
        }
      });
    }
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: PackingApp(model: model),
      ),
    );
    await tester.pumpAndSettle();

    // Both legs carry a visible "تعديل" so the dates read as editable.
    expect(find.text('تعديل'), findsNWidgets(2));

    // And the word and its calendar icon must not touch: a screenshot caught
    // them as one mangled glyph. This keeps the gap in the mirrored RTL row.
    final hints = find.text('تعديل');
    final icons = find.byIcon(Icons.edit_calendar_outlined);
    expect(icons, findsNWidgets(2));
    for (var i = 0; i < 2; i++) {
      final hint = tester.getRect(hints.at(i));
      final icon = tester.getRect(icons.at(i));
      final gap = icon.left >= hint.left
          ? icon.left - hint.right
          : hint.left - icon.right;
      expect(
        gap,
        greaterThanOrEqualTo(6),
        reason: 'hint and icon touch in row $i',
      );
    }

    await tester.tap(find.text('الذهاب').first);
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    // The picker itself must show Latin digits in Arabic (Latin-digits delegate),
    // never Arabic-Indic, same rule as every other screen.
    final pickerTexts = tester
        .widgetList<Text>(find.byType(Text))
        .map((w) => w.data ?? w.textSpan?.toPlainText() ?? '')
        .toList();
    expect(
      pickerTexts.where(
        (t) => RegExp(r'[\u0660-\u0669\u06F0-\u06F9]').hasMatch(t),
      ),
      isEmpty,
      reason: 'Arabic-Indic digits in date picker: $pickerTexts',
    );
    expect(
      pickerTexts.any((t) => RegExp(r'[0-9]').hasMatch(t)),
      isTrue,
      reason: 'no Latin digit in date picker: $pickerTexts',
    );
    await tester.tapAt(const Offset(8, 780));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsNothing);

    await tester.scrollUntilVisible(find.text('رحلة العودة'), 120);
    await tester.tap(find.text('رحلة العودة'));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tapAt(const Offset(8, 780));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsNothing);

    if (capture) {
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage();
        final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        File('/downloads/packing-ticket-dates-ar.png')
            .writeAsBytesSync(data.buffer.asUint8List());
        image.dispose();
      });
    }
    expect(tester.takeException(), isNull);
  });
}
