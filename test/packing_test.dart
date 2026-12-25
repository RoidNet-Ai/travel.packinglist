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

/// When this run started, so a frame older than it is one this run did not write.
final DateTime runStart = DateTime.now();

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

  test('quantities follow the trip length and can be set by hand', () async {
    final prefs = await SharedPreferences.getInstance();
    final model = Packing(prefs);
    await model.start(Trip.city, 1, 0, {});
    model.depart = DateTime(2027, 3, 1);
    model.arrival = DateTime(2027, 3, 5);
    expect(model.nights, 4);
    final items = model.items(returning: false);
    Item byId(String id) => items.firstWhere((i) => i.id == id);
    expect(model.quantity(byId('p0:4')), 4, reason: 'underwear is one a day');
    expect(model.quantity(byId('p0:6')), 4, reason: 'sleepwear too');
    expect(model.quantity(byId('p0:0')), 1, reason: 'a cable is one');
    await model.setQuantity(byId('p0:0'), 3);
    await model.followNights(byId('p0:4'), false);
    await model.save();
    final reopened = Packing(prefs);
    final again = reopened.items(returning: false);
    expect(reopened.quantity(again.firstWhere((i) => i.id == 'p0:0')), 3);
    expect(reopened.quantity(again.firstWhere((i) => i.id == 'p0:4')), 1);
  });

  test('trips are kept, reopened and deleted', () async {
    final prefs = await SharedPreferences.getInstance();
    final model = Packing(prefs);
    await model.start(Trip.beach, 2, 1, {Condition.heat});
    model.destination = 'إزمير';
    model.depart = DateTime(2027, 1, 12);
    model.arrival = DateTime(2027, 1, 15);
    model.outgoing.add('p0:0');
    await model.save();
    final beachId = model.id!;
    await model.start(Trip.umrah, 3, 0, {});
    model.destination = 'مكة';
    await model.save();
    final reopened = Packing(prefs);
    expect(reopened.trips.length, 2);
    expect(reopened.trips.first.destination, 'مكة');
    final beach = reopened.trips.firstWhere((t) => t.id == beachId);
    expect(beach.checked, 1);
    expect(beach.total, greaterThan(1));
    expect(await reopened.open(beachId), isTrue);
    expect(reopened.destination, 'إزمير');
    expect(reopened.outgoing, {'p0:0'});
    expect(reopened.depart, DateTime(2027, 1, 12));
    await reopened.deleteTrip(beachId);
    expect(reopened.trips.length, 1);
    expect(reopened.trip, isNull);
    expect(reopened.destination, isEmpty);
  });

  test('custom items rename and delete without losing checkmarks', () async {
    final model = Packing(await SharedPreferences.getInstance());
    await model.start(Trip.city, 1, 0, {});
    await model.addExtra('Camera charger');
    await model.addExtra('Snorkel');
    expect(model.extras, ['Camera charger', 'Snorkel']);
    model.outgoing.add('note:1');
    await model.renameExtra(0, 'Camera charger 65W');
    expect(model.extras.first, 'Camera charger 65W');
    await model.removeExtra(0);
    expect(model.extras, ['Snorkel']);
    expect(model.outgoing, {'note:0'});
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
      final frame = File('/downloads/$name.png');
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage();
        final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        frame.writeAsBytesSync(bytes.buffer.asUint8List());
        image.dispose();
      });
      // QA_SHOTS is on, so this frame is the output of the test. If it is not
      // there, or older than this run, the shot was asked for and nothing was
      // captured - which the test would otherwise report as a pass.
      expect(
        frame.existsSync(),
        isTrue,
        reason:
            'QA_SHOTS=1 and ${frame.path} was not written - the shot was '
            'asked for and the run produced nothing',
      );
      expect(
        frame.lastModifiedSync().isAfter(
          runStart.subtract(const Duration(seconds: 5)),
        ),
        isTrue,
        reason:
            '${frame.path} is older than this run, so this run did not '
            'write it',
      );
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
    await tester.tap(find.byTooltip('أضف واحدًا').last);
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
    await tap('المسافر');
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
    // The number and the percent sign are wrapped in an isolate so the pair
    // cannot flip; the words around it stay in Arabic order. The percentage is
    // computed from the list rather than written down, so adding an item to the
    // template does not quietly turn a real check into a stale number.
    final expectedPercent =
        (100 * model.outgoing.length / model.items(returning: false).length)
            .round();
    expect(expectedPercent, greaterThan(0));
    expect(
      find.text('${pctLabel(expectedPercent, ar: true)} جاهزة'),
      findsOneWidget,
    );
    await snap('packing-ticket-home-ar');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Arabic quantity, own item and copied list', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    await prefs.setBool('arabic', true);
    final model = Packing(prefs);
    await model.start(Trip.beach, 1, 1, {});
    model.destination = 'إزمير';
    model.depart = DateTime(2027, 1, 12);
    model.arrival = DateTime(2027, 1, 15);
    await model.save();
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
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
      final frame = File('/downloads/$name.png');
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage();
        final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        frame.writeAsBytesSync(bytes.buffer.asUint8List());
        image.dispose();
      });
      // QA_SHOTS is on, so this frame is the output of the test. If it is not
      // there, or older than this run, the shot was asked for and nothing was
      // captured - which the test would otherwise report as a pass.
      expect(
        frame.existsSync(),
        isTrue,
        reason:
            'QA_SHOTS=1 and ${frame.path} was not written - the shot was '
            'asked for and the run produced nothing',
      );
      expect(
        frame.lastModifiedSync().isAfter(
          runStart.subtract(const Duration(seconds: 5)),
        ),
        isTrue,
        reason:
            '${frame.path} is older than this run, so this run did not '
            'write it',
      );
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
    // Scroll until the thing is built rather than dragging a fixed distance:
    // the list is lazy and the template's length is content, which grows. A
    // fixed drag passes until an item is added above the target, then fails
    // for the wrong reason.
    Future<void> scrollTo(Finder target) async {
      for (var i = 0; i < 24 && target.evaluate().isEmpty; i++) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      // The target may sit above where the last scroll left us.
      for (var i = 0; i < 24 && target.evaluate().isEmpty; i++) {
        await tester.drag(find.byType(ListView).last, const Offset(0, 300));
        await tester.pumpAndSettle();
      }
      expect(target, findsWidgets);
      await tester.ensureVisible(target.first);
      await tester.pumpAndSettle();
    }

    // A three-night trip puts ×3 on whatever the template marks per day.
    await scrollTo(find.text('×3'));
    final row = find.text('ملابس داخلية وجوارب');
    await scrollTo(row);
    await tester.longPress(row.first);
    await tester.pumpAndSettle();
    expect(find.text('واحد لكل يوم'), findsOneWidget);
    expect(find.text('يتبع عدد ليالي الرحلة'), findsOneWidget);
    await snap('packing-quantity-ar');
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أضف غرضًا'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'شاحن الساعة');
    await tester.tap(find.text('أضف'));
    await tester.pumpAndSettle();
    expect(model.extras, contains('شاحن الساعة'));
    for (
      var i = 0;
      i < 40 && find.text('شاحن الساعة').evaluate().isEmpty;
      i++
    ) {
      await tester.drag(find.byType(ListView).last, const Offset(0, -260));
      await tester.pumpAndSettle();
    }
    expect(find.text('شاحن الساعة'), findsOneWidget);
    await tester.tap(find.text('انسخ القائمة'));
    await tester.pumpAndSettle();
    expect(copied, contains('شاحن الساعة'));
    expect(copied, contains('×3'));
    // Every row now carries this menu, so point at the row of our own item.
    final menu = find.descendant(
      of: find.byKey(const ValueKey('note:0')),
      matching: find.byTooltip('خيارات الغرض'),
    );
    await tester.ensureVisible(menu);
    await tester.pumpAndSettle();
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('إعادة تسمية'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'شاحن ساعة ذكي');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(find.text('شاحن ساعة ذكي'), findsOneWidget);
    // Let the copy snackbar go away so the shot shows the real footer.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await snap('packing-checklist-ar');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Arabic my trips screen lists saved trips', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    await prefs.setBool('arabic', true);
    final model = Packing(prefs);
    await model.start(Trip.beach, 2, 1, {});
    model.destination = 'إزمير';
    model.depart = DateTime(2027, 1, 12);
    model.arrival = DateTime(2027, 1, 15);
    model.outgoing.add('p0:0');
    await model.save();
    await model.start(Trip.umrah, 3, 0, {});
    model.destination = 'مكة';
    await model.save();
    final capture = Platform.environment['QA_SHOTS'] == '1';
    final key = GlobalKey();
    if (capture) {
      await tester.runAsync(() async {
        for (final (family, path) in [
          ('Almarai', 'assets/fonts/Almarai-Regular.ttf'),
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
    await tester.tap(find.text('رحلاتي'));
    await tester.pumpAndSettle();
    expect(find.text('مكة'), findsOneWidget);
    expect(find.text('إزمير'), findsOneWidget);
    String digits(int n) => n.toString().replaceAllMapped(
      RegExp(r'[0-9]'),
      (m) => '0123456789'[int.parse(m[0]!)],
    );
    final summaries = model.trips;
    final mecca = summaries.firstWhere((t) => t.destination == 'مكة');
    final izmir = summaries.firstWhere((t) => t.destination == 'إزمير');
    expect(mecca.checked, 0);
    expect(izmir.checked, 1);
    expect(
      find.textContaining(
        'تم تجهيز ${digits(mecca.checked)} من أصل ${digits(mecca.total)}',
      ),
      findsOneWidget,
      reason: 'a trip with nothing packed still reads as a full sentence',
    );
    expect(
      find.textContaining(
        'تم تجهيز ${digits(izmir.checked)} من أصل ${digits(izmir.total)}',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('/'),
      findsNothing,
      reason: 'no bare fractions anywhere on the screen',
    );
    expect(
      find.byIcon(Icons.delete_outline),
      findsNothing,
      reason: 'delete sits behind the row menu',
    );
    if (capture) {
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage();
        final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        File('/downloads/packing-trips-ar.png')
            .writeAsBytesSync(bytes.buffer.asUint8List());
        image.dispose();
      });
    }
    await tester.tap(find.text('إزمير'));
    await tester.pumpAndSettle();
    expect(find.text('بطاقة الرحلة'), findsOneWidget);
    expect(model.destination, 'إزمير');
    expect(
      find.text('3 ليالٍ، 3 مسافرين'),
      findsOneWidget,
      reason: 'two adults and one child, three nights',
    );
    expect(find.text('ما في الحقائب'), findsOneWidget);
    expect(find.text('حقيبة اليد'), findsOneWidget);
    expect(find.text('حقيبة السفر'), findsOneWidget);
    expect(find.text('الحقيبة المشتركة'), findsOneWidget);
    expect(
      find.textContaining('٪'),
      findsNWidgets(4),
      reason:
          'three bags plus the trip total, one Arabic-Indic percentage each',
    );
    if (capture) {
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage();
        final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        File('/downloads/packing-bags-ar.png')
            .writeAsBytesSync(bytes.buffer.asUint8List());
        image.dispose();
      });
    }
    await tester.tap(find.text('افتح قائمة الذهاب'));
    await tester.pumpAndSettle();
    expect(
      find.text('قائمتي'),
      findsOneWidget,
      reason: 'the title no longer truncates',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('trip pass line uses singular forms for one traveller', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    await prefs.setBool('arabic', true);
    final model = Packing(prefs);
    await model.start(Trip.city, 1, 0, {});
    model.depart = DateTime(2027, 2, 1);
    model.arrival = DateTime(2027, 2, 2);
    await model.save();
    await tester.pumpWidget(PackingApp(model: model));
    await tester.pumpAndSettle();
    expect(find.text('ليلة واحدة، مسافر واحد'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Arabic checklist search and still-to-pack filter', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    await prefs.setBool('arabic', true);
    final model = Packing(prefs);
    await model.start(Trip.city, 1, 0, {});
    model.destination = 'إزمير';
    model.depart = DateTime(2027, 1, 12);
    model.arrival = DateTime(2027, 1, 15);
    await model.save();
    final capture = Platform.environment['QA_SHOTS'] == '1';
    final key = GlobalKey();
    if (capture) {
      await tester.runAsync(() async {
        for (final (family, path) in [
          ('Almarai', 'assets/fonts/Almarai-Regular.ttf'),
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
    await tester.tap(find.byTooltip('ابحث عن غرض'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'جواز');
    await tester.pumpAndSettle();
    expect(find.text('النتائج: 1'), findsOneWidget);
    expect(find.textContaining('جواز'), findsWidgets);
    expect(find.textContaining('فرشاة'), findsNothing);
    if (capture) {
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage();
        final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        File('/downloads/packing-search-ar.png')
            .writeAsBytesSync(bytes.buffer.asUint8List());
        image.dispose();
      });
    }
    await tester.tap(find.byTooltip('ابحث عن غرض'));
    await tester.pumpAndSettle();
    final firstBox = find.byType(Checkbox).first;
    await tester.tap(firstBox);
    await tester.pumpAndSettle();
    final packedName = (tester.widget<Checkbox>(firstBox).value == true)
        ? true
        : false;
    expect(packedName, isTrue);
    await tester.tap(find.text('المتبقي فقط'));
    await tester.pumpAndSettle();
    expect(
      find.byType(Checkbox).evaluate().length,
      lessThan(model.items(returning: false).length),
    );
    expect(tester.takeException(), isNull);
  });
}
