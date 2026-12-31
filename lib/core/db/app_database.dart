import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../brew/pour_interval.dart';
import '../brew/recipe_plan.dart';
import '../catalog/catalog_kind.dart';
import '../catalog/catalog_repository.dart';
import '../equipment/brew_field.dart';
import '../equipment/brew_style.dart';
import '../equipment/built_in_method.dart';
import '../equipment/equipment_order.dart';
import '../equipment/methods_repository.dart';
import '../equipment/ordered_item.dart';
import '../equipment/water_params.dart';
import '../sync/sync_ids.dart';
import 'app_database.steps.dart';
import 'built_ins.dart';
import 'legacy_preset_waters.dart';
import 'pour_intervals_converter.dart';
import 'recipe_steps_converter.dart';
import 'tables/brew_lots_table.dart';
import 'tables/brew_methods_table.dart';
import 'tables/brews_table.dart';
import 'tables/catalog_items_table.dart';
import 'tables/coffee_catalog_items_table.dart';
import 'tables/coffee_origin_items_table.dart';
import 'tables/coffee_origins_table.dart';
import 'tables/coffees_table.dart';
import 'tables/grinders_table.dart';
import 'tables/lot_withdrawals_table.dart';
import 'tables/lots_table.dart';
import 'tables/maintenance_items_table.dart';
import 'tables/rating_flavor_tags_table.dart';
import 'tables/ratings_table.dart';
import 'tables/recipes_table.dart';
import 'tables/settings_table.dart';
import 'tables/sync_records_table.dart';
import 'tables/sync_sources_table.dart';
import 'tables/waters_table.dart';

part 'app_database.g.dart';
part 'app_database_step_data.dart';

