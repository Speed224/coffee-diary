import '../db/app_database.dart';
import '../utils/numbers.dart';

// Water retained by the grounds and the yield estimate (ADR-0047). Derived,
// never stored or exported. No rule anywhere compares the yield with the
// water: a cup below the water is the normal case.

/// Grams of water a gram of coffee keeps when nothing else is known.
const double defaultRetentionPerGram = 2;

/// Earlier brews of a method needed before their average replaces
/// [defaultRetentionPerGram].
const int minRetentionBrews = 3;

/// What the grounds kept: water − yield, and that per gram of [dose]. Null
/// unless water, yield and a positive dose are known and the yield is not
/// above the water.
({double grams, double perGram})? retainedWater({
  required double? water,
  required double? beverage,
  required double? dose,
}) {
  if (water == null || beverage == null || dose == null || dose <= 0) {
    return null;
  }
  final grams = water - beverage;
  if (grams < 0) return null;
  return (grams: roundGrams(grams), perGram: grams / dose);
}

/// The average grams retained per gram of dose over [brews] of [methodId]
/// with water, yield and dose ([retainedWater]); null with fewer than
/// [minRetentionBrews] such brews.
double? averageRetention(Iterable<Brew> brews, String methodId) {
  final values = [
    for (final b in brews)
      if (b.methodId == methodId)
        ?retainedWater(
          water: b.waterGrams,
          beverage: b.beverageGrams,
          dose: b.doseGrams,
        )?.perGram,
  ];
  if (values.length < minRetentionBrews) return null;
  return values.reduce((a, b) => a + b) / values.length;
}

/// The estimated yield, water − retention × dose (0.1 g), with [perGram]
/// (an [averageRetention]) or [defaultRetentionPerGram]. Null unless water
/// and a positive dose are known and the estimate is positive.
double? estimateYield({
  required double? water,
  required double? dose,
  double? perGram,
}) {
  if (water == null || dose == null || dose <= 0) return null;
  final estimate = water - (perGram ?? defaultRetentionPerGram) * dose;
  return estimate > 0 ? roundGrams(estimate) : null;
}
