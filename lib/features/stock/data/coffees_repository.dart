import 'package:drift/drift.dart';

import '../../../core/catalog/catalog_kind.dart';
import '../../../core/db/app_database.dart';
import '../../../core/stock/lots_repository.dart';
import '../../../core/utils/ids.dart';
import '../../../core/utils/text.dart';

/// Form values of a coffee (immutable); validated by the repository.
class CoffeeDraft {
  /// Creates a draft; [itemIds] holds the picked catalog ids per kind.
  const CoffeeDraft({
    required this.name,
    this.roaster,
    this.region,
    this.farm,
    this.notes,
    this.itemIds = const {},
  });

  /// Coffee name (required, non-blank).
  final String name;

  /// Roaster name.
  final String? roaster;

  /// Region within the origin country.
  final String? region;

  /// Farm or producer.
  final String? farm;

  /// Free notes.
  final String? notes;

  /// Selected catalog item ids per kind (at most one for single kinds).
  final Map<CatalogKind, List<String>> itemIds;
}

/// A coffee with its resolved catalog values.
class CoffeeView {
  /// Creates a view.
  const CoffeeView({required this.coffee, required this.items});

  /// The coffee row.
  final Coffee coffee;

  /// Its catalog values per kind (kinds with no value are absent).
  final Map<CatalogKind, List<CatalogItem>> items;
}

/// Reads and writes coffees and their catalog links.
class CoffeesRepository {
  /// Creates a repository; [now] is injectable for tests.
  CoffeesRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now,
      _lots = LotsRepository(_db, now: now);

  final AppDatabase _db;
  final DateTime Function() _now;
  final LotsRepository _lots;

  /// Streams every coffee with its catalog values (unsorted).
  Stream<List<CoffeeView>> watchAll() => _viewsQuery().watch().map(_group);

  /// Streams one coffee; `null` once it no longer exists.
  Stream<CoffeeView?> watch(String id) =>
      _viewsQuery(id).watch().map((rows) => _group(rows).firstOrNull);

  /// Creates a coffee, its links and optionally its first bag; returns its id.
  Future<String> create(CoffeeDraft draft, {LotDraft? firstLot}) {
    final fields = _checked(draft);
    return _db.transaction(() async {
      final id = newId();
      final now = _now().toUtc();
      await _db
          .into(_db.coffees)
          .insert(
            CoffeesCompanion.insert(
              id: id,
              name: fields.name,
              createdAt: now,
              updatedAt: now,
              roaster: Value(fields.roaster),
              region: Value(fields.region),
              farm: Value(fields.farm),
              notes: Value(fields.notes),
            ),
          );
      await _insertLinks(id, draft);
      if (firstLot != null) await _lots.insert(id, firstLot);
      return id;
    });
  }

  /// Replaces the fields and links of coffee [id] and bumps `updatedAt`.
  Future<void> update(String id, CoffeeDraft draft) {
    final fields = _checked(draft);
    return _db.transaction(() async {
      await (_db.update(_db.coffees)..where((t) => t.id.equals(id))).write(
        CoffeesCompanion(
          name: Value(fields.name),
          roaster: Value(fields.roaster),
          region: Value(fields.region),
          farm: Value(fields.farm),
          notes: Value(fields.notes),
          updatedAt: Value(_now().toUtc()),
        ),
      );
      await (_db.delete(
        _db.coffeeCatalogItems,
      )..where((t) => t.coffeeId.equals(id))).go();
      await _insertLinks(id, draft);
    });
  }

  /// Deletes coffee [id] with its bags and links; throws
  /// [StockInUseException] if any of its bags has brews.
  Future<void> delete(String id) {
    return _db.transaction(() async {
      final used =
          await (_db.selectOnly(_db.brews).join([
                  innerJoin(_db.lots, _db.lots.id.equalsExp(_db.brews.lotId)),
                ])
                ..addColumns([_db.brews.id])
                ..where(_db.lots.coffeeId.equals(id))
                ..limit(1))
              .get();
      if (used.isNotEmpty) throw const StockInUseException();
      await (_db.delete(_db.coffees)..where((t) => t.id.equals(id))).go();
    });
  }

  ({String name, String? roaster, String? region, String? farm, String? notes})
  _checked(CoffeeDraft draft) {
    final name = blankToNull(draft.name);
    if (name == null) throw ArgumentError.value(draft.name, 'name', 'is blank');
    for (final MapEntry(:key, :value) in draft.itemIds.entries) {
      if (!key.multiple && value.toSet().length > 1) {
        throw ArgumentError.value(value, key.name, 'allows one value only');
      }
    }
    return (
      name: name,
      roaster: blankToNull(draft.roaster),
      region: blankToNull(draft.region),
      farm: blankToNull(draft.farm),
      notes: blankToNull(draft.notes),
    );
  }

  Future<void> _insertLinks(String coffeeId, CoffeeDraft draft) async {
    final ids = {for (final list in draft.itemIds.values) ...list};
    await _db.batch((batch) {
      batch.insertAll(_db.coffeeCatalogItems, [
        for (final itemId in ids)
          CoffeeCatalogItemsCompanion.insert(
            coffeeId: coffeeId,
            itemId: itemId,
          ),
      ]);
    });
  }

  JoinedSelectStatement<HasResultSet, dynamic> _viewsQuery([String? id]) {
    final query = _db.select(_db.coffees).join([
      leftOuterJoin(
        _db.coffeeCatalogItems,
        _db.coffeeCatalogItems.coffeeId.equalsExp(_db.coffees.id),
      ),
      leftOuterJoin(
        _db.catalogItems,
        _db.catalogItems.id.equalsExp(_db.coffeeCatalogItems.itemId),
      ),
    ]);
    if (id != null) query.where(_db.coffees.id.equals(id));
    return query;
  }

  List<CoffeeView> _group(List<TypedResult> rows) {
    final coffees = <String, Coffee>{};
    final items = <String, Map<CatalogKind, List<CatalogItem>>>{};
    for (final row in rows) {
      final coffee = row.readTable(_db.coffees);
      coffees[coffee.id] = coffee;
      final byKind = items.putIfAbsent(coffee.id, () => {});
      final item = row.readTableOrNull(_db.catalogItems);
      if (item != null) (byKind[item.kind] ??= []).add(item);
    }
    return [
      for (final e in coffees.entries)
        CoffeeView(coffee: e.value, items: items[e.key]!),
    ];
  }
}
