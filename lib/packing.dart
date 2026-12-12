import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'templates.dart';

class Item {
  Item(this.id, this.person, this.entry);
  final String id;
  final int? person;
  final Entry entry;
}

class Packing {
  Packing(this.prefs) {
    final raw = prefs.getString('trip');
    if (raw == null) return;
    final map = jsonDecode(raw) as Map<String, dynamic>;
    trip = Trip.values.byName(map['type'] as String);
    destination = map['destination'] as String? ?? '';
    depart = DateTime.tryParse(map['depart'] as String? ?? '');
    arrival = DateTime.tryParse(map['arrival'] as String? ?? '');
    adults = map['adults'] as int;
    kids = map['kids'] as int;
    conditions = (map['conditions'] as List)
        .map((x) => Condition.values.byName(x as String))
        .toSet();
    outgoing = (map['outgoing'] as List).cast<String>().toSet();
    returning = (map['returning'] as List).cast<String>().toSet();
    extras = (map['extras'] as List).cast<String>();
    qty =
        (map['qty'] as Map?)?.map((k, v) => MapEntry(k as String, v as int)) ??
        {};
    perDay = ((map['perDay'] as List?) ?? const []).cast<String>().toSet();
    onceOnly = ((map['onceOnly'] as List?) ?? const []).cast<String>().toSet();
  }
  final SharedPreferences prefs;
  Trip? trip;
  String destination = '';
  DateTime? depart, arrival;
  int adults = 1;
  int kids = 0;
  Set<Condition> conditions = {};
  Set<String> outgoing = {}, returning = {};
  List<String> extras = [];
  Map<String, int> qty = {};
  Set<String> perDay = {};
  Set<String> onceOnly = {};
  List<String> get carry => prefs.getStringList('carry') ?? [];

  /// Whole nights between departure and arrival, at least one.
  int get nights {
    final d = depart, a = arrival;
    if (d == null || a == null) return 1;
    final n = a.difference(d).inDays;
    return n < 1 ? 1 : n;
  }

  /// Base entries that are one per day: underwear, day clothes, sleepwear.
  static const perDayBase = {4, 5, 6};

  bool isPerDay(Item item) {
    if (perDay.contains(item.id)) return true;
    if (onceOnly.contains(item.id)) return false;
    final parts = item.id.split(':');
    if (parts.length != 2) return false;
    if (!parts[0].startsWith('p') && !parts[0].startsWith('k')) return false;
    final j = int.tryParse(parts[1]);
    return j != null && perDayBase.contains(j);
  }

  /// How many of one item this trip needs.
  int quantity(Item item) {
    final set = qty[item.id];
    if (set != null) return set;
    if (isPerDay(item)) return nights.clamp(1, 14);
    return 1;
  }

  Future<void> setQuantity(Item item, int value) {
    perDay.remove(item.id);
    qty[item.id] = value.clamp(1, 30);
    return save();
  }

  Future<void> followNights(Item item, bool on) {
    qty.remove(item.id);
    if (on) {
      perDay.add(item.id);
      onceOnly.remove(item.id);
    } else {
      perDay.remove(item.id);
      onceOnly.add(item.id);
      qty[item.id] = 1;
    }
    return save();
  }

  Future<void> addExtra(String text) async {
    final clean = text.trim();
    if (clean.isEmpty || extras.contains(clean)) return;
    extras = [...extras, clean];
    await save();
  }

  Future<void> renameExtra(int index, String text) async {
    final clean = text.trim();
    if (clean.isEmpty || index < 0 || index >= extras.length) return;
    extras = [...extras]..[index] = clean;
    await save();
  }

