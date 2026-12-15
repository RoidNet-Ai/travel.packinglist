import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'templates.dart';

class Item {
  Item(this.id, this.person, this.entry);
  final String id;
  final int? person;
  final Entry entry;
}

class TripSummary {
  TripSummary({
    required this.id,
    required this.trip,
    required this.destination,
    required this.depart,
    required this.arrival,
    required this.checked,
    required this.total,
    this.bags = const {},
  });

  /// Packed and total per bag, for trips saved since this was recorded. Older
  /// trips carry none, and the card simply shows the aggregate bar.
  final Map<String, List<int>> bags;

  final String id;
  final Trip trip;
  final String destination;
  final DateTime? depart;
  final DateTime? arrival;
  final int checked;
  final int total;
}

class Packing {
  Packing(this.prefs) {
    final raw = prefs.getString('trip');
    if (raw == null) return;
    _load(jsonDecode(raw) as Map<String, dynamic>);
  }

  void _load(Map<String, dynamic> map) {
    id = map['id'] as String?;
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
    removed = ((map['removed'] as List?) ?? const []).cast<String>().toSet();
    qty =
        (map['qty'] as Map?)?.map((k, v) => MapEntry(k as String, v as int)) ??
        {};
    perDay = ((map['perDay'] as List?) ?? const []).cast<String>().toSet();
    onceOnly = ((map['onceOnly'] as List?) ?? const []).cast<String>().toSet();
    renamed = ((map['renamed'] as Map?) ?? const {}).map(
      (k, v) => MapEntry(k as String, v as String),
    );
    pinned = ((map['pinned'] as List?) ?? const []).cast<String>().toSet();
  }

  final SharedPreferences prefs;
  String? id;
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

  /// Template items this trip does not need. Hidden, not deleted: the template
  /// and the other trips keep them, and undo brings them straight back.
  Set<String> removed = {};

  /// Items the traveller wants at the top of their bag. PackPoint's own tips
  /// tell people to drag items into their own order; a one-tap move gets the
  /// same result without a drag on a list that is 40 rows long.
  Set<String> pinned = {};

  /// Your own name for a template item, for this trip only. The template and
  /// the other trips keep theirs, and clearing it brings the original back.
  Map<String, String> renamed = {};
  List<String> get carry => prefs.getStringList('carry') ?? [];

  /// Your own items from earlier trips, newest first, so adding one again is
  /// a tap instead of typing it from memory.
  List<String> get knownExtras {
    final seen = <String>{};
    final out = <String>[];
    for (final map in archiveRaw) {
      for (final raw in (map['extras'] as List? ?? const [])) {
        final text = raw is String ? raw.trim() : '';
        if (text.isNotEmpty && seen.add(text)) out.add(text);
      }
    }
    for (final text in extras) {
      if (seen.add(text)) out.add(text);
    }
    return out;
  }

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

