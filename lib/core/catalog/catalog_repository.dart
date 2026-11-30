import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../db/built_ins.dart' as db_built_ins;
import '../db/repository_exceptions.dart';
import '../utils/ids.dart';
import 'catalog_kind.dart';

/// Reads, seeds and extends the catalog of built-in and custom values.
class CatalogRepository {
  /// Creates a repository; [now] is injectable for tests.
  CatalogRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  /// Fixed timestamp of seeded rows, so every device agrees (ADR-0008).
  static final DateTime builtInTimestamp = db_built_ins.builtInTimestamp;

  /// Deterministic id of a built-in value: `<kind>:<key>`.
  static String builtInId(CatalogKind kind, String key) =>
      db_built_ins.builtInId(kind.name, key);

  /// Inserts every built-in value that is missing (idempotent).
  Future<void> seedBuiltIns() async {
    await _db.batch((batch) {
      batch.insertAll(_db.catalogItems, [
        for (final kind in CatalogKind.values)
          for (final key in kind.builtInKeys)
            CatalogItemsCompanion.insert(
              id: builtInId(kind, key),
              kind: kind,
              builtInKey: Value(key),
              createdAt: builtInTimestamp,
              updatedAt: builtInTimestamp,
            ),
      ], mode: InsertMode.insertOrIgnore);
    });
  }

  /// Streams every value of [kind], built-in and custom (unsorted).
  Stream<List<CatalogItem>> watch(CatalogKind kind) => (_db.select(
    _db.catalogItems,
  )..where((t) => t.kind.equalsValue(kind))).watch();

  /// Adds a custom value; returns the existing custom item if one has the
  /// same label (case-insensitive). Throws [ArgumentError] on a blank label.
  Future<CatalogItem> createCustom(CatalogKind kind, String label) async {
    final text = label.trim();
    if (text.isEmpty) throw ArgumentError.value(label, 'label', 'is blank');
    return _db.transaction(() async {
      final customs = await (_db.select(
        _db.catalogItems,
      )..where((t) => t.kind.equalsValue(kind) & t.builtInKey.isNull())).get();
      final lower = text.toLowerCase();
      for (final item in customs) {
        if (item.label?.toLowerCase() == lower) return item;
      }
      final now = _now().toUtc();
      final row = CatalogItemsCompanion.insert(
        id: newId(),
        kind: kind,
        label: Value(text),
        createdAt: now,
        updatedAt: now,
      );
      return _db.into(_db.catalogItems).insertReturning(row);
    });
  }

  Future<CatalogItem> _customItem(String id) async {
    final item = await (_db.select(
      _db.catalogItems,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (item == null || item.builtInKey != null) {
      throw ArgumentError.value(id, 'id', 'not a custom catalog value');
    }
    return item;
  }

  /// Renames a custom value.
  ///
  /// Throws [ArgumentError] for a blank label or a built-in, and
  /// [DuplicateNameException] when another custom value of the kind has the
  /// same label (case-insensitive).
  Future<void> rename(String id, String label) async {
    final text = label.trim();
    if (text.isEmpty) throw ArgumentError.value(label, 'label', 'is blank');
    await _db.transaction(() async {
      final item = await _customItem(id);
      final others =
          await (_db.select(_db.catalogItems)..where(
                (t) =>
                    t.kind.equalsValue(item.kind) &
                    t.builtInKey.isNull() &
                    t.id.equals(id).not(),
              ))
              .get();
      final lower = text.toLowerCase();
      if (others.any((o) => o.label?.toLowerCase() == lower)) {
        throw const DuplicateNameException();
      }
      await (_db.update(_db.catalogItems)..where((t) => t.id.equals(id))).write(
        CatalogItemsCompanion(
          label: Value(text),
          updatedAt: Value(_now().toUtc()),
        ),
      );
    });
  }

  /// Streams how many coffees use each value of [kind], keyed by item id.
  Stream<Map<String, int>> watchUsage(CatalogKind kind) {
    final links = _db.coffeeCatalogItems;
    final count = links.coffeeId.count();
    final query =
        _db.selectOnly(links).join([
            innerJoin(
              _db.catalogItems,
              _db.catalogItems.id.equalsExp(links.itemId),
            ),
          ])
          ..addColumns([links.itemId, count])
          ..where(_db.catalogItems.kind.equalsValue(kind))
          ..groupBy([links.itemId]);
    return query.watch().map(
      (rows) => {for (final r in rows) r.read(links.itemId)!: r.read(count)!},
    );
  }

  /// Deletes a custom value nobody uses.
  ///
  /// Throws [ArgumentError] for a built-in and [InUseException] when used.
  Future<void> deleteCustom(String id) => _db.transaction(() async {
    await _customItem(id);
    final used = await (_db.select(
      _db.coffeeCatalogItems,
    )..where((t) => t.itemId.equals(id))).get();
    if (used.isNotEmpty) throw const InUseException();
    await (_db.delete(_db.catalogItems)..where((t) => t.id.equals(id))).go();
  });

  /// Deletes custom value [id], moving its coffees to [withId] (another value
  /// of the same kind) or, when null, removing it from those coffees.
  Future<void> replace(String id, String? withId) => _db.transaction(() async {
    final item = await _customItem(id);
    if (withId != null) {
      final target = await (_db.select(
        _db.catalogItems,
      )..where((t) => t.id.equals(withId))).getSingleOrNull();
      if (target == null || target.id == id || target.kind != item.kind) {
        throw ArgumentError.value(
          withId,
          'withId',
          'not another ${item.kind.name} value',
        );
      }
    }
    final links = await (_db.select(
      _db.coffeeCatalogItems,
    )..where((t) => t.itemId.equals(id))).get();
    final coffeeIds = [for (final l in links) l.coffeeId];
    if (withId != null) {
      await _db.batch(
        (b) => b.insertAll(_db.coffeeCatalogItems, [
          for (final c in coffeeIds)
            CoffeeCatalogItemsCompanion.insert(coffeeId: c, itemId: withId),
        ], mode: InsertMode.insertOrIgnore),
      );
    }
    await (_db.delete(
      _db.coffeeCatalogItems,
    )..where((t) => t.itemId.equals(id))).go();
    await (_db.delete(_db.catalogItems)..where((t) => t.id.equals(id))).go();
    await (_db.update(_db.coffees)..where((t) => t.id.isIn(coffeeIds))).write(
      CoffeesCompanion(updatedAt: Value(_now().toUtc())),
    );
  });
}
