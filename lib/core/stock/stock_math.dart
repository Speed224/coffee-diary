import '../db/app_database.dart';
import '../utils/dates.dart';

/// How much of a bag is left, relative to its low-stock threshold.
enum StockStatus {
  /// Enough left.
  ok,

  /// Below the low-stock threshold.
  low,

  /// Exactly zero left.
  finished,

  /// More used than the bag weight.
  overdrawn,
}

/// Rounds [grams] to 0.1 g (hides floating-point sums).
double roundGrams(double grams) => (grams * 10).roundToDouble() / 10;

/// Price per kilogram of a bag, rounded to cents; null without price or
/// weight.
double? pricePerKg(double? price, int? weightGrams) {
  if (price == null || weightGrams == null || weightGrams <= 0) return null;
  return (price * 1000 / weightGrams * 100).round() / 100;
}

/// Bag price for [perKg] and [weightGrams], rounded to cents; null without
/// either.
double? priceFromPerKg(double? perKg, int? weightGrams) {
  if (perKg == null || weightGrams == null || weightGrams <= 0) return null;
  return (perKg * weightGrams / 1000 * 100).round() / 100;
}

/// Cost of the coffee in one brew: [doseGrams] × price per kg / 1000, that is
/// `dose × price / weight` of its bag; null without a price or weight.
///
/// Not rounded, and computed from the bag price rather than the cents-rounded
/// [pricePerKg], so it matches the Stats totals (`stats_repository.dart`)
/// to the cent.
double? brewCost(double doseGrams, double? price, int? weightGrams) {
  if (price == null || weightGrams == null || weightGrams <= 0) return null;
  return doseGrams * price / weightGrams;
}

/// Status of a bag: below 0 overdrawn, 0 finished, below [threshold] low.
///
/// "Below" is strict; a threshold of 0 means never low.
StockStatus stockStatusOf(double remaining, int threshold) {
  if (remaining < 0) return StockStatus.overdrawn;
  if (remaining == 0) return StockStatus.finished;
  if (remaining < threshold) return StockStatus.low;
  return StockStatus.ok;
}

/// Whether a change took a bag from some grams left to none (or less).
bool crossedDepletion(double before, double after) => before > 0 && after <= 0;

/// The day a bag was opened: [stored], else the local calendar day of
/// [firstBrewedAt] (an instant), else null. The only derivation (ADR-0055).
DateTime? openedDateOf(DateTime? stored, DateTime? firstBrewedAt) =>
    stored ??
    (firstBrewedAt == null ? null : calendarDateUtc(firstBrewedAt.toLocal()));

/// A bag with the grams used by its brews.
class LotStock {
  /// Creates a bag-with-usage value.
  const LotStock({
    required this.lot,
    required this.usedGrams,
    this.withdrawnGrams = 0,
    this.lastBrewedAt,
    this.firstBrewedAt,
  });

  /// The bag.
  final Lot lot;

  /// Sum of the doses of the brews that used this bag.
  final double usedGrams;

  /// Sum of the grams removed from this bag without a brew (ADR-0054).
  final double withdrawnGrams;

  /// When a brew last used this bag (UTC); null when never used.
  final DateTime? lastBrewedAt;

  /// When a brew first used this bag (UTC); null when never used.
  final DateTime? firstBrewedAt;

  /// The stored opened date, else the day of the first brew (ADR-0055).
  DateTime? get effectiveOpenedDate =>
      openedDateOf(lot.openedDate, firstBrewedAt);

  /// Grams that left the bag: brews plus removals.
  double get takenGrams => usedGrams + withdrawnGrams;

  /// Grams left, rounded to 0.1 g; negative when overdrawn.
  double get remainingGrams => roundGrams(lot.weightGrams - takenGrams);

  /// The effective low-stock threshold, given the settings default.
  int thresholdWith(int defaultGrams) =>
      lot.lowStockThresholdGrams ?? defaultGrams;

  /// The status using [defaultGrams] when the lot has no own threshold.
  StockStatus statusWith(int defaultGrams) =>
      stockStatusOf(remainingGrams, thresholdWith(defaultGrams));
}

/// A bag with its coffee, as the bag picker lists it.
class LotChoice {
  /// Creates a choice.
  const LotChoice({required this.stock, required this.coffee});

  /// The bag with its usage.
  final LotStock stock;

  /// The coffee of the bag.
  final Coffee coffee;
}

/// Grams left in [s] after a brew of [dose] grams.
///
/// [counted] is the dose this brew already used from the same bag (editing).
double remainingAfterBrew(
  LotStock s, {
  required double dose,
  double counted = 0,
}) => roundGrams(s.remainingGrams + counted - dose);
