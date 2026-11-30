/// The numeric fields of a bag, as stored.
typedef LotNumbers = ({
  int weightGrams,
  int? lowStockThresholdGrams,
  double? price,
});

/// The one rule for a bag's numbers, used by the lots repository and the
/// import checks: weight 1-100000 g, threshold 0-5000 g, price finite and
/// 0-1,000,000.
///
/// Throws [RangeError] for a value out of range and [ArgumentError] for a
/// non-finite price. Returns the values unchanged.
LotNumbers checkLotNumbers({
  required int weightGrams,
  int? lowStockThresholdGrams,
  double? price,
}) {
  RangeError.checkValueInInterval(weightGrams, 1, 100000, 'weightGrams');
  if (lowStockThresholdGrams != null) {
    RangeError.checkValueInInterval(
      lowStockThresholdGrams,
      0,
      5000,
      'lowStockThresholdGrams',
    );
  }
  if (price != null) {
    if (!price.isFinite) {
      throw ArgumentError.value(price, 'price', 'must be finite');
    }
    if (price < 0 || price > 1000000) {
      throw RangeError.value(price, 'price', 'must be 0..1000000');
    }
  }
  return (
    weightGrams: weightGrams,
    lowStockThresholdGrams: lowStockThresholdGrams,
    price: price,
  );
}
