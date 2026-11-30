import '../l10n/l10n.dart';
import 'brew_field.dart';
import 'brew_values.dart';

/// Ratio as `1:2` text, rounded to one decimal.
String brewRatioText(AppLocalizations l10n, double ratio) =>
    l10n.brewRatioValue((ratio * 10).round() / 10);

/// One-line summary of [v], e.g. `18 g · 36 g · 1:2 · 93 °C · Niche 15`.
///
/// Missing parts are skipped. The ratio appears when [basis] is given and
/// computable (rounded to one decimal); [grinderLabel] and the grind setting
/// share the last part.
String brewValuesSummary(
  AppLocalizations l10n,
  BrewValues v, {
  RatioBasis? basis,
  String? grinderLabel,
}) {
  final ratio = basis == null ? null : brewRatio(v, basis);
  final grind = [
    grinderLabel,
    v.grindSetting,
  ].where((s) => s != null && s.trim().isNotEmpty).join(' ');
  final parts = <String?>[
    for (final g in [v.doseGrams, v.waterGrams, v.beverageGrams])
      g == null ? null : l10n.unitGramsDecimal(g),
    ratio == null ? null : brewRatioText(l10n, ratio),
    v.waterTempC == null ? null : l10n.unitCelsius(v.waterTempC!),
    grind.isEmpty ? null : grind,
  ];
  return parts.whereType<String>().join(' · ');
}
