import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../db/app_database.dart';
import '../l10n/l10n.dart';
import '../ui/status_chip.dart';
import 'water_judgement.dart';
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

/// [v] with its unit: `39.8 mg/L`, `231 µS/cm`, or `7.62` for pH.
String formatWaterValue(
  AppLocalizations l10n,
  String locale,
  WaterParam p,
  double v,
) {
  final digits = waterDigits(locale, v);
  return switch (p.unit) {
    WaterUnit.mgPerL => l10n.unitMgPerLValue(digits),
    WaterUnit.none => digits,
    WaterUnit.microSiemensPerCm => l10n.unitMicroSiemensValue(digits),
  };
}

/// The form suffix of [u] (`mg/L`, `µS/cm`), or null for no unit.
String? waterUnitLabel(AppLocalizations l10n, WaterUnit u) => switch (u) {
  WaterUnit.mgPerL => l10n.unitMgPerL,
  WaterUnit.none => null,
  WaterUnit.microSiemensPerCm => l10n.unitMicroSiemensPerCm,
};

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
/// CaCO₃ and °f, alkalinity in mg/L CaCO₃, the TDS meter estimate (the form
/// readout).
List<String> waterDerived(AppLocalizations l10n, String locale, WaterValues v) {
  final hardness = waterHardness(v);
  final alkalinity = waterAlkalinity(v);
  final meter = waterTdsMeterEstimate(v);
  return [
    if (hardness != null)
      l10n.waterHardness(
        _whole(locale, hardness),
        _oneDecimal(locale, frenchDegrees(hardness)),
      ),
    if (alkalinity != null) l10n.waterAlkalinity(_whole(locale, alkalinity)),
    if (meter != null) l10n.waterTdsMeter(_whole(locale, meter)),
  ];
}

/// The full coffee judgement label; null = "Not enough data".
String waterVerdictLabel(AppLocalizations l10n, WaterVerdict? v) =>
    l10n.waterVerdict(v?.name ?? 'none');

/// The short coffee judgement label of the waters list.
String waterVerdictShortLabel(AppLocalizations l10n, WaterVerdict v) =>
    l10n.waterVerdictShort(v.name);

/// What a coffee judgement level means; null = "Not enough data".
String waterVerdictMeaning(AppLocalizations l10n, WaterVerdict? v) =>
    l10n.waterVerdictMeaning(v?.name ?? 'none');

/// The chip tone of a coffee judgement level.
StatusTone waterVerdictTone(WaterVerdict? v) => switch (v) {
  WaterVerdict.excellent || WaterVerdict.good => StatusTone.positive,
  WaterVerdict.light || null => StatusTone.neutral,
  WaterVerdict.onlyForBlending => StatusTone.warning,
  WaterVerdict.notRecommended => StatusTone.danger,
};

/// The localized name of a judgement measure.
String waterMetricLabel(AppLocalizations l10n, WaterMetric m) =>
    l10n.waterMetric(m.name);

/// A whole judgement value with its unit: `65 mg/L CaCO₃`, `88 mg/L`.
String waterMetricValue(
  AppLocalizations l10n,
  String locale,
  WaterMetric m,
  int v,
) {
  final digits = NumberFormat('0', locale).format(v);
  return m.asCaCO3
      ? l10n.unitMgPerLCaCO3Value(digits)
      : l10n.unitMgPerLValue(digits);
}

/// Second line of a water in the picker: the verdict when judged and the
/// first fact, or null when both are missing.
String? waterPickerSubtitle(AppLocalizations l10n, String locale, Water w) {
  final verdict = judgeWater(w.values).verdict;
  final parts = [
    if (verdict != null) waterVerdictLabel(l10n, verdict),
    ...waterFacts(l10n, locale, w).take(1),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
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
