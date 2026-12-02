import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../db/app_database.dart';
import '../l10n/l10n.dart';
import 'water_params.dart';
import 'water_values.dart';

// Every screen formats a water through these helpers (ADR-0039): list, form
// readout, brew detail, share card and the label review chips.

/// The icon used for waters everywhere.
const IconData waterIcon = Icons.water_drop_outlined;

/// The localized type of a water.
String waterKindLabel(AppLocalizations l10n, WaterKind kind) =>
    l10n.waterKind(kind.name);

/// The localized name of an analysis value.
String waterParamLabel(AppLocalizations l10n, WaterParam p) =>
    l10n.waterParam(p.name);

/// [v] as typed in the form: up to 2 decimals, no unit (`39,8` in Italian).
String waterDigits(String locale, double v) =>
    NumberFormat('0.##', locale).format(v);

/// [v] with its unit: `39.8 mg/L`, or `7.62` for pH.
String formatWaterValue(
  AppLocalizations l10n,
  String locale,
  WaterParam p,
  double v,
) {
  final digits = waterDigits(locale, v);
  return p.isPh ? digits : l10n.unitMgPerLValue(digits);
}

String _whole(String locale, double v) => NumberFormat('0', locale).format(v);

String _oneDecimal(String locale, double v) =>
    NumberFormat('0.0', locale).format(v);

/// The short facts of a water that exist: `TDS 150 mg/L`, `Hardness 11.8 °f`,
/// `Alkalinity 105 mg/L CaCO₃`.
List<String> waterFacts(AppLocalizations l10n, String locale, Water w) {
  final v = w.values;
  final tds = v[WaterParam.tds];
  final hardness = waterHardness(v);
  final alkalinity = waterAlkalinity(v);
  return [
    if (tds != null) l10n.waterTds(waterDigits(locale, tds)),
    if (hardness != null)
      l10n.waterHardnessShort(_oneDecimal(locale, frenchDegrees(hardness))),
    if (alkalinity != null) l10n.waterAlkalinity(_whole(locale, alkalinity)),
  ];
}

/// The derived values of [v] that are computable, in full: hardness in mg/L
/// CaCO₃ and °f, alkalinity in mg/L CaCO₃ (the form readout).
List<String> waterDerived(AppLocalizations l10n, String locale, WaterValues v) {
  final hardness = waterHardness(v);
  final alkalinity = waterAlkalinity(v);
  return [
    if (hardness != null)
      l10n.waterHardness(
        _whole(locale, hardness),
        _oneDecimal(locale, frenchDegrees(hardness)),
      ),
    if (alkalinity != null) l10n.waterAlkalinity(_whole(locale, alkalinity)),
  ];
}

/// List subtitle of a water: brand, type and the first two facts.
String waterSubtitle(AppLocalizations l10n, String locale, Water w) => [
  ?w.brand,
  waterKindLabel(l10n, w.kind),
  ...waterFacts(l10n, locale, w).take(2),
].join(' · ');

/// One line naming a water and its first two facts (brew detail, share
/// card): `Aurora · TDS 158 mg/L · Hardness 11.8 °f`.
String waterLine(AppLocalizations l10n, String locale, Water w) =>
    [w.name, ...waterFacts(l10n, locale, w).take(2)].join(' · ');
