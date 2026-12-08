import 'package:drift/drift.dart';

import '../brew/recipe_plan.dart';
import '../catalog/catalog_kind.dart';
import '../db/app_database.dart';
import '../equipment/brew_field.dart';
import '../equipment/method_icon.dart';
import 'export_serializer.dart';
import 'row_checks.dart';

/// The JSON key of a column: its SQL name in camelCase (the drift getter).
String jsonName(String sqlName) => sqlName.replaceAllMapped(
  RegExp(r'_([a-z0-9])'),
  (m) => m.group(1)!.toUpperCase(),
);

/// A link table's parent: rows follow the parent in merge (ADR-0020).
class ExportLink {
  /// Creates a link description.
  const ExportLink({
    required this.parentKey,
    required this.parentColumn,
    this.itemColumn = 'itemId',
    this.onlyKinds,
  });

  /// The `ExportTable.key` of the parent table.
  final String parentKey;

  /// The link column (JSON key) that points at the parent's primary key.
  final String parentColumn;

  /// The link column (JSON key) that points at a catalog item or a bag; null
  /// when the table links to no item (a coffee's origins).
  final String? itemColumn;

  /// When set, every linked catalog item must be of one of these kinds.
  final Set<CatalogKind>? onlyKinds;
}

/// One exported table (ADR-0010, ADR-0020). List order is import order
/// (parents first); this is the only per-table list in export, import, merge
/// and their tests.
class ExportTable<R extends DataClass> {
  /// Creates a registry entry.
  const ExportTable({
    required this.key,
    required this.table,
    required this.fromJson,
    this.link,
    this.check,
    this.columnNormalizers = const {},
  });

  /// The JSON array name.
  final String key;

  /// The drift table on [db].
  final TableInfo<Table, R> Function(AppDatabase db) table;

  /// Decodes one normalized row (`R.fromJson(json, serializer: ...)`).
  final R Function(Map<String, dynamic> json) fromJson;

  /// Set for link tables only.
  final ExportLink? link;

  /// The domain rules of one row; throws [ArgumentError] or [RangeError].
  final void Function(R row)? check;

  /// Per column (JSON key): the value as the app would store it, applied to
  /// the raw JSON value before decoding.
  final Map<String, Object? Function(Object? value)> columnNormalizers;

  /// Applies [check] to [row] (a no-op when the table has none).
  void checkRow(DataClass row) => check?.call(row as R);

  /// The primary key columns of the table, in declaration order.
  List<GeneratedColumn<Object>> primaryKey(AppDatabase db) =>
      table(db).$primaryKey.cast<GeneratedColumn<Object>>().toList();

  /// The JSON keys of the primary key columns.
  List<String> keyNames(AppDatabase db) => [
    for (final c in primaryKey(db)) jsonName(c.name),
  ];

  /// The JSON of [row], as exported.
  Map<String, Object?> rowJson(DataClass row) =>
      row.toJson(serializer: exportSerializer);

  /// A string that identifies a row by its primary key.
  String keyOfJson(AppDatabase db, Map<String, Object?> json) =>
      [for (final name in keyNames(db)) '${json[name]}'].join('|');

  /// A string that identifies [row] by its primary key.
  String keyOf(AppDatabase db, DataClass row) => keyOfJson(db, rowJson(row));

  /// Rows ordered by primary key, from [offset] on, at most [limit].
  Future<List<R>> page(AppDatabase db, int offset, int limit) {
    final t = table(db);
    return (db.select(t)
          ..orderBy([
            for (final c in primaryKey(db)) (_) => OrderingTerm.asc(c),
          ])
          ..limit(limit, offset: offset))
        .get();
  }

  /// Inserts [rows]; a primary key that exists fails.
  Future<void> insertAll(AppDatabase db, Iterable<DataClass> rows) => db.batch(
    (b) => b.insertAll(table(db), [for (final r in rows) r as Insertable<R>]),
  );

  /// Updates the row with [row]'s primary key in place, or inserts it
  /// (`INSERT ... ON CONFLICT DO UPDATE`, never replace: replace would delete
  /// the row and cascade to its children). Entity tables only.
  Future<void> upsert(AppDatabase db, DataClass row) =>
      db.into(table(db)).insertOnConflictUpdate(row as Insertable<R>);

