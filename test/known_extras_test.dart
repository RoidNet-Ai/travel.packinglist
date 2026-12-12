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

  test('your own items from an earlier trip come back as suggestions', () async {
    final prefs = await SharedPreferences.getInstance();
    final model = Packing(prefs);
    await model.start(Trip.beach, 1, 0, {});
    await model.addExtra('شاحن الساعة');
    await model.addExtra('واقي شمس للأطفال');

    // A second trip keeps nothing from the first, but remembers what you typed.
    await model.start(Trip.city, 2, 1, {});
    expect(model.extras, isEmpty);
    expect(model.knownExtras, contains('شاحن الساعة'));
    expect(model.knownExtras, contains('واقي شمس للأطفال'));
    expect(model.knownExtras.toSet().length, model.knownExtras.length);
  });

  testWidgets('the add-item dialog offers those items as one-tap chips', (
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
      await model.addExtra('شاحن الساعة');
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

    await tester.tap(find.text('أضف غرضًا'));
    await tester.pumpAndSettle();
    expect(find.text('من رحلات سابقة'), findsOneWidget);
    if (capture) {
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage();
        final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        File('/downloads/packing-additem-ar.png')
            .writeAsBytesSync(data.buffer.asUint8List());
        image.dispose();
      });
    }
    await tester.tap(find.text('شاحن الساعة'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byType(TextField).last);
    expect(field.controller?.text, 'شاحن الساعة');
    await tester.tap(find.text('أضف'));
    await tester.pumpAndSettle();
    expect(model.extras, contains('شاحن الساعة'));
    expect(tester.takeException(), isNull);
  });
}
