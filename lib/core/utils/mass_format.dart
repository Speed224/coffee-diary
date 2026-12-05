import '../l10n/l10n.dart';

/// Grams below 1,000 as "850 g" / "18.5 g", from 1,000 as "1.2 kg" (ST10).
/// The value is rounded to one decimal first, so 999.96 g reads "1.0 kg".
String formatMass(AppLocalizations l10n, double grams) {
  final rounded = (grams * 10).round() / 10;
  if (rounded >= 1000) return l10n.unitKilogramsDecimal(rounded / 1000);
  return l10n.unitGramsDecimal(rounded);
}
