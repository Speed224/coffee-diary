import '../l10n/l10n.dart';
import 'brew_field.dart';
import 'brew_values.dart';

/// Ratio as `1:2` text, rounded to one decimal.
String brewRatioText(AppLocalizations l10n, double ratio) =>
    l10n.brewRatioValue((ratio * 10).round() / 10);

/// One-line summary of [v], e.g. `18 g · 36 g · 1:2 · 93 °C · Niche 15`.
///
/// The [brewValuesParts] joined by ` · `.
String brewValuesSummary(
  AppLocalizations l10n,
  BrewValues v, {
  RatioBasis? basis,
  String? grinderLabel,
}) => brewValuesParts(
  l10n,
  v,
  basis: basis,
  grinderLabel: grinderLabel,
).join(' · ');

/// The parts of [brewValuesSummary]: dose, water, yield, ratio, temperature,
/// grinder and grind setting; missing ones are skipped.
///
/// The ratio appears when [basis] is given and computable (rounded to one
/// decimal); [grinderLabel] and the grind setting share the last part.
List<String> brewValuesParts(
  AppLocalizations l10n,
  BrewValues v, {
  RatioBasis? basis,
  String? grinderLabel,
}) {
  final ratio = basis == null ? null : brewRatio(v, basis);
  final grind = [
    grinderLabel,
    grindValueText(l10n, v),
  ].where((s) => s != null && s.trim().isNotEmpty).join(' ');
  return [
    for (final f in [BrewField.dose, BrewField.water, BrewField.beverage])
      ?brewFieldValueText(l10n, v, f),
    if (ratio != null) brewRatioText(l10n, ratio),
    ?brewFieldValueText(l10n, v, BrewField.temperature),
    if (grind.isNotEmpty) grind,
  ];
}

/// The grind setting of [v] as one text: clicks, RPM and the free-text
/// setting, joined by ` · ` (`24 clicks · 1200 rpm · fine`); null when none is
/// set. Numbers are formatted by [l10n].
String? grindValueText(AppLocalizations l10n, BrewValues v) {
  final clicks = v.grindClicks;
  final rpm = v.grindRpm;
  final parts = <String>[
    if (clicks != null) l10n.unitClicks(clicks),
    if (rpm != null) l10n.unitRpm(rpm),
    ?v.grindSetting,
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// Display text of [field] in [v] (`18 g`, `93 °C`, a grind setting), or null
/// when there is no value or the field is a timer phase.
///
/// The grinder shows [grinderLabel] (its name), not the id.
String? brewFieldValueText(
  AppLocalizations l10n,
  BrewValues v,
  BrewField field, {
  String? grinderLabel,
}) => switch (field.input) {
  BrewInput.grams => switch (v.amountOf(field)) {
    final num grams => l10n.unitGramsDecimal(grams.toDouble()),
    null => null,
  },
  BrewInput.celsius => switch (v.amountOf(field)) {
    final num degrees => l10n.unitCelsius(degrees.round()),
    null => null,
  },
  BrewInput.grinder => v.grinderId == null ? null : grinderLabel,
  BrewInput.text => grindValueText(l10n, v),
  BrewInput.timer => null,
};
