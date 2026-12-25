import 'dart:convert';

import '../brew/blend.dart';
import '../brew/brew_timing.dart';
import '../brew/extraction.dart';
import '../brew/recipe_plan.dart';
import '../catalog/catalog_repository.dart';
import '../db/app_database.dart';
import '../db/built_ins.dart';
import '../equipment/brew_values.dart';
import '../equipment/grind_scale.dart';
import '../equipment/grinder_burrs.dart';
import '../equipment/water_params.dart';
import '../equipment/water_values.dart';
import '../maintenance/maintenance_rules.dart';
import '../rating/rating.dart';
import '../rating/ratings_repository.dart';
import '../stock/altitude.dart';
import '../stock/coffee_origins.dart';
import '../stock/label_color.dart';
import '../stock/lot_rules.dart';
import '../sync/sync_ids.dart';
import '../sync/sync_targets.dart';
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

/// A coffee needs a name, a valid altitude (ADR-0042) and a label colour that
/// is null or 1-32 characters (ADR-0052).
void checkCoffee(Coffee row) {
  requireName(row.name);
  checkLabelColor(row.labelColor);
}

/// An origin's position is 0..4, its percent null or 1-100 and its altitude
/// valid (R20, ADR-0060); the coffee-wide rules are `checkOriginPercents`.
void checkCoffeeOriginRow(CoffeeOrigin row) {
  if (row.position < 0 || row.position >= maxCoffeeOrigins) {
    throw RangeError.value(row.position, 'position', 'out of 0-4');
  }
  final percent = row.percent;
  if (percent != null && (percent < 1 || percent > 100)) {
    throw RangeError.value(percent, 'percent', 'out of 1-100');
  }
  checkAltitude(row.altitudeMinM, row.altitudeMaxM);
}

/// A bag's numbers must be in range.
void checkLot(Lot row) => checkLotNumbers(
  weightGrams: row.weightGrams,
  lowStockThresholdGrams: row.lowStockThresholdGrams,
  price: row.price,
);

/// A removal's grams and reason follow [checkWithdrawal] (ADR-0054). The
/// reason arrives in stored shape: the table's normalizer trims it.
void checkLotWithdrawal(LotWithdrawal row) =>
    checkWithdrawal(grams: row.grams, reason: row.reason);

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
  checkGrinderCalibration(
    clickStep: row.clickStep,
    clickMicrons: row.clickMicrons,
    clicksPerNumber: row.clicksPerNumber,
    clicksPerTurn: row.clicksPerTurn,
  );
  checkGrinderBurrs(row.burrType, row.burrSizeMm);
}

/// A maintenance item follows [checkMaintenance] (ADR-0057). The name arrives
/// in stored shape: the table's normalizer trims it.
void checkMaintenanceItemRow(MaintenanceItem row) => checkMaintenance(
  name: row.name,
  intervalDays: row.intervalDays,
  intervalGrams: row.intervalGrams,
  grinderId: row.grinderId,
);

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
  _checkEnumText(row.brewStyle, 'brewStyle');
}

/// A stored enum text (`brewStyle`, `quickTaste`) is null or 1-32 characters;
/// an unknown name is kept (a newer app's value, ADR-0061).
void _checkEnumText(String? value, String name) {
  if (value != null && (value.isEmpty || value.length > 32)) {
    throw ArgumentError.value(value, name, 'must be 1-32 characters');
  }
}

/// A recipe needs a name, valid values and a valid plan (ADR-0049).
void checkRecipe(Recipe row) {
  requireName(row.name);
  checkBrewValues(row.values);
  checkRecipePlan(row.plan);
}

/// A brew's values and times must be valid (all stored values, B11).
void checkBrew(Brew row) {
  checkBrewValues(row.values);
  checkBrewTiming(row.timing);
  checkTds(row.tdsPercent);
  _checkEnumText(row.quickTaste, 'quickTaste');
}

/// A brew part's grams are 1-1000 with at most 1 decimal and its position is
/// 0..4 (R20, ADR-0059); the brew-wide rules are `checkBlend`.
void checkBrewLotRow(BrewLot row) {
  checkPartGrams(row.grams);
  if (row.position < 0 || row.position >= maxBlendParts) {
    throw RangeError.value(row.position, 'position', 'out of 0-4');
  }
}

/// A rating's scores must be in 1..10.
void checkRatingRow(Rating row) =>
    checkRating(RatingEntry(rating: row, flavors: const []).toDraft());

/// A sync source needs a name and a normalized https address (ADR-0043).
void checkSyncSource(SyncSource row) {
  requireName(row.name);
  final String normalized;
  try {
    normalized = normalizeSourceUrl(row.baseUrl);
  } on FormatException {
    throw ArgumentError.value(row.baseUrl, 'baseUrl', 'not an https address');
  }
  if (normalized != row.baseUrl) {
    throw ArgumentError.value(row.baseUrl, 'baseUrl', 'not normalized');
  }
}

/// A sync record has a known target, a record id of the dataset shape, the
/// id built from both, and a baseline (a JSON object) exactly when linked.
/// Its local row is not checked: a missing row means "deleted" (ADR-0043).
void checkSyncRecord(SyncRecord row) {
  if (syncTargetOrNull(row.target) == null) {
    throw ArgumentError.value(row.target, 'target', 'unknown');
  }
  if (!syncRecordIdPattern.hasMatch(row.recordId) ||
      row.id != syncLocalId(row.sourceId, row.target, row.recordId)) {
    throw ArgumentError.value(row.id, 'id', 'not a sync record id');
  }
  final baseline = row.baseline;
  switch (row.state) {
    case SyncState.linked:
      final Object? decoded;
      try {
        decoded = baseline == null ? null : jsonDecode(baseline);
      } on FormatException {
        throw ArgumentError.value(baseline, 'baseline', 'not JSON');
      }
      if (decoded is! Map) {
        throw ArgumentError.value(baseline, 'baseline', 'not an object');
      }
    case SyncState.released:
      if (baseline != null) {
        throw ArgumentError.value(baseline, 'baseline', 'set on released');
      }
  }
}
