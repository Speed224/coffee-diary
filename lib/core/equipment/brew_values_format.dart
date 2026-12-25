import '../db/app_database.dart';
import '../l10n/l10n.dart';
import 'brew_field.dart';
import 'brew_values.dart';
import 'grind_scale.dart';

/// Ratio as `1:2` text, rounded to one decimal.
String brewRatioText(AppLocalizations l10n, double ratio) =>
    l10n.brewRatioValue((ratio * 10).round() / 10);

/// [text] (the value [clicks] as shown) followed by what the dial reads, e.g.
/// `30 clicks (0.6.0)`; [text] alone without a [notation].
String withDialText(String text, num clicks, DialNotation? notation) {
  final dial = dialText(clicks, notation);
  return dial == null ? text : '$text ($dial)';
}

/// One-line summary of [v], e.g. `18 g · 36 g · 1:2 · 93 °C · Niche 15`.
///
/// The [brewValuesParts] joined by ` · `.
String brewValuesSummary(
  AppLocalizations l10n,
  BrewValues v, {
  RatioBasis? basis,
  Grinder? grinder,
}) => brewValuesParts(l10n, v, basis: basis, grinder: grinder).join(' · ');

/// The parts of [brewValuesSummary]: dose, water, yield, ratio, temperature,
/// grinder and grind setting; missing ones are skipped.
///
/// The ratio appears when [basis] is given and computable (rounded to one
/// decimal); the [grinder]'s name and the grind setting share the last part.
List<String> brewValuesParts(
  AppLocalizations l10n,
  BrewValues v, {
  RatioBasis? basis,
  Grinder? grinder,
}) {
  final ratio = basis == null ? null : brewRatio(v, basis);
  final grind = [
    grinder?.name,
    grindValueText(l10n, v, grinder: grinder),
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
/// set. Numbers are formatted by [l10n]; the clicks carry the dial text of
/// [grinder] when it has a notation.
String? grindValueText(
  AppLocalizations l10n,
  BrewValues v, {
  Grinder? grinder,
}) {
  final clicks = v.grindClicks;
  final rpm = v.grindRpm;
  final parts = <String>[
    if (clicks != null)
      withDialText(l10n.unitClicks(clicks), clicks, grinder?.dialNotation),
    if (rpm != null) l10n.unitRpm(rpm),
    ?v.grindSetting,
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// Display text of [field] in [v] (`18 g`, `93 °C`, a grind setting), or null
/// when there is no value or the field is a timer phase.
///
/// The grinder shows the name of [grinder], not the id.
String? brewFieldValueText(
  AppLocalizations l10n,
  BrewValues v,
  BrewField field, {
  Grinder? grinder,
}) => switch (field.input) {
  BrewInput.grams => switch (v.amountOf(field)) {
    final num grams => l10n.unitGramsDecimal(grams.toDouble()),
    null => null,
  },
  BrewInput.celsius => switch (v.amountOf(field)) {
    final num degrees => l10n.unitCelsius(degrees.round()),
    null => null,
  },
  BrewInput.grinder => v.grinderId == null ? null : grinder?.name,
  BrewInput.text => grindValueText(l10n, v, grinder: grinder),
  BrewInput.timer => null,
};
