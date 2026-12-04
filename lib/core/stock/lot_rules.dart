import 'package:material_ui/material_ui.dart' show StringCharacters;

import '../utils/numbers.dart';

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

/// Most characters of a removal's reason.
const int maxWithdrawalReasonLength = 100;

/// The one rule for a removal (repository and import): grams finite,
/// 0.1-100000, at most 1 decimal (never rounded); reason trimmed, blank is
/// null, at most [maxWithdrawalReasonLength] characters.
///
/// Throws [ArgumentError] or [RangeError]; returns the stored values.
({double grams, String? reason}) checkWithdrawal({
  required double grams,
  String? reason,
}) {
  if (!grams.isFinite) throw ArgumentError.value(grams, 'grams', 'not finite');
  if (grams < 0.1 || grams > 100000) {
    throw RangeError.value(grams, 'grams', 'out of 0.1-100000');
  }
  checkDecimals(grams, 1, 'grams');
  final text = reason?.trim();
  // Characters, like the sheet's maxLength (an emoji is one, not two units).
  final length = text?.characters.length ?? 0;
  if (length > maxWithdrawalReasonLength) {
    throw RangeError.range(length, 0, maxWithdrawalReasonLength, 'reason');
  }
  return (grams: grams, reason: text == null || text.isEmpty ? null : text);
}
