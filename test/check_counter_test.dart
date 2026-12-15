// The header line has to follow the boxes. It never did: it passed the whole
// Item to a Set<String>, so the count was always zero, and the boxes looked right
// because they test item.id. This drives it the way a person does.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_packinglist/main.dart';
import 'package:travel_packinglist/packing.dart';

void main() {
  testWidgets('the checked counter follows the boxes, up and down', (t) async {
    SharedPreferences.setMockInitialValues({
      'arabic': false,
      'trip': jsonEncode({
        'id': 'counter',
        'type': 'beach',
        'destination': 'Antalya',
        'depart': '2026-06-12',
        'arrival': '2026-06-19',
        'adults': 2,
        'kids': 1,
        'conditions': <String>['heat'],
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
    final model = Packing(await SharedPreferences.getInstance());
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(PackingApp(model: model));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Open departure list'));
    await t.pumpAndSettle();

    final total = model.items(returning: false).length;
    expect(
      find.text('0 of $total checked'),
      findsOneWidget,
      reason: 'the list opens with nothing packed',
    );

    await t.tap(find.byType(Checkbox).at(0));
    await t.pumpAndSettle();
    expect(
      find.text('1 of $total checked'),
      findsOneWidget,
      reason: 'one box ticked and the header still does not say one',
    );
    // The bag line under the header counts the same way and had the same bug.
    final all = model.items(returning: false);
    final firstBag = all.where((i) => i.entry.$1 == all.first.entry.$1).length;
    expect(
      find.text('1 of $firstBag'),
      findsOneWidget,
      reason: 'the bag line did not follow the tick either',
    );

    await t.tap(find.byType(Checkbox).at(1));
    await t.pumpAndSettle();
    expect(find.text('2 of $total checked'), findsOneWidget);

    await t.tap(find.byType(Checkbox).at(0));
    await t.pumpAndSettle();
    expect(
      find.text('1 of $total checked'),
      findsOneWidget,
      reason: 'unticking has to move the counter back down, not only up',
    );
  });
}
