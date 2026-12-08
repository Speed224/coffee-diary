import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../db/built_ins.dart' as db_built_ins;
import '../db/repository_exceptions.dart';
import '../utils/fold.dart';
import '../utils/ids.dart';
import '../utils/text.dart';
import 'catalog_kind.dart';

/// A table that links an owner row to catalog values.
enum CatalogLink {
  /// Coffee to its roast level and flavours, and (through its origins) its
  /// species, country, process and varieties.
  coffees,

  /// Rating to its flavor tags.
  ratings,
}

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
  /// same label (case and accents ignored, [foldForSearch]). Throws
  /// [ArgumentError] on a blank label.
  Future<CatalogItem> createCustom(CatalogKind kind, String label) async {
    final text = requireName(label, 'label');
    return _db.transaction(() async {
      final customs = await (_db.select(
        _db.catalogItems,
      )..where((t) => t.kind.equalsValue(kind) & t.builtInKey.isNull())).get();
      final key = foldForSearch(text);
      for (final item in customs) {
        final label = item.label;
        if (label != null && foldForSearch(label) == key) return item;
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
  /// same label (case and accents ignored).
  Future<void> rename(String id, String label) async {
    final text = requireName(label, 'label');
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
      final key = foldForSearch(text);
      if (others.any(
        (o) => o.label != null && foldForSearch(o.label!) == key,
      )) {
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

  /// The tables that link a row to catalog values (ADR-0012, ADR-0015).
  ///
  /// Usage, delete and replace iterate this list; a new link table is one
  /// more entry.
  late final List<_LinkTable> _links = [
    _LinkTable(
      which: CatalogLink.coffees,
      table: _db.coffeeCatalogItems,
      owner: _db.coffeeCatalogItems.coffeeId,
      item: _db.coffeeCatalogItems.itemId,
      parent: _db.coffees,
      parentKey: _db.coffees.id,
      parentUpdatedAt: _db.coffees.updatedAt,
    ),
    // The values of a coffee's origins (R20): the owner is the origin, the
    // coffee it belongs to is bumped on a replace.
    _LinkTable(
      which: CatalogLink.coffees,
      table: _db.coffeeOriginItems,
      owner: _db.coffeeOriginItems.originId,
      item: _db.coffeeOriginItems.itemId,
      parent: _db.coffeeOrigins,
      parentKey: _db.coffeeOrigins.id,
      parentUpdatedAt: _db.coffees.updatedAt,
      via: _db.coffeeOrigins,
      viaOwner: _db.coffeeOrigins.id,
      viaTarget: _db.coffeeOrigins.coffeeId,
      target: _db.coffees,
      targetKey: _db.coffees.id,
    ),
    _LinkTable(
      which: CatalogLink.ratings,
      table: _db.ratingFlavorTags,
      owner: _db.ratingFlavorTags.brewId,
      item: _db.ratingFlavorTags.itemId,
      parent: _db.ratings,
      parentKey: _db.ratings.brewId,
      parentUpdatedAt: _db.ratings.updatedAt,
    ),
  ];

  /// Every catalog value linked through [link], grouped by owner key
  /// (coffee id or brew id); owners without links are absent.
  Future<Map<String, List<CatalogItem>>> itemsByOwner(CatalogLink link) async {
    final items = {
      for (final i in await _db.select(_db.catalogItems).get()) i.id: i,
    };
    final byOwner = <String, List<CatalogItem>>{};
    for (final l in _links.where((t) => t.which == link)) {
      final rows = await _db
          .customSelect(l.ownerItemsSql, readsFrom: {l.table})
          .get();
      for (final r in rows) {
        final item = items[r.read<String>('item_id')];
        if (item == null) continue;
        final list = (byOwner[r.read<String>('owner_id')] ??= []);
        if (!list.any((i) => i.id == item.id)) list.add(item);
      }
    }
    return byOwner;
  }

  /// Streams how many times each value of [kind] is used, by coffees and
  /// ratings together, keyed by item id.
  Stream<Map<String, int>> watchUsage(CatalogKind kind) {
    final links = [
      for (final l in _links)
        'SELECT ${l.item.name} AS item_id FROM '
            '${l.table.actualTableName}',
    ].join(' UNION ALL ');
    final query = _db.customSelect(
      'SELECT l.item_id AS item_id, COUNT(*) AS uses FROM ($links) AS l '
      // The kind column is a textEnum: it stores `CatalogKind.name`.
      'JOIN ${_db.catalogItems.actualTableName} AS c ON c.id = l.item_id '
      'WHERE c.${_db.catalogItems.kind.name} = ? GROUP BY l.item_id',
      variables: [Variable<String>(kind.name)],
      readsFrom: {_db.catalogItems, for (final l in _links) l.table},
    );
    return query.watch().map(
      (rows) => {
        for (final r in rows) r.read<String>('item_id'): r.read<int>('uses'),
      },
    );
  }

  /// Deletes a custom value nobody uses.
  ///
  /// Throws [ArgumentError] for a built-in and [InUseException] when used.
  Future<void> deleteCustom(String id) => _db.transaction(() async {
    await _customItem(id);
    for (final l in _links) {
      if ((await l.ownersOf(_db, id)).isNotEmpty) throw const InUseException();
    }
    await (_db.delete(_db.catalogItems)..where((t) => t.id.equals(id))).go();
  });

  /// Deletes custom value [id], moving its links (coffees, ratings) to
  /// [withId] (another value of the same kind) or, when null, dropping them.
  /// Bumps `updatedAt` of every affected coffee and rating.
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
    final now = _now().toUtc();
    for (final l in _links) {
      final owners = await l.ownersOf(_db, id);
      if (withId != null) await l.link(_db, owners, withId);
      await l.unlink(_db, id);
      await l.touch(_db, owners, now);
    }
    await (_db.delete(_db.catalogItems)..where((t) => t.id.equals(id))).go();
  });
}

/// One table linking an owner row (coffee, rating) to catalog items.
class _LinkTable {
  const _LinkTable({
    required this.which,
    required this.table,
    required this.owner,
    required this.item,
    required this.parent,
    required this.parentKey,
    required this.parentUpdatedAt,
    this.via,
    this.viaOwner,
    this.viaTarget,
    this.target,
    this.targetKey,
  });

  /// Which link this is.
  final CatalogLink which;

  /// The link table.
  final TableInfo<Table, dynamic> table;

  /// Its column pointing at the owner row.
  final GeneratedColumn<String> owner;

  /// Its column pointing at the catalog item.
  final GeneratedColumn<String> item;

  /// The owner table.
  final TableInfo<Table, dynamic> parent;

  /// The owner column that [owner] references.
  final GeneratedColumn<String> parentKey;

  /// The owner's `updatedAt` column.
  final GeneratedColumn<DateTime> parentUpdatedAt;

  /// For a link of a link (origin items): the table the owner belongs to, its
  /// key, the column pointing at the row to bump, and that row's table and key
  /// (the coffee). All null for a direct link.
  final TableInfo<Table, dynamic>? via;

  /// The key of [via] that [owner] references.
  final GeneratedColumn<String>? viaOwner;

  /// The column of [via] that points at the row to bump.
  final GeneratedColumn<String>? viaTarget;

  /// The table whose `updatedAt` a change bumps (the coffee).
  final TableInfo<Table, dynamic>? target;

  /// The key of [target].
  final GeneratedColumn<String>? targetKey;

  /// SQL listing `owner_id` (the coffee or brew) and `item_id` of every link.
  String get ownerItemsSql {
    final v = via;
    if (v == null) {
      return 'SELECT ${owner.name} AS owner_id, ${item.name} AS item_id '
          'FROM ${table.actualTableName}';
    }
    return 'SELECT v.${viaTarget!.name} AS owner_id, '
        't.${item.name} AS item_id FROM ${table.actualTableName} t '
        'JOIN ${v.actualTableName} v ON v.${viaOwner!.name} = '
        't.${owner.name}';
  }

  /// Keys of the owners linked to [itemId].
  Future<List<String>> ownersOf(AppDatabase db, String itemId) async {
    final rows =
        await (db.selectOnly(table)
              ..addColumns([owner])
              ..where(item.equals(itemId)))
            .get();
    return [for (final r in rows) r.read(owner)!];
  }

  /// Links [owners] to [itemId], ignoring existing links.
  Future<void> link(AppDatabase db, List<String> owners, String itemId) async {
    for (final o in owners) {
      await db.customUpdate(
        'INSERT OR IGNORE INTO ${table.actualTableName} '
        '(${owner.name}, ${item.name}) VALUES (?, ?)',
        variables: [Variable<String>(o), Variable<String>(itemId)],
        updates: {table},
      );
    }
  }

  /// Removes every link to [itemId].
  Future<void> unlink(AppDatabase db, String itemId) =>
      (db.delete(table)..where((_) => item.equals(itemId))).go();

  /// Sets `updatedAt` of [owners] to [at].
  Future<void> touch(AppDatabase db, List<String> owners, DateTime at) async {
    if (owners.isEmpty) return;
    final marks = List.filled(owners.length, '?').join(', ');
    final t = target;
    final sql = t == null
        ? 'UPDATE ${parent.actualTableName} SET ${parentUpdatedAt.name} = ? '
              'WHERE ${parentKey.name} IN ($marks)'
        : 'UPDATE ${t.actualTableName} SET ${parentUpdatedAt.name} = ? '
              'WHERE ${targetKey!.name} IN (SELECT ${viaTarget!.name} FROM '
              '${via!.actualTableName} WHERE ${viaOwner!.name} IN ($marks))';
    await db.customUpdate(
      sql,
      variables: [
        Variable<DateTime>(at),
        for (final o in owners) Variable<String>(o),
      ],
      updates: {t ?? parent},
    );
  }
}