  /// Deletes every row.
  Future<int> deleteAll(AppDatabase db) => db.delete(table(db)).go();

  /// Deletes the rows whose column [jsonColumn] is one of [values].
  Future<void> deleteWhere(
    AppDatabase db,
    String jsonColumn,
    Iterable<String> values,
  ) async {
    final t = table(db);
    final column = t.$columns.firstWhere(
      (c) => jsonName(c.name) == jsonColumn,
    ) as GeneratedColumn<String>;
    final list = values.toList();
    for (var i = 0; i < list.length; i += 500) {
      final chunk = list.sublist(
        i,
        i + 500 > list.length ? list.length : i + 500,
      );
      await (db.delete(t)..where((_) => column.isIn(chunk))).go();
    }
  }

  /// The primary key to `updatedAt` of every row on the device. Entity
  /// tables only.
  Future<Map<String, DateTime>> deviceStamps(AppDatabase db) async {
    final t = table(db);
    final id = primaryKey(db).single as GeneratedColumn<String>;
    final updated = t.$columns.firstWhere(
      (c) => c.name == 'updated_at',
    ) as GeneratedColumn<DateTime>;
    final rows = await (db.selectOnly(t)..addColumns([id, updated])).get();
    return {for (final r in rows) r.read(id)!: r.read(updated)!};
  }
}

/// A column that holds a relative photo path (ADR-0022). Export, import and
/// the photo janitor all find photo columns through [photoColumns] only.
class PhotoColumn {
  /// Creates the description.
  const PhotoColumn({required this.tableKey, required this.jsonKey});

  /// The `ExportTable.key`.
  final String tableKey;

  /// The JSON key of the column.
  final String jsonKey;

  /// The registry entry of the table.
  ExportTable get table => exportTableOf(tableKey);

  /// The drift column on [db].
  GeneratedColumn<String> column(AppDatabase db) =>
      table.table(db).$columns.firstWhere((c) => jsonName(c.name) == jsonKey)
          as GeneratedColumn<String>;
}

/// Columns that hold photo paths. A test fails when a drift column named
/// `photo_path` is missing here.
const List<PhotoColumn> photoColumns = [
  PhotoColumn(tableKey: 'coffees', jsonKey: 'photoPath'),
];

/// The photo columns of [table].
Iterable<PhotoColumn> photoColumnsOf(ExportTable table) =>
    photoColumns.where((c) => c.tableKey == table.key);

/// The non-null photo paths of [rows] of [table].
Set<String> photoPathsOf(ExportTable table, Iterable<DataClass> rows) => {
  for (final column in photoColumnsOf(table))
    for (final row in rows)
      if (table.rowJson(row)[column.jsonKey] case final String path) path,
};

/// Adds the fields every method has (the dose) to a method's field list; the
/// app never stores a method without them.
Object? _withAlwaysOn(Object? value) => value is List
    ? [
        ...value,
        for (final f in BrewField.alwaysOnFields)
          if (!value.contains(f.name)) f.name,
      ]
    : value;

/// An empty list is no list: a recipe's `steps: []` is stored as null,
/// as the repository does (ADR-0049); used by import and sync.
Object? _emptyToNull(Object? value) =>
    value is List && value.isEmpty ? null : value;

/// A recipe's `steps` as the app would store them (ADR-0049): empty is null
/// and a guided plan comes back sorted by time, as `checkRecipePlan` returns
/// it. A list that does not pass the check is kept as it is; the row check
/// then refuses it.
Object? _storedSteps(Object? value) {
  final steps = _emptyToNull(value);
  if (steps is! List) return steps;
  try {
    final plan = checkRecipePlan(
      RecipePlan([for (final s in steps) RecipeStep.fromJson(s)]),
    );
    return [for (final s in plan.steps) s.toJson()];
  } on FormatException {
    return steps;
  } on ArgumentError {
    return steps;
  }
}

