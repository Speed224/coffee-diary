import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../utils/fold.dart';
import 'built_in_method.dart';
import 'ordered_item.dart';

/// The fields of a method that decide its default place.
typedef MethodOrderKey = ({String? builtInKey, String name});

/// Rank of a method in the default order: built-ins in [BuiltInMethod] order,
/// unknown built-in keys right after them, custom methods ([builtInKey] null)
/// last.
int defaultMethodRank(String? builtInKey) {
  const keys = BuiltInMethod.values;
  if (builtInKey == null) return keys.length + 1;
  final at = keys.indexWhere((m) => m.name == builtInKey);
  return at < 0 ? keys.length : at;
}

/// The default method order (no user order, ADR-0038): [defaultMethodRank],
/// then the lower-cased name.
int compareDefaultMethods(MethodOrderKey a, MethodOrderKey b) {
  final r = defaultMethodRank(a.builtInKey)
      .compareTo(defaultMethodRank(b.builtInKey));
  return r != 0 ? r : compareNames(a.name, b.name);
}

/// The user's order of methods (`sortOrder`), ties in the default order;
/// [labelOf] names a method (the localized label in the UI, else its name).
int compareMethods(
  BrewMethod a,
  BrewMethod b, {
  String Function(BrewMethod m)? labelOf,
}) {
  final o = a.sortOrder.compareTo(b.sortOrder);
  if (o != 0) return o;
  final label = labelOf ?? (m) => m.name ?? '';
  return compareDefaultMethods(
    (builtInKey: a.builtInKey, name: label(a)),
    (builtInKey: b.builtInKey, name: label(b)),
  );
}

/// Sorts [items] (grinders, waters) by the user's order (`sortOrder`), ties
/// by lower-cased name.
List<T> sortByUserOrder<T extends OrderedItem>(Iterable<T> items) =>
    [...items]..sort((a, b) {
      final o = a.sortOrder.compareTo(b.sortOrder);
      return o != 0 ? o : compareNames(a.name, b.name);
    });

/// Case- and accent-insensitive name order (grinders, custom methods).
int compareNames(String a, String b) => compareFolded(a, b);

/// The starting user order of methods stored without one (DB step v8 → v9,
/// export step 8): `id → position` in the default order.
Map<String, int> defaultMethodPositions(
  Iterable<({String id, String? builtInKey, String? name})> rows,
) => _positionsOf(
  rows,
  (r) => r.id,
  (a, b) => compareDefaultMethods(
    (builtInKey: a.builtInKey, name: a.name ?? ''),
    (builtInKey: b.builtInKey, name: b.name ?? ''),
  ),
);

/// Same as [defaultMethodPositions] for grinders (by name).
Map<String, int> defaultGrinderPositions(
  Iterable<({String id, String name})> rows,
) => _positionsOf(rows, (r) => r.id, (a, b) => compareNames(a.name, b.name));

Map<String, int> _positionsOf<T>(
  Iterable<T> rows,
  String Function(T row) idOf,
  int Function(T a, T b) compare,
) {
  final sorted = [...rows]..sort(compare);
  return {for (final (i, r) in sorted.indexed) idOf(r): i};
}

/// The new positions after the user put [ids] first, in this order; the other
/// ids of [current] (the stored order) follow in their stored order. Only the
/// ids whose position changes are returned.
Map<String, int> reorderedPositions(
  List<String> ids,
  List<({String id, int sortOrder})> current,
) {
  final known = {for (final c in current) c.id: c.sortOrder};
  final wanted = [
    for (final id in ids.toSet())
      if (known.containsKey(id)) id,
  ];
  final first = wanted.toSet();
  final order = [
    ...wanted,
    for (final c in current)
      if (!first.contains(c.id)) c.id,
  ];
  return {
    for (final (i, id) in order.indexed)
      if (known[id] != i) id: i,
  };
}

/// The position after the last row of [table] (0 when empty): new rows go at
/// the end of the user's order.
Future<int> nextSortOrder<T extends HasResultSet, D>(
  DatabaseConnectionUser db,
  ResultSetImplementation<T, D> table,
  Expression<int> sortOrder,
) async {
  final last = sortOrder.max();
  final max = await (db.selectOnly(
    table,
  )..addColumns([last])).map((r) => r.read(last)).getSingle();
  return (max ?? -1) + 1;
}
