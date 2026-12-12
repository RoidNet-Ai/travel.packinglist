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

  test('six localized templates have shared and personal items without duplicate ids', () async {
    final model = Packing(await SharedPreferences.getInstance());
    for (final trip in Trip.values) {
      await model.start(trip, 2, 2, Condition.values.toSet());
      final items = model.items(returning: false);
      expect(items.map((i) => i.id).toSet().length, items.length);
      expect(items.map((i) => i.person).toSet(), {null, 0, 1, 2, 3});
      expect(items.map((i) => i.entry.$1).toSet(), Bag.values.toSet());
      expect(
        items.every((i) => i.entry.$2.isNotEmpty && i.entry.$3.isNotEmpty),
        isTrue,
      );
      expect(
        model.items(returning: true).length,
        items.length + roomSweep.length,
      );
    }
  });

  test('trip and separate checkmarks restore; notes carry forward', () async {
    final prefs = await SharedPreferences.getInstance();
    final model = Packing(prefs);
    await model.start(Trip.beach, 1, 1, {Condition.heat});
    model.destination = 'İzmir';
    model.depart = DateTime(2027, 1, 12);
    model.arrival = DateTime(2027, 1, 15);
    model.outgoing.add('p0:0');
    model.returning.add('return:0');
    await model.save();
    await model.note('Spare glasses');
    final reopened = Packing(prefs);
    expect(reopened.trip, Trip.beach);
    expect(reopened.destination, 'İzmir');
    expect(reopened.depart, DateTime(2027, 1, 12));
    expect(reopened.arrival, DateTime(2027, 1, 15));
    expect(reopened.outgoing, {'p0:0'});
    expect(reopened.returning, {'return:0'});
    expect(reopened.extras, isEmpty);
    await reopened.start(Trip.city, 2, 0, {});
    expect(reopened.outgoing, isEmpty);
    expect(reopened.returning, isEmpty);
    expect(
      reopened
          .items(returning: false)
          .any((i) => i.entry.$2 == 'Spare glasses'),
      isTrue,
    );
    await reopened.forget('Spare glasses');
    await reopened.start(Trip.city, 1, 0, {});
    expect(reopened.extras, isEmpty);
  });

  testWidgets('Arabic family checklist, return side and next-trip note', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    await prefs.setBool('arabic', true);
    final model = Packing(prefs);
    final capture = Platform.environment['QA_SHOTS'] == '1';
    final key = GlobalKey();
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
    Future<void> snap(String name) async {
      if (!capture) return;
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage();
        final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        File('/downloads/$name.png')
            .writeAsBytesSync(bytes.buffer.asUint8List());
        image.dispose();
      });
    }

    Future<void> tap(String text) async {
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: PackingApp(model: model),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      Directionality.of(tester.element(find.text('ما نوع الرحلة؟'))),
      TextDirection.rtl,
    );
    await snap('packing-templates-ar');
    await tap('رحلة إلى الشاطئ');
    await tester.tap(find.byTooltip('إضافة واحد').last);
    await tester.pumpAndSettle();
    await tap('التالي');
    await tap('أيام حارة');
    await tap('جهّز قائمتي');
    expect(model.kids, 1);
    expect(find.text('بطاقة الرحلة'), findsOneWidget);
    await tap('تعديل الوجهة');
    await tester.enterText(find.byType(TextFormField), 'إزمير');
    await tap('حفظ');
    expect(model.destination, 'إزمير');
    model.depart = DateTime(2027, 1, 12);
    model.arrival = DateTime(2027, 1, 15);
    await tester.tap(find.byTooltip('حول التطبيق'));
    await tester.pumpAndSettle();
    await tap('إغلاق');
    await tap('افتح قائمة الذهاب');
    await tester.tap(find.byKey(const ValueKey('p0:0')));
    await tester.pumpAndSettle();
    expect(model.outgoing, {'p0:0'});
    await tap('العودة');
    expect(model.returning, isEmpty);
    await tap('حسب المسافر');
    await snap('packing-return-ar');
    await tap('ملاحظات للرحلة المقبلة');
    await tester.enterText(find.byType(TextField), 'شاحن الساعة');
    await tap('احفظ للرحلة المقبلة');
    expect(model.carry, ['شاحن الساعة']);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('إزمير'), findsOneWidget);
    expect(find.text('افتح قائمة الذهاب'), findsOneWidget);
    expect(find.text('افتح قائمة العودة'), findsOneWidget);
    expect(find.text('٣٪ جاهزة'), findsOneWidget);
    await snap('packing-ticket-home-ar');
    expect(tester.takeException(), isNull);
  });
}