/// A removal's `reason` as the repository stores it (ADR-0054): trimmed,
/// blank is null. A value that is not text is kept for the row check.
Object? _storedReason(Object? value) {
  if (value is! String) return value;
  final text = value.trim();
  return text.isEmpty ? null : text;
}

/// A text column as the repository stores it: trimmed. A value that is not
/// text is kept for the row check.
Object? _trimmed(Object? value) => value is String ? value.trim() : value;

/// A text column as the repository stores it: trimmed, blank is null. A value
/// that is not text is kept for the row check.
Object? _trimmedOrNull(Object? value) {
  if (value is! String) return value;
  final text = value.trim();
  return text.isEmpty ? null : text;
}

/// Every exported table, parents first.
final List<ExportTable> exportTables = [
  ExportTable<CatalogItem>(
    key: 'catalogItems',
    table: (db) => db.catalogItems,
    fromJson: (j) => CatalogItem.fromJson(j, serializer: exportSerializer),
    check: checkCatalogItem,
  ),
  ExportTable<Coffee>(
    key: 'coffees',
    table: (db) => db.coffees,
    fromJson: (j) => Coffee.fromJson(j, serializer: exportSerializer),
    check: checkCoffee,
  ),
  ExportTable<CoffeeOrigin>(
    key: 'coffeeOrigins',
    table: (db) => db.coffeeOrigins,
    fromJson: (j) => CoffeeOrigin.fromJson(j, serializer: exportSerializer),
    check: checkCoffeeOriginRow,
    link: const ExportLink(
      parentKey: 'coffees',
      parentColumn: 'coffeeId',
      itemColumn: null,
    ),
    columnNormalizers: {'region': _trimmedOrNull},
  ),
  ExportTable<CoffeeOriginItem>(
    key: 'coffeeOriginItems',
    table: (db) => db.coffeeOriginItems,
    fromJson: (j) => CoffeeOriginItem.fromJson(j, serializer: exportSerializer),
    link: const ExportLink(
      parentKey: 'coffeeOrigins',
      parentColumn: 'originId',
      onlyKinds: {
        CatalogKind.species,
        CatalogKind.origin,
        CatalogKind.process,
        CatalogKind.variety,
      },
    ),
  ),
  ExportTable<CoffeeCatalogItem>(
    key: 'coffeeCatalogItems',
    table: (db) => db.coffeeCatalogItems,
    fromJson: (j) =>
        CoffeeCatalogItem.fromJson(j, serializer: exportSerializer),
    link: ExportLink(
      parentKey: 'coffees',
      parentColumn: 'coffeeId',
      onlyKinds: {
        for (final k in CatalogKind.values)
          if (!k.perOrigin) k,
      },
    ),
  ),
  ExportTable<Lot>(
    key: 'lots',
    table: (db) => db.lots,
    fromJson: (j) => Lot.fromJson(j, serializer: exportSerializer),
    check: checkLot,
  ),
  ExportTable<LotWithdrawal>(
    key: 'lotWithdrawals',
    table: (db) => db.lotWithdrawals,
    fromJson: (j) => LotWithdrawal.fromJson(j, serializer: exportSerializer),
    check: checkLotWithdrawal,
    columnNormalizers: {'reason': _storedReason},
  ),
  ExportTable<Grinder>(
    key: 'grinders',
    table: (db) => db.grinders,
    fromJson: (j) => Grinder.fromJson(j, serializer: exportSerializer),
    check: checkGrinder,
  ),
  ExportTable<MaintenanceItem>(
    key: 'maintenanceItems',
    table: (db) => db.maintenanceItems,
    fromJson: (j) => MaintenanceItem.fromJson(j, serializer: exportSerializer),
    check: checkMaintenanceItemRow,
    columnNormalizers: {'name': _trimmed},
  ),
  ExportTable<Water>(
    key: 'waters',
    table: (db) => db.waters,
    fromJson: (j) => Water.fromJson(j, serializer: exportSerializer),
    check: checkWater,
  ),
  ExportTable<BrewMethod>(
    key: 'brewMethods',
    table: (db) => db.brewMethods,
    fromJson: (j) => BrewMethod.fromJson(j, serializer: exportSerializer),
    check: checkBrewMethod,
    columnNormalizers: {'fields': _withAlwaysOn, 'icon': normalizeMethodIcon},
  ),
  ExportTable<Recipe>(
    key: 'recipes',
    table: (db) => db.recipes,
    fromJson: (j) => Recipe.fromJson(j, serializer: exportSerializer),
    check: checkRecipe,
    columnNormalizers: {'steps': _storedSteps},
  ),
  ExportTable<Brew>(
    key: 'brews',
    table: (db) => db.brews,
    fromJson: (j) => Brew.fromJson(j, serializer: exportSerializer),
    check: checkBrew,
  ),
  ExportTable<BrewLot>(
    key: 'brewLots',
    table: (db) => db.brewLots,
    fromJson: (j) => BrewLot.fromJson(j, serializer: exportSerializer),
    check: checkBrewLotRow,
    link: const ExportLink(
      parentKey: 'brews',
      parentColumn: 'brewId',
      itemColumn: 'lotId',
    ),
  ),
  ExportTable<Rating>(
    key: 'ratings',
    table: (db) => db.ratings,
    fromJson: (j) => Rating.fromJson(j, serializer: exportSerializer),
    check: checkRatingRow,
  ),
  ExportTable<RatingFlavorTag>(
    key: 'ratingFlavorTags',
    table: (db) => db.ratingFlavorTags,
    fromJson: (j) => RatingFlavorTag.fromJson(j, serializer: exportSerializer),
    link: const ExportLink(
      parentKey: 'ratings',
      parentColumn: 'brewId',
      onlyKinds: {CatalogKind.flavor},
    ),
  ),
  ExportTable<SyncSource>(
    key: 'syncSources',
    table: (db) => db.syncSources,
    fromJson: (j) => SyncSource.fromJson(j, serializer: exportSerializer),
    check: checkSyncSource,
  ),
  ExportTable<SyncRecord>(
    key: 'syncRecords',
    table: (db) => db.syncRecords,
    fromJson: (j) => SyncRecord.fromJson(j, serializer: exportSerializer),
    check: checkSyncRecord,
  ),
];

