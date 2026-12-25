import 'package:coffee_diary/core/brew/pour_interval.dart';
import 'package:coffee_diary/core/brew/recipe_plan.dart';
import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/utils/ids.dart';
import 'package:drift/drift.dart';

/// Fixed timestamp used by fixtures unless a test overrides it.
final DateTime fixtureTime = DateTime.utc(2026, 3, 1, 12);

/// Raw row builders, independent of the repositories under test.
class Fixtures {
  /// Creates a builder writing into [db].
  Fixtures(this.db);

  /// The target database.
  final AppDatabase db;

  /// Inserts a coffee; returns its id.
  Future<String> coffee({
    String name = 'Coffee',
    String? roaster,
    DateTime? createdAt,
    int? altitudeMinM,
    int? altitudeMaxM,
    bool favorite = false,
  }) async {
    final id = newId();
    await db
        .into(db.coffees)
        .insert(
          CoffeesCompanion.insert(
            id: id,
            name: name,
            roaster: Value(roaster),
            favorite: Value(favorite),
            createdAt: createdAt ?? fixtureTime,
            updatedAt: createdAt ?? fixtureTime,
          ),
        );
    if (altitudeMinM != null || altitudeMaxM != null) {
      await origin(id, altitudeMinM: altitudeMinM, altitudeMaxM: altitudeMaxM);
    }
    return id;
  }

  /// Inserts an origin of [coffeeId]; returns its id.
  Future<String> origin(
    String coffeeId, {
    int position = 0,
    int? percent,
    String? region,
    int? altitudeMinM,
    int? altitudeMaxM,
  }) async {
    final id = newId();
    await db
        .into(db.coffeeOrigins)
        .insert(
          CoffeeOriginsCompanion.insert(
            id: id,
            coffeeId: coffeeId,
            position: position,
            percent: Value(percent),
            region: Value(region),
            altitudeMinM: Value(altitudeMinM),
            altitudeMaxM: Value(altitudeMaxM),
          ),
        );
    return id;
  }

  /// Inserts a lot of [coffeeId]; returns its id.
  Future<String> lot(
    String coffeeId, {
    int weight = 250,
    bool archived = false,
    int? threshold,
    DateTime? roastDate,
    double? price,
    DateTime? purchaseDate,
    DateTime? createdAt,
  }) async {
    final id = newId();
    await db
        .into(db.lots)
        .insert(
          LotsCompanion.insert(
            id: id,
            coffeeId: coffeeId,
            weightGrams: weight,
            archived: Value(archived),
            lowStockThresholdGrams: Value(threshold),
            roastDate: Value(roastDate),
            price: Value(price),
            purchaseDate: Value(purchaseDate),
            createdAt: createdAt ?? fixtureTime,
            updatedAt: createdAt ?? fixtureTime,
          ),
        );
    return id;
  }

  /// Inserts a brew using [dose] grams of [lotId] (one part), or the blend
  /// [parts] (the caller keeps [dose] = their sum); returns its id.
  ///
  /// Raw insert: nothing is validated. [methodId] defaults to the seeded V60.
  Future<String> brew(
    String? lotId,
    double dose, {
    String methodId = 'method:v60',
    String? recipeId,
    String? grinderId,
    String? waterId,
    double? water,
    double? beverage,
    double? tds,
    int? tempC,
    String? grindSetting,
    double? grindClicks,
    int? grindRpm,
    String? notes,
    DateTime? brewedAt,
    int? totalTimeMs,
    int? bloomPourEndMs,
    double? bloomPourGrams,
    int? bloomEndMs,
    List<PourInterval> pours = const [],
    DateTime? createdAt,
    List<({String lotId, double grams})>? parts,
  }) async {
    final id = newId();
    await db
        .into(db.brews)
        .insert(
          BrewsCompanion.insert(
            id: id,
            methodId: methodId,
            recipeId: Value(recipeId),
            grinderId: Value(grinderId),
            waterId: Value(waterId),
            doseGrams: dose,
            waterGrams: Value(water),
            beverageGrams: Value(beverage),
            tdsPercent: Value(tds),
            waterTempC: Value(tempC),
            grindSetting: Value(grindSetting),
            grindClicks: Value(grindClicks),
            grindRpm: Value(grindRpm),
            notes: Value(notes),
            totalTimeMs: Value(totalTimeMs),
            bloomPourEndMs: Value(bloomPourEndMs),
            bloomPourGrams: Value(bloomPourGrams),
            bloomEndMs: Value(bloomEndMs),
            pours: Value(pours),
            brewedAt: brewedAt ?? fixtureTime,
            createdAt: createdAt ?? fixtureTime,
            updatedAt: createdAt ?? fixtureTime,
          ),
        );
    // One part for [lotId] (grams = dose), or the given blend [parts].
    final all = parts ?? [if (lotId != null) (lotId: lotId, grams: dose)];
    for (final (i, p) in all.indexed) {
      await db
          .into(db.brewLots)
          .insert(
            BrewLotsCompanion.insert(
              brewId: id,
              lotId: p.lotId,
              grams: p.grams,
              position: i,
            ),
          );
    }
    return id;
  }