  Future<void> removeExtra(int index) async {
    if (index < 0 || index >= extras.length) return;
    extras = [...extras]..removeAt(index);
    final id = 'note:$index';
    outgoing.remove(id);
    returning.remove(id);
    for (final set in [outgoing, returning]) {
      final moved = <String>{};
      for (final x in set) {
        if (x.startsWith('note:')) {
          final k = int.tryParse(x.substring(5));
          if (k != null && k > index) moved.add('note:${k - 1}');
          continue;
        }
        moved.add(x);
      }
      set
        ..clear()
        ..addAll(moved);
    }
    for (final map in [qty]) {
      final moved = <String, int>{};
      for (final e in map.entries) {
        if (e.key.startsWith('note:')) {
          final k = int.tryParse(e.key.substring(5));
          if (k == null || k == index) continue;
          moved['note:${k > index ? k - 1 : k}'] = e.value;
          continue;
        }
        moved[e.key] = e.value;
      }
      map
        ..clear()
        ..addAll(moved);
    }
    final once = <String>{};
    for (final x in onceOnly) {
      if (x.startsWith('note:')) {
        final k = int.tryParse(x.substring(5));
        if (k == null || k == index) continue;
        once.add('note:${k > index ? k - 1 : k}');
        continue;
      }
      once.add(x);
    }
    onceOnly = once;
    final keep = <String>{};
    for (final x in perDay) {
      if (x.startsWith('note:')) {
        final k = int.tryParse(x.substring(5));
        if (k == null || k == index) continue;
        keep.add('note:${k > index ? k - 1 : k}');
        continue;
      }
      keep.add(x);
    }
    perDay = keep;
    await save();
  }

  Future<void> start(
    Trip type,
    int adults,
    int kids,
    Set<Condition> conditions,
  ) {
    trip = type;
    destination = '';
    depart = arrival = null;
    this.adults = adults;
    this.kids = kids;
    this.conditions = {...conditions};
    outgoing.clear();
    returning.clear();
    qty.clear();
    perDay.clear();
    onceOnly.clear();
    extras = List.of(carry);
    return save();
  }

  Future<void> note(String text) async {
    final next = [...carry];
    if (!next.contains(text)) next.add(text);
    await prefs.setStringList('carry', next);
  }

  Future<void> forget(String text) =>
      prefs.setStringList('carry', carry.where((x) => x != text).toList());

  List<Item> items({required bool returning}) {
    if (trip == null) return [];
    final template = templates[trip]!;
    return [
      for (var i = 0; i < adults + kids; i++) ...[
        for (final (j, e) in base.indexed) Item('p$i:$j', i, e),
        if (i >= adults)
          for (final (j, e) in children.indexed) Item('k$i:$j', i, e),
        for (final (j, e) in template.indexed)
          if (e.$1 != Bag.shared) Item('t$i:$j', i, e),
        for (final c in conditions)
          if (conditionItems[c]!.$1 != Bag.shared)
            Item('c$i:${c.name}', i, conditionItems[c]!),
      ],
      for (final (j, e) in common.indexed) Item('common:$j', null, e),
      for (final (j, e) in template.indexed)
        if (e.$1 == Bag.shared) Item('shared:$j', null, e),
      for (final c in conditions)
        if (conditionItems[c]!.$1 == Bag.shared)
          Item('shared:${c.name}', null, conditionItems[c]!),
      for (final (j, e) in extras.indexed)
        Item('note:$j', null, (Bag.shared, e, e)),
      if (returning)
        for (final (j, e) in roomSweep.indexed) Item('return:$j', null, e),
    ];
  }

  Future<void> save() async {
    await prefs.setString(
      'trip',
      jsonEncode({
        'type': trip!.name,
        'destination': destination,
        'depart': depart?.toIso8601String(),
        'arrival': arrival?.toIso8601String(),
        'adults': adults,
        'kids': kids,
        'conditions': conditions.map((x) => x.name).toList(),
        'outgoing': outgoing.toList(),
        'returning': returning.toList(),
        'extras': extras,
        'qty': qty,
        'perDay': perDay.toList(),
        'onceOnly': onceOnly.toList(),
      }),
    );
  }
}
