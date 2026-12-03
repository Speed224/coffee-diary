import 'dart:math';

import '../brew/pour_grams.dart';
import '../db/app_database.dart';
import '../utils/text.dart';
import 'brew_field.dart';
import 'grind_scale.dart';

/// The numeric, grinder and grind values of a brew or recipe (immutable).
class BrewValues {
  /// Creates values; every one is optional until checked.
  const BrewValues({
    this.doseGrams,
    this.waterGrams,
    this.beverageGrams,
    this.waterTempC,
    this.grinderId,
    this.grindSetting,
    this.grindClicks,
    this.grindRpm,
  });

  /// Coffee dose in grams.
  final double? doseGrams;

  /// Water in grams.
  final double? waterGrams;

  /// Yield (beverage) in grams.
  final double? beverageGrams;

  /// Water temperature in whole degrees Celsius.
  final int? waterTempC;

  /// The grinder id.
  final String? grinderId;

  /// Free-text grind setting.
  final String? grindSetting;

  /// Grinder click position (ADR-0035).
  final double? grindClicks;

  /// Grinder speed in revolutions per minute (ADR-0035).
  final int? grindRpm;

  /// These values with every one whose field is not in [fields] set to null.
  /// The dose is always kept; clicks and RPM belong to the grind setting.
  BrewValues only(Set<BrewField> fields) => BrewValues(
    doseGrams: doseGrams,
    waterGrams: fields.contains(BrewField.water) ? waterGrams : null,
    beverageGrams: fields.contains(BrewField.beverage) ? beverageGrams : null,
    waterTempC: fields.contains(BrewField.temperature) ? waterTempC : null,
    grinderId: fields.contains(BrewField.grinder) ? grinderId : null,
    grindSetting: fields.contains(BrewField.grindSetting) ? grindSetting : null,
    grindClicks: fields.contains(BrewField.grindSetting) ? grindClicks : null,
    grindRpm: fields.contains(BrewField.grindSetting) ? grindRpm : null,
  );

  /// The fields that have a value (the dose included).
  ///
  /// Derived from [amountOf] plus the grinder and grind setting, so a new
  /// numeric field needs no change here.
  Set<BrewField> get present => {
    for (final f in BrewField.values)
      if (amountOf(f) != null) f,
    if (grinderId != null) BrewField.grinder,
    if (grindSetting != null || grindClicks != null || grindRpm != null)
      BrewField.grindSetting,
  };

  /// The numeric value of a grams or Celsius field; null for other fields.
  num? amountOf(BrewField f) => switch (f) {
    BrewField.dose => doseGrams,
    BrewField.water => waterGrams,
    BrewField.beverage => beverageGrams,
    BrewField.temperature => waterTempC,
    BrewField.grinder ||
    BrewField.grindSetting ||
    BrewField.bloom ||
    BrewField.pours => null,
  };
}

/// Normalizes [v] (trims the grind setting) and validates it against the
/// [BrewField] ranges.
///
/// Throws [ArgumentError] when the dose is missing, a value is non-finite or
/// has more decimals than its field allows,
/// and [RangeError] when a value is out of its field's range.
BrewValues checkBrewValues(BrewValues v) {
  if (v.doseGrams == null) throw ArgumentError.notNull('doseGrams');
  for (final f in BrewField.values.where((f) => f.isNumeric)) {
    final value = v.amountOf(f);
    if (value == null) continue;
    if (!value.isFinite) throw ArgumentError.value(value, f.name, 'not finite');
    if (value < f.min! || value > f.max!) {
      throw RangeError.value(value, f.name, 'out of ${f.min}-${f.max}');
    }
    final scale = pow(10, f.decimals);
    final scaled = value * scale;
    if ((scaled - scaled.round()).abs() > 1e-6) {
      throw ArgumentError.value(
        value,
        f.name,
        'more than ${f.decimals} decimals',
      );
    }
  }
  final clicks = v.grindClicks;
  if (clicks != null) {
    if (!clicks.isFinite) {
      throw ArgumentError.value(clicks, 'grindClicks', 'not finite');
    }
    if (clicks < minClicks || clicks > maxClicks) {
      throw RangeError.value(
        clicks,
        'grindClicks',
        'out of $minClicks-$maxClicks',
      );
    }
    final scaled = clicks * 100;
    if ((scaled - scaled.round()).abs() > 1e-6) {
      throw ArgumentError.value(clicks, 'grindClicks', 'more than 2 decimals');
    }
  }
  final rpm = v.grindRpm;
  if (rpm != null && (rpm < minRpm || rpm > maxRpm)) {
    throw RangeError.value(rpm, 'grindRpm', 'out of $minRpm-$maxRpm');
  }
  return BrewValues(
    doseGrams: v.doseGrams,
    waterGrams: v.waterGrams,
    beverageGrams: v.beverageGrams,
    waterTempC: v.waterTempC,
    grinderId: v.grinderId,
    grindSetting: blankToNull(v.grindSetting),
    grindClicks: clicks,
    grindRpm: rpm,
  );
}

/// Ratio of [basis] to dose (e.g. 16.67 for 250 g water on 15 g), or null when
/// either value is missing.
double? brewRatio(BrewValues v, RatioBasis basis) {
  final amount = v.amountOf(basis.field);
  final dose = v.doseGrams;
  if (amount == null || dose == null || dose <= 0) return null;
  return amount / dose;
}

/// The values of a stored recipe.
extension RecipeValues on Recipe {
  /// This recipe's brew values.
  BrewValues get values => BrewValues(
    doseGrams: doseGrams,
    waterGrams: waterGrams,
    beverageGrams: beverageGrams,
    waterTempC: waterTempC,
    grinderId: grinderId,
    grindSetting: grindSetting,
    grindClicks: grindClicks,
    grindRpm: grindRpm,
  );

  /// The planned grams of the bloom water and the pours (ADR-0047).
  PourPlan get pourPlan =>
      PourPlan(bloomGrams: bloomPourGrams, pours: pourGrams ?? const []);
}
