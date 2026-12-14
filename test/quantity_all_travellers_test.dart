import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_packinglist/packing.dart';
import 'package:travel_packinglist/templates.dart';

/// Setting a count for one traveller and then for the whole party.
///
/// Each traveller has their own row in the list, so the party action has to
/// find the same template line for the other people and leave the rest of the
/// list alone. What this cannot see: the menu that offers the action, and how
/// the count is drawn. The widget tests and the frame cover those.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<Packing> trip(int adults, int kids) async {
    final prefs = await SharedPreferences.getInstance();
    final model = Packing(prefs);
    await model.start(Trip.beach, adults, kids, {});
    return model;
  }

  Item rowFor(Packing model, int person, int entry) => model
      .items(returning: false)
      .firstWhere((i) => i.person == person && i.id.endsWith(':$entry'));

  test('the party action sets the same count on every traveller', () async {
    final model = await trip(3, 0);
    final first = rowFor(model, 0, 1);
    await model.setQuantity(first, 5);
    await model.setQuantityForAll(first, 5);
    for (final person in [0, 1, 2]) {
      expect(
        model.quantity(rowFor(model, person, 1)),
        5,
        reason: 'traveller $person kept the default',
      );
    }
  });

  test('it leaves other lines and other entries alone', () async {
    final model = await trip(2, 0);
    final target = rowFor(model, 0, 1);
    final otherLine = rowFor(model, 1, 2);
    final before = model.quantity(otherLine);
    await model.setQuantityForAll(target, 3);
    expect(model.quantity(otherLine), before);
    expect(model.quantity(rowFor(model, 0, 2)), before);
  });

  test(
    'a row that follows the nights keeps following them for everyone',
    () async {
      final model = await trip(2, 0);
      model.depart = DateTime(2027, 3, 1);
      model.arrival = DateTime(2027, 3, 6);
      final first = rowFor(model, 0, 4);
      expect(
        model.isPerDay(first),
        isTrue,
        reason: 'entry 4 is a per-day line',
      );
      final nights = model.nights;
      await model.setQuantityForAll(first, 2);
      for (final person in [0, 1]) {
        final row = rowFor(model, person, 4);
        expect(model.isPerDay(row), isTrue);
        expect(model.quantity(row), nights);
      }
    },
  );

  test('a one-traveller trip is unchanged by the action', () async {
    final model = await trip(1, 0);
    final first = rowFor(model, 0, 1);
    await model.setQuantity(first, 4);
    await model.setQuantityForAll(first, 4);
    expect(model.quantity(first), 4);
  });
}
