import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_packinglist/main.dart';
import 'package:travel_packinglist/packing.dart';

/// PackPoint's one-star reviews name this directly: "has no way to edit item
/// names". A template row has to be renameable for one trip, keep its tick
/// and its quantity, and give the original name back on demand.
void main() {
  Future<void> openList(WidgetTester tester, Packing model) async {
    await tester.pumpWidget(PackingApp(model: model));
    await tester.pumpAndSettle();
    await tester.tap(find.text('رحلة إلى الشاطئ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('التالي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('جهّز قائمتي'));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    model.depart = DateTime(2027, 1, 12);
    model.arrival = DateTime(2027, 1, 15);
    await model.save();
    await tester.pumpAndSettle();
    await tester.tap(find.text('افتح قائمة الذهاب'));
    await tester.pumpAndSettle();
  }

  testWidgets('a template item can be renamed, and the name sticks', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'arabic': true});
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await prefs.setBool('arabic', true);
    final model = Packing(prefs);
    await openList(tester, model);

    // The first row, whatever it is, gets a new name.
    final firstRow = tester.widget<ListTile>(find.byType(ListTile).first);
    final original = ((firstRow.title as Text).data)!;
    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('إعادة تسمية'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'شاحن سريع');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(find.text('شاحن سريع'), findsOneWidget);
    expect(find.text(original), findsNothing);

    // A new session reads the stored name back.
    final reloaded = Packing(prefs);
    expect(reloaded.renamed.values, contains('شاحن سريع'));

    // The original is one tap away.
    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('استخدم الاسم الأصلي'));
    await tester.pumpAndSettle();
    expect(find.text(original), findsOneWidget);
    expect(find.text('شاحن سريع'), findsNothing);
  });
}
