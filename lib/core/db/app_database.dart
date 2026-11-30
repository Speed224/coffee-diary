import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../catalog/catalog_kind.dart';
import '../catalog/catalog_repository.dart';
import '../equipment/brew_field.dart';
import '../equipment/methods_repository.dart';
import 'app_database.steps.dart';
import 'tables/brew_methods_table.dart';
import 'tables/brews_table.dart';
import 'tables/catalog_items_table.dart';
import 'tables/coffee_catalog_items_table.dart';
import 'tables/coffees_table.dart';
import 'tables/grinders_table.dart';
import 'tables/lots_table.dart';
import 'tables/recipes_table.dart';
import 'tables/settings_table.dart';

part 'app_database.g.dart';

/// The app's drift database (ADR-0002, ADR-0007).
@DriftDatabase(
  tables: [
    SettingsTable,
    CatalogItems,
    Coffees,
    CoffeeCatalogItems,
    Lots,
    Brews,
    Grinders,
    BrewMethods,
    Recipes,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Creates a database on the given executor.
  AppDatabase(super.executor);

  /// Opens the on-device database file.
  factory AppDatabase.open() =>
      AppDatabase(driftDatabase(name: 'coffee_diary'));

  /// Opens a throwaway in-memory database (tests).
  factory AppDatabase.inMemory() => AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: stepByStep(
      from1To2: (m, schema) async {
        await m.create(schema.catalogItems);
        await m.create(schema.coffees);
        await m.create(schema.coffeeCatalogItems);
        await m.create(schema.lots);
        await m.create(schema.brews);
        await m.create(schema.coffeeCatalogItemsItem);
        await m.create(schema.lotsCoffee);
        await m.create(schema.brewsLot);
      },
      from2To3: (m, schema) async {
        await m.create(schema.grinders);
        await m.create(schema.brewMethods);
        await m.create(schema.recipes);
        await m.create(schema.recipesMethod);
        await m.create(schema.recipesGrinder);
      },
    ),
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await CatalogRepository(this).seedBuiltIns();
      await MethodsRepository(this).seedBuiltIns();
    },
  );
}
