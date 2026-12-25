import 'package:coffee_diary/core/brew/pour_interval.dart';
import 'package:coffee_diary/core/brew/recipe_plan.dart';
import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/water_params.dart';
import 'package:coffee_diary/core/sync/sync_ids.dart';
import 'package:drift/drift.dart';

import 'fixtures.dart';

/// Ids of the rows made by [FixturesEverything.everything].
class EverythingIds {
  /// Creates the ids.
  const EverythingIds({
    required this.coffeeFull,
    required this.coffeeBare,
    required this.lotFull,
    required this.lotBare,
    required this.grinderFull,
    required this.grinderBare,
    required this.waterFull,
    required this.waterArchived,
    required this.methodCustom,
    required this.recipeFull,
    required this.recipeBare,
    required this.brewFull,
    required this.brewBare,
    required this.customFlavor,
    required this.customOrigin,
  });

  /// A coffee with every column set and several links.
  final String coffeeFull;

  /// A coffee with only a name.
  final String coffeeBare;

  /// A lot with every column set.
  final String lotFull;

  /// A lot with only the required columns.
  final String lotBare;

  /// A grinder with notes, archived.
  final String grinderFull;

  /// A grinder with only a name.
  final String grinderBare;

  /// A water with every column set (all eleven values).
  final String waterFull;

  /// An archived water with only a name.
  final String waterArchived;

  /// A custom, archived method with every field.
  final String methodCustom;

  /// A recipe with every column set.
  final String recipeFull;

  /// A recipe with only the dose.
  final String recipeBare;

  /// A brew with every column set and timing.
  final String brewFull;

  /// A bag-less brew with only the dose.
  final String brewBare;

  /// A custom flavor value.
  final String customFlavor;

  /// A custom origin value.
  final String customOrigin;
}

