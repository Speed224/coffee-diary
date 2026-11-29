import 'package:drift/drift.dart';

import '../db/app_database.dart';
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
  static final DateTime builtInTimestamp = DateTime.utc(2026);

  /// Deterministic id of a built-in value: `<kind>:<key>`.
  static String builtInId(CatalogKind kind, String key) => '${kind.name}:$key';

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
}
