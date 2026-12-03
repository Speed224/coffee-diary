import 'dart:math' as math;

import '../equipment/brew_field.dart';

// Grams of water per pour, the recipe pour plan and the water rule
// (ADR-0047). Pure Dart: forms, repositories and import share these rules.

/// Most grams one pour (or the bloom water) can hold.
const double maxPourGrams = 5000;

/// Decimal digits accepted for pour grams.
const int pourGramsDecimals = 1;

/// Most planned pours a recipe can hold (as many as a brew can have).
const int maxPlannedPours = 30;

/// Checks one pour's grams: finite, 0–[maxPourGrams], at most
/// [pourGramsDecimals] decimals (never rounded). [name] names the value in
/// the error. Throws [ArgumentError] or [RangeError].
void checkPourGrams(double grams, String name) {
  if (!grams.isFinite) throw ArgumentError.value(grams, name, 'not finite');
  if (grams < 0 || grams > maxPourGrams) {
    throw RangeError.value(grams, name, 'out of 0-$maxPourGrams');
  }
  final scaled = grams * math.pow(10, pourGramsDecimals);
  if ((scaled - scaled.round()).abs() > 1e-6) {
    throw ArgumentError.value(grams, name, 'more than 1 decimal');
  }
}

/// The grams a recipe plans: the bloom water and the pours in order.
class PourPlan {
  /// Creates a plan.
  const PourPlan({this.bloomGrams, this.pours = const []});

  /// Grams of the bloom water, if planned.
  final double? bloomGrams;

  /// Grams of each pour, in order.
  final List<double> pours;

  /// Whether nothing is planned.
  bool get isEmpty => bloomGrams == null && pours.isEmpty;

  /// The planned water (bloom plus pours), rounded to 0.1 g; null when
  /// nothing is planned.
  double? get total => isEmpty
      ? null
      : roundGrams((bloomGrams ?? 0) + pours.fold<double>(0, _add));

  /// This plan without the parts the method lacks: the bloom water needs
  /// [BrewField.bloom], the pours [BrewField.pours].
  PourPlan only(Set<BrewField> fields) => PourPlan(
    bloomGrams: fields.contains(BrewField.bloom) ? bloomGrams : null,
    pours: fields.contains(BrewField.pours) ? pours : const [],
  );

  @override
  bool operator ==(Object other) =>
      other is PourPlan &&
      other.bloomGrams == bloomGrams &&
      other.pours.length == pours.length &&
      [for (var i = 0; i < pours.length; i++) i]
          .every((i) => other.pours[i] == pours[i]);

  @override
  int get hashCode => Object.hash(bloomGrams, Object.hashAll(pours));

  @override
  String toString() => 'PourPlan($bloomGrams, $pours)';
}

double _add(double a, double b) => a + b;

/// [grams] rounded to 0.1 g (sums of decimals drift in binary).
double roundGrams(double grams) => (grams * 10).round() / 10;

/// Checks [plan]: every value through [checkPourGrams], at most
/// [maxPlannedPours] pours. Throws [ArgumentError] or [RangeError].
void checkPourPlan(PourPlan plan) {
  if (plan.bloomGrams case final g?) checkPourGrams(g, 'bloomPourGrams');
  if (plan.pours.length > maxPlannedPours) {
    throw ArgumentError.value(plan.pours.length, 'pourGrams', 'too many');
  }
  for (final g in plan.pours) {
    checkPourGrams(g, 'pourGrams');
  }
}

/// What the form does with the water field given the pour grams.
enum WaterAdvice {
  /// Nothing: a part has no grams, or the water already matches.
  none,

  /// The water is empty: fill it with the sum.
  fill,

  /// The water differs from the sum: show the "Pours add up to" hint.
  mismatch,
}

/// The water rule of ADR-0047: [pours] are the grams of each pour, [bloom]
/// the bloom water's grams (counted only when [hasBloom]), [water] the
/// water field. When every part has grams, `sum` is their total (0.1 g)
/// and the advice says to fill an empty water (within the water field's
/// range) or to hint at a different one. Without parts or with a part
/// missing, the advice is none and `sum` null. Never compares the yield.
({WaterAdvice advice, double? sum}) adviseWater({
  required List<double?> pours,
  double? bloom,
  bool hasBloom = false,
  double? water,
}) {
  final parts = [if (hasBloom) bloom, ...pours];
  if (parts.isEmpty || parts.any((g) => g == null)) {
    return (advice: WaterAdvice.none, sum: null);
  }
  final sum = roundGrams(parts.nonNulls.fold<double>(0, _add));
  if (water == null) {
    const field = BrewField.water;
    final fits = sum >= field.min! && sum <= field.max!;
    return (advice: fits ? WaterAdvice.fill : WaterAdvice.none, sum: sum);
  }
  final differs = (water - sum).abs() > 0.05;
  return (advice: differs ? WaterAdvice.mismatch : WaterAdvice.none, sum: sum);
}