  /// Links [coffeeId] to built-in catalog value [kind]/[key].
  Future<void> linkBuiltIn(String coffeeId, CatalogKind kind, String key) =>
      link(coffeeId, CatalogRepository.builtInId(kind, key));

  /// Inserts a water; returns its id.
  Future<String> water({
    String name = 'Water',
    bool archived = false,
    int sortOrder = 0,
    double? tds,
    double? calcium,
    double? magnesium,
  }) async {
    final id = newId();
    await db
        .into(db.waters)
        .insert(
          WatersCompanion.insert(
            id: id,
            name: name,
            archived: Value(archived),
            sortOrder: Value(sortOrder),
            tdsMgL: Value(tds),
            calciumMgL: Value(calcium),
            magnesiumMgL: Value(magnesium),
            createdAt: fixtureTime,
            updatedAt: fixtureTime,
          ),
        );
    return id;
  }

  /// Inserts a grinder; returns its id.
  Future<String> grinder({
    String name = 'Grinder',
    String? notes,
    bool archived = false,
    double? clickMin,
    double? clickMax,
    double? clickStep,
    int? rpmMin,
    int? rpmMax,
    String? burrType,
    int? burrSizeMm,
    double? clickMicrons,
    int? clicksPerNumber,
    int? clicksPerTurn,
    bool dialReversed = false,
  }) async {
    final id = newId();
    await db
        .into(db.grinders)
        .insert(
          GrindersCompanion.insert(
            id: id,
            name: name,
            notes: Value(notes),
            archived: Value(archived),
            clickMin: Value(clickMin),
            clickMax: Value(clickMax),
            clickStep: Value(clickStep),
            rpmMin: Value(rpmMin),
            rpmMax: Value(rpmMax),
            burrType: Value(burrType),
            burrSizeMm: Value(burrSizeMm),
            clickMicrons: Value(clickMicrons),
            clicksPerNumber: Value(clicksPerNumber),
            clicksPerTurn: Value(clicksPerTurn),
            dialReversed: Value(dialReversed),
            createdAt: fixtureTime,
            updatedAt: fixtureTime,
          ),
        );
    return id;
  }

  /// Inserts a custom brew method; returns its id.
  Future<String> method({
    String name = 'Method',
    String icon = 'cup',
    Set<BrewField> fields = const {BrewField.dose, BrewField.water},
    RatioBasis ratioBasis = RatioBasis.water,
    bool archived = false,
  }) async {
    final id = newId();
    await db
        .into(db.brewMethods)
        .insert(
          BrewMethodsCompanion.insert(
            id: id,
            name: Value(name),
            icon: icon,
            fields: fields,
            ratioBasis: ratioBasis,
            archived: Value(archived),
            createdAt: fixtureTime,
            updatedAt: fixtureTime,
          ),
        );
    return id;
  }

