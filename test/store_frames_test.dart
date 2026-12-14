// Renders the screens the store listing shows, in one language, from this app's
// own UI. Fonts come from the repo and from FLUTTER_ROOT, which `flutter test`
// sets, so this runs on a runner and not only where it was written.
//   FRAME_LANG=en STORE_FRAMES=1 flutter test test/store_frames_test.dart
// Writes store/frames/<lang>/<name>.png.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_packinglist/main.dart';
import 'package:travel_packinglist/packing.dart';

const _boundary = ValueKey('capture');

Future<void> _fonts() async {
  for (final (family, path) in [
    ('Almarai', 'assets/fonts/Almarai-Regular.ttf'),
    ('Almarai', 'assets/fonts/Almarai-Bold.ttf'),
    ('Noto Sans', 'assets/fonts/NotoSans-Regular.ttf'),
  ]) {
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())));
    await loader.load();
  }
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) {
    fail('FLUTTER_ROOT is not set; without it the icon font is missing and every '
        'icon renders as a box. `flutter test` sets it, a bare dart run does not.');
  }
  final icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (!icons.existsSync()) {
    fail('MaterialIcons is missing at ${icons.path}');
  }
  final loader = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
  await loader.load();
}

Future<List<int>> _png(WidgetTester t) async {
  final render = t.renderObject<RenderRepaintBoundary>(find.byKey(_boundary));
  final image = await render.toImage(pixelRatio: 3);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  testWidgets('store frames', (t) async {
    if (Platform.environment['STORE_FRAMES'] != '1') {
      markTestSkipped('needs STORE_FRAMES=1; the frames are taken locally');
      return;
    }
    final lang = Platform.environment['FRAME_LANG'] ?? 'en';
    await _fonts();
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    // A family beach trip, so the frame shows a real list rather than a first-run
    // screen: two adults, one child, nothing checked yet.
    SharedPreferences.setMockInitialValues({
      'arabic': lang == 'ar',
      'trip': jsonEncode({
        'id': 'store',
        'type': 'beach',
        'destination': '',
        'adults': 2,
        'kids': 1,
        'conditions': <String>[],
        'outgoing': <String>[],
        'returning': <String>[],
        'extras': <String>[],
        'removed': <String>[],
        'qty': <String, int>{},
        'perDay': <String>[],
        'onceOnly': <String>[],
        'renamed': <String, String>{},
        'pinned': <String>[],
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    final model = Packing(prefs);
    await t.pumpWidget(
      RepaintBoundary(key: _boundary, child: PackingApp(model: model)),
    );
    await t.pump();
    final launch = await t.runAsync(() => _png(t));
    await t.pumpAndSettle();
    final frame = await t.runAsync(() => _png(t));
    expect(frame!.length, greaterThan(40 * 1024),
        reason: 'a flat launch screen is under 40 KB; ${frame.length} bytes says '
            'this is a splash or a blank frame');
    // A splash or a blank frame is flat, and a real screen is not. The byte
    // comparison against the launch frame is not used: an app with no splash
    // renders its real screen on the first frame, so identity there proves
    // nothing. Distinct colours do.
    final colours = <int>{};
    for (var i = 0; i + 2 < frame.length; i += 3 * 97) {
      colours.add((frame[i] << 16) | (frame[i + 1] << 8) | frame[i + 2]);
      if (colours.length > 200) break;
    }
    expect(colours.length, greaterThan(200),
        reason: 'the frame holds ${colours.length} distinct colours, which is a '
            'flat splash or a blank screen, not a screen with content');
    expect(launch!.length, greaterThan(0));
    final dir = Directory('store/frames/$lang')..createSync(recursive: true);
    File('${dir.path}/01-pass.png').writeAsBytesSync(frame);
    // ignore: avoid_print
    print('wrote store/frames/$lang/01-pass.png (${frame.length} bytes)');

    // The list itself, which is what the app is for.
    await t.tap(find.textContaining(lang == 'ar' ? 'قائمة الذهاب' : 'Open departure list'));
    await t.pumpAndSettle();
    final list = await t.runAsync(() => _png(t));
    expect(list!.length, greaterThan(40 * 1024),
        reason: 'the departure list frame is ${list.length} bytes, which is a '
            'blank frame rather than a list');
    File('${dir.path}/02-list.png').writeAsBytesSync(list);
    // ignore: avoid_print
    print('wrote store/frames/$lang/02-list.png (${list.length} bytes)');
  });
}
