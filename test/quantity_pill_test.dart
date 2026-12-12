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

  /// The count sits between a plus and a minus, so it has to read as a value
  /// at every size, including the bare stroke that is Arabic-Indic one.
  for (final count in [1, 2, 10, 12]) {
    testWidgets('the quantity pill is unmistakable at $count', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
      await prefs.setBool('arabic', true);
      final model = Packing(prefs);
      await tester.runAsync(() async {
        await model.start(Trip.beach, 1, 0, {});
        await model.setQuantity(model.items(returning: false).first, count);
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
      await tester.longPress(find.byType(ListTile).first);
      await tester.pumpAndSettle();
      if (capture) {
        await tester.runAsync(() async {
          final image =
              await (key.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage();
          final data = (await image.toByteData(
            format: ui.ImageByteFormat.png,
          ))!;
          File('/downloads/packing-pill-$count.png')
              .writeAsBytesSync(data.buffer.asUint8List());
          image.dispose();
        });
      }
      expect(tester.takeException(), isNull);
    });
  }
}