  /// Inserts a recipe of [methodId]; returns its id.
  Future<String> recipe(
    String methodId, {
    String name = 'Recipe',
    double dose = 18,
    double? water,
    double? beverage,
    int? tempC,
    String? grinderId,
    String? grindSetting,
    double? grindClicks,
    int? grindRpm,
    RecipePlan plan = const RecipePlan(),
  }) async {
    final id = newId();
    await db
        .into(db.recipes)
        .insert(
          RecipesCompanion.insert(
            id: id,
            methodId: methodId,
            name: name,
            doseGrams: dose,
            waterGrams: Value(water),
            beverageGrams: Value(beverage),
            waterTempC: Value(tempC),
            grinderId: Value(grinderId),
            grindSetting: Value(grindSetting),
            grindClicks: Value(grindClicks),
            grindRpm: Value(grindRpm),
            steps: Value(plan.isEmpty ? null : plan.steps),
            createdAt: fixtureTime,
            updatedAt: fixtureTime,
          ),
        );
    return id;
  }

  /// Links [coffeeId] to catalog item [itemId] (any id). Per-origin kinds
  /// (R20) go to the coffee's first origin, made on demand.
  Future<void> link(String coffeeId, String itemId) async {
    final item = await (db.select(
      db.catalogItems,
    )..where((t) => t.id.equals(itemId))).getSingleOrNull();
    final kind = item?.kind;
    if (kind == null || !kind.perOrigin) {
      await db
          .into(db.coffeeCatalogItems)
          .insert(
            CoffeeCatalogItemsCompanion.insert(
              coffeeId: coffeeId,
              itemId: itemId,
            ),
          );
      return;
    }
    final origins =
        await (db.select(db.coffeeOrigins)
              ..where((t) => t.coffeeId.equals(coffeeId))
              ..orderBy([(t) => OrderingTerm.asc(t.position)]))
            .get();
    final originId = origins.isEmpty
        ? await origin(coffeeId)
        : origins.first.id;
    await db
        .into(db.coffeeOriginItems)
        .insert(
          CoffeeOriginItemsCompanion.insert(originId: originId, itemId: itemId),
        );
  }

  /// Reads coffee [id].
  Future<Coffee> readCoffee(String id) =>
      (db.select(db.coffees)..where((t) => t.id.equals(id))).getSingle();

  /// The item ids linked to coffee [id], per-origin ones included.
  Future<Set<String>> linksOf(String id) async => {
    for (final l in await (db.select(
      db.coffeeCatalogItems,
    )..where((t) => t.coffeeId.equals(id))).get())
      l.itemId,
    for (final l
        in await db
            .customSelect(
              'SELECT i.item_id FROM coffee_origin_items i '
              'JOIN coffee_origins o ON o.id = i.origin_id '
              'WHERE o.coffee_id = ?',
              variables: [Variable.withString(id)],
            )
            .get())
      l.read<String>('item_id'),
  };

  /// Inserts a rating of [brewId] (raw, nothing is validated) with built-in
  /// flavor [flavors] keys as tags.
  Future<void> rating(
    String brewId,
    int overall, {
    int? aroma,
    int? acidity,
    int? body,
    int? sweetness,
    int? aftertaste,
    List<String> flavors = const [],
    String? notes,
    DateTime? createdAt,
  }) async {
    await db
        .into(db.ratings)
        .insert(
          RatingsCompanion.insert(
            brewId: brewId,
            overall: overall,
            aroma: Value(aroma),
            acidity: Value(acidity),
            body: Value(body),
            sweetness: Value(sweetness),
            aftertaste: Value(aftertaste),
            notes: Value(notes),
            createdAt: createdAt ?? fixtureTime,
            updatedAt: createdAt ?? fixtureTime,
          ),
        );
    for (final key in flavors) {
      await db
          .into(db.ratingFlavorTags)
          .insert(
            RatingFlavorTagsCompanion.insert(
              brewId: brewId,
              itemId: CatalogRepository.builtInId(CatalogKind.flavor, key),
            ),
          );
    }
  }

  /// Reads lot [id].
  Future<Lot> readLot(String id) =>
      (db.select(db.lots)..where((t) => t.id.equals(id))).getSingle();
}
