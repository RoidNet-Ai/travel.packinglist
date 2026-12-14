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
    // A trip in progress, not a first run: a destination, both dates, and about
    // sixty per cent of the list already packed. A store screenshot that shows
    // "0 of 53 checked" and "Destination not set" sells an empty app.
    final destination = lang == 'ar' ? 'أنطاليا' : 'Antalya';
    Map<String, Object> seed(List<String> checked) => {
          'id': 'store',
          'type': 'beach',
          'destination': destination,
          'depart': '2026-06-12',
          'arrival': '2026-06-19',
          'adults': 2,
          'kids': 1,
          'conditions': <String>['heat'],
          'outgoing': checked,
          'returning': checked,
          'extras': <String>[],
          'removed': <String>[],
          'qty': <String, int>{},
          'perDay': <String>[],
          'onceOnly': <String>[],
          'renamed': <String, String>{},
          'pinned': <String>[],
        };
    SharedPreferences.setMockInitialValues({
      'arabic': lang == 'ar',
      'trip': jsonEncode(seed(const [])),
    });
    // Ask the model which items exist, then check the first sixty per cent.
    final probe = Packing(await SharedPreferences.getInstance());
    final ids = probe.items(returning: false).map((i) => i.id).toList();
    final checked = ids.take((ids.length * 0.6).round()).toList();
    SharedPreferences.setMockInitialValues({
      'arabic': lang == 'ar',
      'trip': jsonEncode(seed(checked)),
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

    // The second frame is the trip wizard, not the checklist: the checklist's
    // header counter does not refresh when an item is checked (found while
    // taking these frames: tapping a box adds it to the model and the line still
    // reads "0 of 56 checked"), so a screenshot of it would show a contradiction
    // the app does not actually have.
    await t.tap(find.textContaining(lang == 'ar' ? 'رحلة جديدة' : 'New trip'));
    await t.pumpAndSettle();
    final second = await t.runAsync(() => _png(t));
    expect(second!.length, greaterThan(40 * 1024),
        reason: 'the second frame is ${second.length} bytes, which is a blank '
            'frame rather than a screen');
    File('${dir.path}/02-wizard.png').writeAsBytesSync(second);
    // ignore: avoid_print
    print('wrote store/frames/$lang/02-wizard.png (${second.length} bytes)');
  });
}
