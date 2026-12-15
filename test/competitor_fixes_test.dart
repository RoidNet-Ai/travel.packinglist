import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_packinglist/packing.dart';
import 'package:travel_packinglist/templates.dart';

/// Quick fixes for repeated competitor complaints (docs/competitor-gaps.md):
/// unchecking a whole list must be one tap with undo, and duplicating a
/// trip to reuse it must be free and keep the customisation.
void main() {
  Future<Packing> model() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    return Packing(prefs);
  }

  test('uncheck all clears one leg and undo restores it exactly', () async {
    final m = await model();
    await m.start(Trip.city, 1, 0, {});
    final items = m.items(returning: false);
    m.outgoing.addAll(items.take(5).map((i) => i.id));
    m.returning.add(items.first.id);
    await m.save();

    final before = await m.uncheckAll(returning: false);
    expect(m.outgoing, isEmpty);
    expect(before.length, 5);
    expect(m.returning, isNotEmpty, reason: 'the other leg is untouched');

    await m.restoreChecks(before, returning: false);
    expect(m.outgoing, before);
  });

  test('duplicate trip reuses the list, unticked and undated', () async {
    final m = await model();
    await m.start(Trip.beach, 2, 1, {Condition.heat});
    m.destination = 'Antalya';
    m.depart = DateTime(2027, 7, 1);
    m.arrival = DateTime(2027, 7, 8);
    await m.addExtra('Snorkel mask');
    final items = m.items(returning: false);
    m.outgoing.addAll(items.take(7).map((i) => i.id));
    await m.renameItem(items.first.id, 'My passport');
    await m.save();
    final originalId = m.id;

    expect(await m.duplicateTrip(originalId!), isTrue);
    expect(m.id, isNot(originalId));
    expect(m.trip, Trip.beach);
    expect(m.adults, 2);
    expect(m.kids, 1);
    expect(m.destination, 'Antalya');
    expect(m.depart, isNull);
    expect(m.arrival, isNull);
    expect(m.outgoing, isEmpty);
    expect(m.extras, contains('Snorkel mask'));
    expect(m.renamed[items.first.id], 'My passport');
    // Both trips are kept.
    expect(m.trips.length, 2);
  });
}