  /// The same line of the template for every traveller on this trip.
  ///
  /// Each person carries their own row, so a quantity set on one traveller's
  /// underwear leaves the other two at the default. The row is identified by
  /// the part of the id after the colon, which is the template entry and not
  /// the person, so p0:4, p1:4 and k2:4 are one line for three people.
  /// The mode travels too: a row that follows the nights keeps following them
  /// for everyone instead of freezing today's number on the others.
  Future<void> setQuantityForAll(Item item, int value) {
    if (trip == null) return Future<void>.value();
    final suffix = item.id.split(':').last;
    final follow = isPerDay(item);
    for (final other in items(returning: false)) {
      if (other.person == null || other.id.split(':').last != suffix) continue;
      qty.remove(other.id);
      onceOnly.remove(other.id);
      if (follow) {
        perDay.add(other.id);
      } else {
        perDay.remove(other.id);
        qty[other.id] = value.clamp(1, 30);
      }
    }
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

  Future<void> removeItem(String id) async {
    removed = {...removed, id};
    await save();
  }

  Future<void> restoreItem(String id) async {
    removed = {...removed}..remove(id);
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
    id = DateTime.now().toIso8601String();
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
    removed.clear();
    return save();
  }

  /// Clears every tick on one leg, keeping items, quantities and notes.
  /// Competitor reviews repeat that unchecking a whole list is painful or
  /// impossible; here it is one tap, and the caller offers undo.
  Future<Set<String>> uncheckAll({required bool returning}) async {
    final before = {...(returning ? this.returning : outgoing)};
    (returning ? this.returning : outgoing).clear();
    await save();
    return before;
  }

  /// Restores ticks cleared by [uncheckAll] (the undo path).
  Future<void> restoreChecks(
    Set<String> checks, {
    required bool returning,
  }) async {
    (returning ? this.returning : outgoing)
      ..clear()
      ..addAll(checks);
    await save();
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
    return _built(
      returning: returning,
      template: template,
    ).where((item) => !removed.contains(item.id)).toList(growable: false);
  }

  List<Item> _built({required bool returning, required List<Entry> template}) {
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

  /// Every trip kept on this device, newest first.
  List<Map<String, dynamic>> get archiveRaw {
    final raw = prefs.getString('trips');
    if (raw == null) return [];
    return (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
  }

  List<TripSummary> get trips => [
    for (final map in archiveRaw)
      if (Trip.values.byName(map['type'] as String) case final type)
        TripSummary(
          id: map['id'] as String? ?? '',
          trip: type,
          destination: map['destination'] as String? ?? '',
          depart: DateTime.tryParse(map['depart'] as String? ?? ''),
          arrival: DateTime.tryParse(map['arrival'] as String? ?? ''),
          checked: (map['outgoing'] as List?)?.length ?? 0,
          total: map['total'] as int? ?? 0,
          bags: ((map['bags'] as Map?) ?? const {}).map(
            (k, v) => MapEntry(
              k as String,
              (v as List).map((e) => e as int).toList(),
            ),
          ),
        ),
  ];

  /// Reopens a stored trip, with its ticks, counts and notes.
  Future<bool> open(String tripId) async {
    final match = archiveRaw.where((m) => m['id'] == tripId);
    if (match.isEmpty) return false;
    _load(match.first);
    await save();
    return true;
  }

  /// Copies a saved trip into a fresh one: same template, travellers,
  /// items, quantities, renames and pins, but no ticks and no dates, so
  /// last year's list is reusable in one tap. Free, unlike competitors
  /// that lock duplicating behind a subscription.
  Future<bool> duplicateTrip(String tripId) async {
    final match = archiveRaw.where((m) => m['id'] == tripId);
    if (match.isEmpty) return false;
    final copy = Map<String, dynamic>.from(match.first);
    copy['id'] = DateTime.now().toIso8601String();
    copy['depart'] = null;
    copy['arrival'] = null;
    copy['outgoing'] = <String>[];
    copy['returning'] = <String>[];
    _load(copy);
    await save();
    return true;
  }

  Future<void> deleteTrip(String tripId) async {
    await prefs.setString(
      'trips',
      jsonEncode(archiveRaw.where((m) => m['id'] != tripId).toList()),
    );
    if (id != tripId) return;
    await prefs.remove('trip');
    id = null;
    trip = null;
    destination = '';
    depart = arrival = null;
    adults = 1;
    kids = 0;
    conditions = {};
    outgoing = {};
    returning = {};
    extras = [];
    removed.clear();
    qty.clear();
    perDay.clear();
    onceOnly.clear();
    renamed.clear();
    pinned.clear();
  }

  /// An empty name clears the override rather than storing a blank row.
  Future<void> renameItem(String id, String name) {
    final text = name.trim();
    if (text.isEmpty) {
      renamed.remove(id);
    } else {
      renamed[id] = text;
    }
    return save();
  }

  Future<void> togglePinned(String id) async {
    if (!pinned.remove(id)) pinned.add(id);
    await save();
  }

  Future<void> save() async {
    final map = {
      'id': id,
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
      'removed': removed.toList(),
      'qty': qty,
      'perDay': perDay.toList(),
      'onceOnly': onceOnly.toList(),
      'renamed': renamed,
      'pinned': pinned.toList(),
      'total': items(returning: false).length,
      // Per bag, so the trips list can say what is left instead of only how
      // much is done: [packed, total] keyed by bag name.
      'bags': () {
        final totals = <String, List<int>>{};
        for (final item in items(returning: false)) {
          final row = totals.putIfAbsent(item.entry.$1.name, () => [0, 0]);
          row[1] += 1;
          if (outgoing.contains(item.id)) row[0] += 1;
        }
        return totals;
      }(),
    };
    await prefs.setString('trip', jsonEncode(map));
    final kept = archiveRaw.where((m) => m['id'] != id).toList()
      ..insert(0, map);
    await prefs.setString('trips', jsonEncode(kept.take(20).toList()));
  }
}
