import '../brew/brew_timing.dart';
import '../catalog/catalog_repository.dart';
import '../db/app_database.dart';
import '../db/built_ins.dart';
import '../equipment/brew_values.dart';
import '../equipment/grind_scale.dart';
import '../equipment/water_params.dart';
import '../equipment/water_values.dart';
import '../rating/rating.dart';
import '../rating/ratings_repository.dart';
import '../stock/altitude.dart';
import '../stock/lot_rules.dart';
import '../utils/text.dart';

// Row-level import rules, one per table (ADR-0020). Each calls the same pure
// rule function the repositories use and throws ArgumentError or RangeError
// when the row breaks it.

/// A built-in catalog row has the deterministic id and no label; a custom one
/// has a label.
void checkCatalogItem(CatalogItem row) {
  final key = row.builtInKey;
  if (key == null) {
    requireName(row.label, 'label');
  } else if (row.id != CatalogRepository.builtInId(row.kind, key) ||
      row.label != null) {
    throw ArgumentError.value(row.id, 'id', 'not a valid built-in value');
  }
}

/// A coffee needs a name and a valid altitude (ADR-0042).
void checkCoffee(Coffee row) {
  requireName(row.name);
  checkAltitude(row.altitudeMinM, row.altitudeMaxM);
}

/// A bag's numbers must be in range.
void checkLot(Lot row) => checkLotNumbers(
  weightGrams: row.weightGrams,
  lowStockThresholdGrams: row.lowStockThresholdGrams,
  price: row.price,
);

/// A grinder needs a name and valid click and RPM scales.
void checkGrinder(Grinder row) {
  requireName(row.name);
  checkGrinderScales(
    clickMin: row.clickMin,
    clickMax: row.clickMax,
    clickStep: row.clickStep,
    rpmMin: row.rpmMin,
    rpmMax: row.rpmMax,
  );
}

/// A water needs a name and values inside the [WaterParam] limits.
void checkWater(Water row) {
  requireName(row.name);
  checkWaterValues(row.values);
}

/// A built-in method has the deterministic id and no name; a custom one has a
/// name.
void checkBrewMethod(BrewMethod row) {
  final key = row.builtInKey;
  if (key == null) {
    requireName(row.name);
  } else if (row.id != builtInId('method', key) || row.name != null) {
    throw ArgumentError.value(row.id, 'id', 'not a valid built-in method');
  }
}

/// A recipe needs a name and valid values.
void checkRecipe(Recipe row) {
  requireName(row.name);
  checkBrewValues(row.values);
}

/// A brew's values and times must be valid (all stored values, B11).
void checkBrew(Brew row) {
  checkBrewValues(row.values);
  checkBrewTiming(row.timing);
}

/// A rating's scores must be in 1..10.
void checkRatingRow(Rating row) =>
    checkRating(RatingEntry(rating: row, flavors: const []).toDraft());
