import 'package:drift/drift.dart';

import '../brew/recipe_plan.dart';
import '../catalog/catalog_kind.dart';
import '../db/app_database.dart';
import '../equipment/brew_field.dart';
import '../equipment/method_icon.dart';
import 'export_serializer.dart';
import 'row_checks.dart';

part 'export_table.dart';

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
