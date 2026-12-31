import 'dart:math' as math;

import 'package:intl/intl.dart';

final RegExp _decimal = RegExp(r'^[+-]?(\d+([.,]\d*)?|[.,]\d+)$');

/// Parses a user-typed decimal; `,` or `.` is the single decimal separator.
///
/// The input is trimmed and no digit grouping is accepted. Returns `null`
/// for blank, malformed (e.g. `1.2,3`, `x`) or non-finite (overflowing) text.
double? parseDecimal(String input) {
  final text = input.trim();
  if (!_decimal.hasMatch(text)) return null;
  final value = double.tryParse(text.replaceFirst(',', '.'));
  return value != null && value.isFinite ? value : null;
}

/// The text a decimal field shows for [value]: at most one decimal in
/// [locale]'s format, no grouping (`40`, `40,5` in `it`); empty for null.
String formatFieldDecimal(String locale, num? value) =>
    value == null ? '' : NumberFormat('0.#', locale).format(value);

/// [value] with one decimal always shown, in [locale]'s format ("8.4" /
/// "8,0"): scores, sizes, ratios.
String formatOneDecimal(String locale, double value) =>
    NumberFormat('0.0', locale).format(value);

/// A price or cost with two decimals in [locale]'s format and no currency
/// symbol: prices are plain numbers (ST8).
String formatAmount(String locale, double value) =>
    NumberFormat.decimalPatternDigits(
      locale: locale,
      decimalDigits: 2,
    ).format(value);

/// Checks that [value] has at most [decimals] decimals (never rounded).
/// [name] names the value in the error. Throws [ArgumentError].
void checkDecimals(double value, int decimals, String name) {
  final scaled = value * math.pow(10, decimals);
  if ((scaled - scaled.round()).abs() > 1e-6) {
    throw ArgumentError.value(
      value,
      name,
      'more than $decimals decimal${decimals == 1 ? '' : 's'}',
    );
  }
}

/// Rounds [grams] to 0.1 g (hides floating-point sums). The one precision
/// rule for grams: a bag is finished only when this is exactly 0.
double roundGrams(double grams) => (grams * 10).round() / 10;
