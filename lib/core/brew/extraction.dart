import '../utils/numbers.dart';

/// Lowest TDS the app accepts, in percent (ADR-0058).
const double tdsMin = 0.01;

/// Highest TDS the app accepts, in percent.
const double tdsMax = 30;

/// Most decimals a TDS may have.
const int tdsDecimals = 2;

/// The extraction yield range usually considered balanced, in percent.
const ({double min, double max}) idealExtraction = (min: 18.0, max: 22.0);

/// Validates a TDS in percent and returns it; null (not measured) passes.
///
/// Throws [ArgumentError] outside [tdsMin]-[tdsMax] (or when not finite) or
/// above [tdsDecimals] decimals. The only TDS rule: form,
/// repository and import use it.
double? checkTds(double? tds) {
  if (tds == null) return null;
  if (!tds.isFinite || tds < tdsMin || tds > tdsMax) {
    throw ArgumentError.value(tds, 'tdsPercent', 'must be 0.01-30');
  }
  checkDecimals(tds, tdsDecimals, 'tdsPercent');
  return tds;
}

/// The extraction yield in percent: TDS % × [beverage] g ÷ [dose] g; null when
/// an input is missing or [dose] is not positive. Derived, never stored.
double? extractionYield({double? tds, double? beverage, double? dose}) {
  if (tds == null || beverage == null || dose == null || dose <= 0) {
    return null;
  }
  return tds * beverage / dose;
}
