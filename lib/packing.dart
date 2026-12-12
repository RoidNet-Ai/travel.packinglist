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
  List<String> get carry => prefs.getStringList('carry') ?? [];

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
      }),
    );
  }
}
