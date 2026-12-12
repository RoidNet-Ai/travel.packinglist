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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'a hidden template item stays hidden for the trip and comes back',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final model = Packing(prefs);
      await model.start(Trip.beach, 1, 0, {});
      final items = model.items(returning: false);
      final victim = items.first;
      expect(items.length, greaterThan(3));

      await model.removeItem(victim.id);
      expect(
        model.items(returning: false).map((i) => i.id),
        isNot(contains(victim.id)),
      );

      // A reload keeps it hidden: this is saved with the trip, not just in memory.
      final reopened = Packing(prefs);
      expect(
        reopened.items(returning: false).map((i) => i.id),
        isNot(contains(victim.id)),
      );

      await reopened.restoreItem(victim.id);
      expect(
        reopened.items(returning: false).map((i) => i.id),
        contains(victim.id),
      );

      // A fresh trip starts from the full template again.
      await reopened.start(Trip.city, 1, 0, {});
      expect(reopened.removed, isEmpty);
    },
  );

  testWidgets('removing an item from the list offers undo in Arabic', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    await prefs.setBool('arabic', true);
    final model = Packing(prefs);
    await tester.runAsync(() async {
      await model.start(Trip.beach, 1, 0, {});
    });
    final key = GlobalKey();
    final capture = Platform.environment['QA_SHOTS'] == '1';
    if (capture) {
      await tester.runAsync(() async {
        for (final (family, path) in [
          ('Almarai', 'assets/fonts/Almarai-Regular.ttf'),
          ('Noto Sans', 'assets/fonts/NotoSans-Regular.ttf'),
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
    await tester.tap(find.text('افتح قائمة الذهاب'));
    await tester.pumpAndSettle();

    const name = 'الهاتف وكابل الشحن';
    final row = find.widgetWithText(ListTile, name);
    expect(row, findsOneWidget);
    // Per-item actions live in the long-press sheet, so the list stays clean.
    await tester.longPress(row);
    await tester.pumpAndSettle();
    if (capture) {
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage();
        final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        File('/downloads/packing-remove-dialog-ar.png')
            .writeAsBytesSync(data.buffer.asUint8List());
        image.dispose();
      });
    }
    await tester.tap(find.text('احذف من هذه الرحلة'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(ListTile, name), findsNothing);
    expect(find.text('تراجع'), findsOneWidget);
    await tester.tap(find.text('تراجع'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, name), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