/// A database with every table filled (T1 `Fixtures.everything()`).
extension FixturesEverything on Fixtures {
  /// Fills every table: every column set at least once and null at least
  /// once, built-in and custom rows, archived flags, a full timing, a rating with
  /// tags and one without. Times are whole seconds (they could carry milliseconds; the export keeps them).
  Future<EverythingIds> everything() async {
    final t1 = DateTime.utc(2026, 3, 1, 8, 30, 15);
    final t2 = DateTime.utc(2026, 3, 2, 9, 45, 30);
    final t3 = DateTime.utc(2026, 3, 3, 18, 5);

    Future<String> customItem(String id, CatalogKind kind, String label) async {
      await db
          .into(db.catalogItems)
          .insert(
            CatalogItemsCompanion.insert(
              id: id,
              kind: kind,
              label: Value(label),
              createdAt: t1,
              updatedAt: t2,
            ),
          );
      return id;
    }

    final customOrigin = await customItem(
      'item-origin-kivu',
      CatalogKind.origin,
      'Kivu, "high" altitude',
    );
    final customFlavor = await customItem(
      'item-flavor-toffee',
      CatalogKind.flavor,
      'Toffee',
    );
    final customVariety = await customItem(
      'item-variety-local',
      CatalogKind.variety,
      'Local',
    );

    await db
        .into(db.coffees)
        .insert(
          CoffeesCompanion.insert(
            id: 'coffee-full',
            name: 'Kivu Washed',
            roaster: const Value('Tostatura Uno'),
            farm: const Value('Co-op'),
            notes: const Value('Sweet\nand clean'),
            labelColor: const Value('terracotta'),
            favorite: const Value(true),
            createdAt: t1,
            updatedAt: t2,
          ),
        );
    await origin(
      'coffee-full',
      region: 'South Kivu',
      altitudeMinM: 1800,
      altitudeMaxM: 2100,
    );
    final coffeeBare = await coffee(name: 'Plain', createdAt: t1);
    for (final itemId in [
      customOrigin,
      CatalogRepository.builtInId(CatalogKind.process, 'washed'),
      CatalogRepository.builtInId(CatalogKind.roastLevel, 'light'),
      CatalogRepository.builtInId(CatalogKind.variety, 'gesha'),
      customVariety,
      CatalogRepository.builtInId(CatalogKind.flavor, 'berry'),
    ]) {
      await link('coffee-full', itemId);
    }

    await db
        .into(db.lots)
        .insert(
          LotsCompanion.insert(
            id: 'lot-full',
            coffeeId: 'coffee-full',
            weightGrams: 250,
            roastDate: Value(DateTime.utc(2026, 2, 20)),
            purchaseDate: Value(DateTime.utc(2026, 2, 25)),
            openedDate: Value(DateTime.utc(2026, 2, 28)),
            price: const Value(14.5),
            lowStockThresholdGrams: const Value(0),
            archived: const Value(true),
            notes: const Value('Gift'),
            createdAt: t1,
            updatedAt: t3,
          ),
        );
    final lotBare = await lot(coffeeBare, weight: 1000, createdAt: t1);
    for (final (id, grams, reason) in [
      ('withdrawal-reason', 18.0, ' Regalato '),
      ('withdrawal-bare', 0.5, null),
    ]) {
      await db
          .into(db.lotWithdrawals)
          .insert(
            LotWithdrawalsCompanion.insert(
              id: id,
              lotId: 'lot-full',
              grams: grams,
              removedAt: t2,
              reason: Value(reason?.trim()),
              createdAt: t2,
              updatedAt: t3,
            ),
          );
    }

    await db
        .into(db.grinders)
        .insert(
          GrindersCompanion.insert(
            id: 'grinder-full',
            name: 'Niche Zero',
            notes: const Value('Burrs: 63 mm'),
            clickMin: const Value(0),
            clickMax: const Value(40),
            clickStep: const Value(1),
            clickMicrons: const Value(22.5),
            clicksPerNumber: const Value(5),
            clicksPerTurn: const Value(20),
            dialReversed: const Value(true),
            rpmMin: const Value(400),
            rpmMax: const Value(1200),
            burrType: const Value('flat'),
            burrSizeMm: const Value(63),
            archived: const Value(true),
            createdAt: t1,
            updatedAt: t2,
          ),
        );
    final grinderBare = await grinder(name: 'Hand mill');
    // Maintenance (ADR-0057): a kg item on the full grinder, a days item
    // without a grinder.
    for (final (id, name, grinderId, days, grams) in [
      ('maintenance-kg', 'Clean burrs', 'grinder-full', null, 5000),
      ('maintenance-days', 'Descale', null, 30, null),
    ]) {
      await db
          .into(db.maintenanceItems)
          .insert(
            MaintenanceItemsCompanion.insert(
              id: id,
              name: name,
              grinderId: Value(grinderId),
              intervalDays: Value(days),
              intervalGrams: Value(grams),
              lastDoneAt: t2,
              createdAt: t1,
              updatedAt: t3,
            ),
          );
    }

    await db
        .into(db.waters)
        .insert(
          WatersCompanion.insert(
            id: 'water-full',
            name: 'Aurora',
            brand: const Value('Fonte Aurora'),
            kind: const Value(WaterKind.tap),
            tdsMgL: const Value(158),
            calciumMgL: const Value(39.8),
            magnesiumMgL: const Value(4.6),
            bicarbonateMgL: const Value(128),
            ph: const Value(7.62),
            conductivityUsCm: const Value(231.5),
            sodiumMgL: const Value(3.2),
            potassiumMgL: const Value(0.8),
            chlorideMgL: const Value(4.1),
            sulfateMgL: const Value(18.5),
            nitrateMgL: const Value(5.6),
            notes: const Value('Analysis 2025'),
            sortOrder: const Value(1),
            createdAt: t1,
            updatedAt: t2,
          ),
        );
    final waterArchived = await water(name: 'Old tap', archived: true);

    await db
        .into(db.brewMethods)
        .insert(
          BrewMethodsCompanion.insert(
            id: 'method-custom',
            name: const Value('Kalita'),
            icon: 'drop',
            fields: BrewField.values.toSet(),
            ratioBasis: RatioBasis.beverage,
            archived: const Value(true),
            createdAt: t1,
            updatedAt: t2,
          ),
        );
    // A built-in edited by the user (hidden).
    await (db.update(
      db.brewMethods,
    )..where((m) => m.id.equals('method:moka'))).write(
      BrewMethodsCompanion(archived: const Value(true), updatedAt: Value(t3)),
    );

    await db
        .into(db.recipes)
        .insert(
          RecipesCompanion.insert(
            id: 'recipe-full',
            methodId: 'method:espresso',
            name: 'Morning shot',
            doseGrams: 18.5,
            waterGrams: const Value(40.0),
            beverageGrams: const Value(37.5),
            waterTempC: const Value(93),
            grinderId: const Value('grinder-full'),
            grindSetting: const Value('2.5'),
            grindClicks: const Value(24.5),
            grindRpm: const Value(900),
            notes: const Value('Pre-infuse 5 s'),
            steps: Value(legacyRecipePlan(40.5, [100, 99.5]).steps),
            createdAt: t1,
            updatedAt: t2,
          ),
        );
    // A guided recipe with every kind of step (ADR-0049).
    await recipe(
      'method:v60',
      name: 'Guided',
      dose: 15,
      plan: const RecipePlan([
        RecipeStep(RecipeStepKind.bloom, startMs: 0, endMs: 10000, grams: 45),
        RecipeStep(RecipeStepKind.swirl, startMs: 10000),
        RecipeStep(RecipeStepKind.stir, startMs: 12000),
        RecipeStep(
          RecipeStepKind.pour,
          startMs: 45000,
          endMs: 65000,
          grams: 105,
        ),
        RecipeStep(
          RecipeStepKind.pour,
          startMs: 75000,
          endMs: 95000,
          grams: 100.5,
        ),
        RecipeStep(RecipeStepKind.press, startMs: 100000),
        RecipeStep(RecipeStepKind.invert, startMs: 105000),
        RecipeStep(RecipeStepKind.steep, startMs: 110000),
        RecipeStep(RecipeStepKind.note, startMs: 120000, text: 'Enjoy'),
        RecipeStep(RecipeStepKind.drawdownEnd, startMs: 180000),
      ]),
    );
    final recipeBare = await recipe('method:v60', name: 'Plain', dose: 15);

    await db
        .into(db.brews)
        .insert(
          BrewsCompanion.insert(
            id: 'brew-full',
            methodId: 'method:v60',
            recipeId: const Value(null),
            doseGrams: 15.5,
            waterGrams: const Value(250.0),
            beverageGrams: const Value(240.5),
            tdsPercent: const Value(1.38),
            waterTempC: const Value(94),
            grinderId: const Value('grinder-full'),
            grindSetting: const Value('14'),
            grindClicks: const Value(22.5),
            grindRpm: const Value(800),
            waterId: const Value('water-full'),
            totalTimeMs: const Value(185000),
            bloomPourEndMs: const Value(10000),
            bloomEndMs: const Value(40000),
            bloomPourGrams: const Value(40.5),
            pours: const Value([
              PourInterval(40000, 65000, 70),
              PourInterval(70000, 100000, 69.5),
              PourInterval(110000, 140000),
            ]),
            notes: const Value('Bright, a bit "tea-like"'),
            brewedAt: t2,
            createdAt: t2,
            updatedAt: t3,
          ),
        );
    await db
        .into(db.brewLots)
        .insert(
          BrewLotsCompanion.insert(
            brewId: 'brew-full',
            lotId: 'lot-full',
            grams: 15.5,
            position: 0,
          ),
        );
    final brewBare = await brew(null, 18, brewedAt: t3, createdAt: t3);
    await db
        .into(db.brews)
        .insert(
          BrewsCompanion.insert(
            id: 'brew-recipe',
            methodId: 'method:espresso',
            recipeId: const Value('recipe-full'),
            doseGrams: 18.5,
            beverageGrams: const Value(37.0),
            brewedAt: t1,
            createdAt: t1,
            updatedAt: t1,
          ),
        );
    // A blend of two bags (R20): 10.5 + 8 = the dose.
    for (final (i, part) in [('lot-full', 10.5), (lotBare, 8.0)].indexed) {
      await db
          .into(db.brewLots)
          .insert(
            BrewLotsCompanion.insert(
              brewId: 'brew-recipe',
              lotId: part.$1,
              grams: part.$2,
              position: i,
            ),
          );
    }

    await db
        .into(db.ratings)
        .insert(
          RatingsCompanion.insert(
            brewId: 'brew-full',
            overall: 9,
            aroma: const Value(8),
            acidity: const Value(9),
            body: const Value(6),
            sweetness: const Value(7),
            aftertaste: const Value(10),
            notes: const Value('Lovely'),
            createdAt: t3,
            updatedAt: t3,
          ),
        );
    for (final itemId in [
      customFlavor,
      CatalogRepository.builtInId(CatalogKind.flavor, 'cherry'),
    ]) {
      await db
          .into(db.ratingFlavorTags)
          .insert(
            RatingFlavorTagsCompanion.insert(
              brewId: 'brew-full',
              itemId: itemId,
            ),
          );
    }
    await rating(brewBare, 4, createdAt: t3);

    // Sync (ADR-0043): a second source, off, and a linked (gone upstream)
    // and a released record; the default source is seeded.
    await db
        .into(db.syncSources)
        .insert(
          SyncSourcesCompanion.insert(
            id: 'source-friends',
            createdAt: t3,
            updatedAt: t3,
            name: 'Friends',
            baseUrl: 'https://example.com/coffee/',
            enabled: const Value(false),
            lastSyncedAt: Value(t3),
          ),
        );
    for (final (recordId, target, state) in [
      ('evian', 'waters', SyncState.linked),
      ('sudan-rume', 'catalog.variety', SyncState.released),
    ]) {
      await db
          .into(db.syncRecords)
          .insert(
            SyncRecordsCompanion.insert(
              id: syncLocalId('source-friends', target, recordId),
              createdAt: t3,
              updatedAt: t3,
              sourceId: 'source-friends',
              target: target,
              recordId: recordId,
              state: state,
              baseline: Value(
                state == SyncState.linked ? '{"name":"Evian"}' : null,
              ),
              goneUpstream: Value(state == SyncState.linked),
            ),
          );
    }

    return EverythingIds(
      coffeeFull: 'coffee-full',
      coffeeBare: coffeeBare,
      lotFull: 'lot-full',
      lotBare: lotBare,
      grinderFull: 'grinder-full',
      grinderBare: grinderBare,
      waterFull: 'water-full',
      waterArchived: waterArchived,
      methodCustom: 'method-custom',
      recipeFull: 'recipe-full',
      recipeBare: recipeBare,
      brewFull: 'brew-full',
      brewBare: brewBare,
      customFlavor: customFlavor,
      customOrigin: customOrigin,
    );
  }
}
