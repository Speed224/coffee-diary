import 'package:intl/intl.dart';

import '../../../core/l10n/l10n.dart';

/// Grams below 1,000 as "850 g" / "18.5 g", from 1,000 as "1.2 kg" (ST10).
/// The value is rounded to one decimal first, so 999.96 g reads "1.0 kg".
String formatMass(AppLocalizations l10n, double grams) {
  final rounded = (grams * 10).round() / 10;
  if (rounded >= 1000) return l10n.unitKilogramsDecimal(rounded / 1000);
  return l10n.unitGramsDecimal(rounded);
}

/// A score with one decimal in [locale]'s format ("8.4" / "8,4").
String formatScore(String locale, double value) =>
    NumberFormat('0.0', locale).format(value);

/// A price or cost with two decimals in [locale]'s format; no currency symbol.
String formatAmount(String locale, double value) =>
    NumberFormat.decimalPatternDigits(
      locale: locale,
      decimalDigits: 2,
    ).format(value);

/// A whole number in [locale]'s format ("1,234" / "1.234").
String formatCount(String locale, int value) =>
    NumberFormat.decimalPattern(locale).format(value);