/// The app's drift database (ADR-0002, ADR-0007).
@DriftDatabase(
  tables: [
    SettingsTable,
    CatalogItems,
    Coffees,
    CoffeeOrigins,
    CoffeeOriginItems,
    CoffeeCatalogItems,
    Lots,
    LotWithdrawals,
    Brews,
    BrewLots,
    Grinders,
    MaintenanceItems,
    BrewMethods,
    Recipes,
    Ratings,
    RatingFlavorTags,
    Waters,
    SyncSources,
    SyncRecords,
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

  /// The schema version of this build; also the export `schemaVersion`.
  static const int latestSchemaVersion = 24;

  @override
  int get schemaVersion => latestSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    // Creation and the whole upgrade each run in one transaction: drift does
    // not make them atomic, so an interrupted one would leave its indexes or
    // columns behind and fail on every later launch.
    onCreate: (m) => transaction(() async {
      await m.createAll();
      await seedDefaultSource();
    }),
    onUpgrade: (m, from, to) => transaction(() => _upgradeSteps(m, from, to)),
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await seedBuiltIns();
    },
  );

  /// Every schema step, oldest first; run by [migration] in a transaction.
  late final OnUpgrade _upgradeSteps = stepByStep(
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
    from3To4: (m, schema) async {
      // No brew exists before M4 except in tests; the transformer only
      // keeps the rebuild from failing on a stray row.
      await m.alterTable(
        TableMigration(
          schema.brews,
          columnTransformer: {
            schema.brews.methodId: Constant<String>(builtInId('method', 'v60')),
          },
          newColumns: [
            schema.brews.recipeId,
            schema.brews.waterGrams,
            schema.brews.beverageGrams,
            schema.brews.waterTempC,
            schema.brews.grinderId,
            schema.brews.grindSetting,
            schema.brews.totalTimeMs,
            schema.brews.bloomEndMs,
            schema.brews.pourMarksMs,
            schema.brews.notes,
          ],
        ),
      );
      await m.create(schema.brewsMethod);
      await m.create(schema.brewsRecipe);
      await m.create(schema.brewsGrinder);
    },
    from4To5: (m, schema) async {
      await m.create(schema.ratings);
      await m.create(schema.ratingFlavorTags);
      await m.create(schema.ratingFlavorTagsItem);
    },
    from5To6: (m, schema) async {
      await m.addColumn(schema.coffees, schema.coffees.photoPath);
    },
    from6To7: (m, schema) async {
      await m.create(schema.brewsBrewedAt);
    },
    from7To8: (m, schema) async {
      await m.addColumn(schema.grinders, schema.grinders.clickMin);
      await m.addColumn(schema.grinders, schema.grinders.clickMax);
      await m.addColumn(schema.grinders, schema.grinders.clickStep);
      await m.addColumn(schema.grinders, schema.grinders.rpmMin);
      await m.addColumn(schema.grinders, schema.grinders.rpmMax);
      await m.addColumn(schema.brews, schema.brews.grindClicks);
      await m.addColumn(schema.brews, schema.brews.grindRpm);
      await m.addColumn(schema.recipes, schema.recipes.grindClicks);
      await m.addColumn(schema.recipes, schema.recipes.grindRpm);
    },
    from8To9: (m, schema) async {
      await m.addColumn(schema.brewMethods, schema.brewMethods.sortOrder);
      await m.addColumn(schema.grinders, schema.grinders.sortOrder);
      await _seedSortOrders();
    },
    from9To10: (m, schema) async {
      await m.create(schema.waters);
      await m.addColumn(schema.brews, schema.brews.waterId);
      await m.create(schema.brewsWater);
    },
    from10To11: (m, schema) async {
      await m.addColumn(schema.waters, schema.waters.conductivityUsCm);
      await _seedLegacyPresets();
    },
    from11To12: (m, schema) async {
      await m.addColumn(schema.coffees, schema.coffees.altitudeMinM);
      await m.addColumn(schema.coffees, schema.coffees.altitudeMaxM);
    },
    from12To13: (m, schema) async {
      // Pour marks become intervals with an unknown end; the bloom pour end
      // is unknown (ADR-0044). The rebuild drops `pour_marks_ms`.
      await m.alterTable(
        TableMigration(
          schema.brews,
          columnTransformer: {
            schema.brews.pours: const CustomExpression<String>(
              pourMarksToIntervalsSql,
            ),
          },
          newColumns: [schema.brews.bloomPourEndMs, schema.brews.pours],
        ),
      );
    },
    from13To14: (m, schema) async {
      await m.create(schema.syncSources);
      await m.create(schema.syncRecords);
      await m.create(schema.syncRecordsSource);
      await seedDefaultSource();
      await _dropUntouchedLegacyPresets();
    },
    from14To15: (m, schema) async {
      await m.addColumn(schema.syncSources, schema.syncSources.removed);
    },
    from15To16: (m, schema) async {
      // Pour grams ride inside `brews.pours` (no rewrite: a missing key is
      // none); the bloom water and the recipe plan are new columns.
      await m.addColumn(schema.brews, schema.brews.bloomPourGrams);
      await m.addColumn(schema.recipes, schema.recipes.bloomPourGrams);
      await m.addColumn(schema.recipes, schema.recipes.pourGrams);
      await _addYieldToBuiltIns();
    },
    from16To17: (m, schema) async {
      // One ordered step list replaces the two plan columns (ADR-0049).
      await m.addColumn(schema.recipes, schema.recipes.steps);
      await _recipePlansToSteps();
      await _upgradeRecipeBaselines();
      await m.dropColumn(schema.recipes, 'bloom_pour_grams');
      await m.dropColumn(schema.recipes, 'pour_grams');
    },
    from17To18: (m, schema) async {
      // The generated label's colour (ADR-0052); null = Automatic.
      await m.addColumn(schema.coffees, schema.coffees.labelColor);
    },
    from18To19: (m, schema) async {
      // Grams removed without a brew (ADR-0054).
      await m.create(schema.lotWithdrawals);
      await m.create(schema.lotWithdrawalsLot);
    },
    from19To20: (m, schema) async {
      // The day a bag was opened; null = its first brew's day (ADR-0055).
      await m.addColumn(schema.lots, schema.lots.openedDate);
    },
    from20To21: (m, schema) async {
      // R19 (ADR-0057, ADR-0058): TDS, favourite coffee, grinder burrs,
      // maintenance reminders.
      await m.addColumn(schema.brews, schema.brews.tdsPercent);
      await m.addColumn(schema.coffees, schema.coffees.favorite);
      await m.addColumn(schema.grinders, schema.grinders.burrType);
      await m.addColumn(schema.grinders, schema.grinders.burrSizeMm);
      await m.create(schema.maintenanceItems);
      await m.create(schema.maintenanceItemsGrinder);
    },
    from21To22: (m, schema) async {
      // R20 (ADR-0059): a brew's bags move to brew_lots; brews.lot_id goes.
      await m.create(schema.brewLots);
      await m.create(schema.brewLotsLot);
      await m.database.customStatement(
        'INSERT INTO brew_lots (brew_id, lot_id, grams, position) '
        'SELECT id, lot_id, dose_grams, 0 FROM brews '
        'WHERE lot_id IS NOT NULL',
      );
      // alterTable re-creates the table's old indexes from sqlite_master:
      // brews_lot would point at a dropped column, so it goes first.
      await m.database.customStatement('DROP INDEX IF EXISTS brews_lot');
      await m.alterTable(TableMigration(schema.brews)); // drops lot_id

      // R20 part 2 (ADR-0060): coffee origins. Deterministic ids, nothing
      // guessed (no species).
      await m.create(schema.coffeeOrigins);
      await m.create(schema.coffeeOriginsCoffee);
      await m.create(schema.coffeeOriginItems);
      await m.create(schema.coffeeOriginItemsItem);
      const moved = "('origin', 'process', 'variety')";
      await m.database.customStatement(
        'INSERT INTO coffee_origins (id, coffee_id, position, percent, '
        'region, altitude_min_m, altitude_max_m) '
        "SELECT c.id || ':origin', c.id, 0, NULL, c.region, "
        'c.altitude_min_m, c.altitude_max_m FROM coffees c '
        'WHERE c.region IS NOT NULL OR c.altitude_min_m IS NOT NULL OR '
        'c.altitude_max_m IS NOT NULL OR '
        'EXISTS (SELECT 1 FROM coffee_catalog_items x JOIN catalog_items i '
        'ON i.id = x.item_id WHERE x.coffee_id = c.id AND i.kind IN $moved)',
      );
      await m.database.customStatement(
        'INSERT INTO coffee_origin_items (origin_id, item_id) '
        "SELECT x.coffee_id || ':origin', x.item_id "
        'FROM coffee_catalog_items x JOIN catalog_items i '
        'ON i.id = x.item_id WHERE i.kind IN $moved',
      );
      await m.database.customStatement(
        'DELETE FROM coffee_catalog_items WHERE item_id IN '
        '(SELECT id FROM catalog_items WHERE kind IN $moved)',
      );
      // coffees has no index on the dropped columns.
      await m.alterTable(TableMigration(schema.coffees));
    },
    from22To23: (m, schema) async {
      // R22 (ADR-0061): the method's suggestion family and a brew's quick
      // taste. Built-in styles come from BuiltInMethod.style; updatedAt
      // stays (the user could not have set a new column).
      await m.addColumn(schema.brewMethods, schema.brewMethods.brewStyle);
      await m.addColumn(schema.brews, schema.brews.quickTaste);
      for (final style in BrewStyle.values) {
        final keys = [
          for (final b in BuiltInMethod.values)
            if (b.style == style) "'${b.name}'",
        ];
        if (keys.isEmpty) continue;
        await m.database.customStatement(
          "UPDATE brew_methods SET brew_style = '${style.name}' "
          'WHERE built_in_key IN (${keys.join(', ')})',
        );
      }
    },
    from23To24: (m, schema) async {
      // R24 (ADR-0063): click calibration (null: only ready-made grinders
      // have it) and the reversed dial (off).
      await m.addColumn(schema.grinders, schema.grinders.clickMicrons);
      await m.addColumn(schema.grinders, schema.grinders.clicksPerNumber);
      await m.addColumn(schema.grinders, schema.grinders.clicksPerTurn);
      await m.addColumn(schema.grinders, schema.grinders.dialReversed);
    },
  );

  /// v12 → v13: the SQL turning a comma list of pour marks (`pour_marks_ms`)
  /// into the JSON of [PourIntervalsConverter] with unknown ends.
  static const String pourMarksToIntervalsSql =
      "CASE WHEN pour_marks_ms IS NULL OR pour_marks_ms = '' THEN '[]' "
      "ELSE '[{\"startMs\":' || REPLACE(pour_marks_ms, ',', "
      "',\"endMs\":null},{\"startMs\":') || ',\"endMs\":null}]' END";

  /// Adds the missing built-in catalog values and brew methods (every open,
  /// and after a replace import).
  Future<void> seedBuiltIns() async {
    await CatalogRepository(this).seedBuiltIns();
    await MethodsRepository(this).seedBuiltIns();
  }

  /// Seeds an empty database as a new install has it: the built-ins (their
  /// sort orders included) and the default sync source; no preset data
  /// (ADR-0043). The local reset runs it after deleting every row (ADR-0041).
  Future<void> seedFreshInstall() async {
    await seedBuiltIns();
    await seedDefaultSource();
  }

  /// Adds the default sync source unless a row with its id exists
  /// (ADR-0043). Runs on create, in the v13 → v14 step, on a local reset and
  /// after a replace import of a pre-v14 file; never in `beforeOpen` (a
  /// source the user removed must stay removed). Raw SQL with the v14 column
  /// list, so a later schema's generated table never leaks into the step.
  Future<void> seedDefaultSource() async {
    final stamp = Variable<DateTime>(builtInTimestamp);
    await customUpdate(
      'INSERT INTO sync_sources (id, created_at, updated_at, name, base_url, '
      'enabled, last_synced_at) VALUES (?, ?, ?, ?, ?, 1, NULL) '
      'ON CONFLICT(id) DO NOTHING',
      variables: [
        Variable.withString(defaultSourceId),
        stamp,
        stamp,
        Variable.withString(defaultSourceName),
        Variable.withString(defaultSourceUrl),
      ],
      updates: {syncSources},
      updateKind: UpdateKind.insert,
    );
  }

  /// The built-in methods whose default before v16 had no yield; v15 → v16
  /// gives them `beverage` (ADR-0047). Frozen: never follow later defaults.
  static const List<String> builtInsWithoutYieldV15 = [
    'v60',
    'chemex',
    'aeropress',
    'frenchPress',
    'moka',
    'siphon',
    'hoop',
    'coldBrew',
  ];
}
