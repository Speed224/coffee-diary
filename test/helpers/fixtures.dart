import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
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
  }) async {
    final id = newId();
    await db
        .into(db.coffees)
        .insert(
          CoffeesCompanion.insert(
            id: id,
            name: name,
            roaster: Value(roaster),
            createdAt: createdAt ?? fixtureTime,
            updatedAt: createdAt ?? fixtureTime,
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
            createdAt: createdAt ?? fixtureTime,
            updatedAt: createdAt ?? fixtureTime,
          ),
        );
    return id;
  }

  /// Inserts a brew using [dose] grams of [lotId]; returns its id.
  Future<String> brew(String lotId, double dose) async {
    final id = newId();
    await db
        .into(db.brews)
        .insert(
          BrewsCompanion.insert(
            id: id,
            lotId: Value(lotId),
            doseGrams: dose,
            brewedAt: fixtureTime,
            createdAt: fixtureTime,
            updatedAt: fixtureTime,
          ),
        );
    return id;
  }

  /// Links [coffeeId] to built-in catalog value [kind]/[key].
  Future<void> linkBuiltIn(String coffeeId, CatalogKind kind, String key) => db
      .into(db.coffeeCatalogItems)
      .insert(
        CoffeeCatalogItemsCompanion.insert(
          coffeeId: coffeeId,
          itemId: CatalogRepository.builtInId(kind, key),
        ),
      );

  /// Reads lot [id].
  Future<Lot> readLot(String id) =>
      (db.select(db.lots)..where((t) => t.id.equals(id))).getSingle();
}