/// Deletes every exported row (children first) and the settings rows: where
/// a replace import and the local reset (ADR-0041) start. Run it in a
/// transaction with `PRAGMA defer_foreign_keys = ON`.
Future<void> deleteAllRows(AppDatabase db) async {
  for (final table in exportTables.reversed) {
    await table.deleteAll(db);
  }
  await db.delete(db.settingsTable).go();
}

/// The registry entry with [key].
ExportTable exportTableOf(String key) =>
    exportTables.firstWhere((t) => t.key == key);

/// Date-only columns (JSON keys) per table key: stored as UTC midnight.
const Map<String, Set<String>> dateOnlyColumns = {
  'lots': {'roastDate', 'purchaseDate', 'openedDate'},
};

/// Foreign keys: table key to column (JSON key) to the parent table key.
/// A test compares it with SQLite's `PRAGMA foreign_key_list`.
const Map<String, Map<String, String>> exportReferences = {
  'coffeeOrigins': {'coffeeId': 'coffees'},
  'coffeeOriginItems': {'originId': 'coffeeOrigins', 'itemId': 'catalogItems'},
  'coffeeCatalogItems': {'coffeeId': 'coffees', 'itemId': 'catalogItems'},
  'lots': {'coffeeId': 'coffees'},
  'lotWithdrawals': {'lotId': 'lots'},
  'maintenanceItems': {'grinderId': 'grinders'},
  'recipes': {'methodId': 'brewMethods', 'grinderId': 'grinders'},
  'brews': {
    'methodId': 'brewMethods',
    'recipeId': 'recipes',
    'grinderId': 'grinders',
    'waterId': 'waters',
  },
  'brewLots': {'brewId': 'brews', 'lotId': 'lots'},
  'ratings': {'brewId': 'brews'},
  'ratingFlavorTags': {'brewId': 'ratings', 'itemId': 'catalogItems'},
  'syncRecords': {'sourceId': 'syncSources'},
};
