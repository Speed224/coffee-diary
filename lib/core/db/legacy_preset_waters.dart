import '../equipment/water_params.dart';
import 'built_ins.dart';

// FROZEN: the preset waters of ADR-0040, used only by the v10 → v11 seed, the
// v13 → v14 step that removes the untouched, unused ones and `exportSteps[13]`
// (ADR-0043). Never edit: an edit would turn untouched presets into "edited"
// ones. The live list is `data/waters.json`.

/// The waters v11–v13 seeded (ADR-0040). Declaration order is the seed order.
enum LegacyPresetWater {
  /// Levissima.
  levissima('Levissima', {
    WaterParam.tds: 88,
    WaterParam.bicarbonate: 58,
    WaterParam.calcium: 23.1,
    WaterParam.magnesium: 1.8,
    WaterParam.sodium: 2.1,
    WaterParam.conductivity: 135,
  }),

  /// Panna.
  panna('Panna', {
    WaterParam.tds: 143,
    WaterParam.bicarbonate: 107,
    WaterParam.calcium: 32.3,
    WaterParam.magnesium: 6.7,
    WaterParam.sodium: 7,
    WaterParam.conductivity: 225,
  }),

  /// Fiuggi (bicarbonate not determined).
  fiuggi('Fiuggi', {
    WaterParam.tds: 150,
    WaterParam.calcium: 25,
    WaterParam.magnesium: 7.8,
    WaterParam.sodium: 8.1,
    WaterParam.conductivity: 210,
  }),

  /// Pura di Roccia.
  puraDiRoccia('Pura di Roccia', {
    WaterParam.tds: 53,
    WaterParam.bicarbonate: 32,
    WaterParam.calcium: 9.3,
    WaterParam.magnesium: 2.4,
    WaterParam.sodium: 2.6,
    WaterParam.conductivity: 67,
  }),

  /// San Bernardo.
  sanBernardo('San Bernardo', {
    WaterParam.tds: 36,
    WaterParam.bicarbonate: 36,
    WaterParam.calcium: 11.7,
    WaterParam.magnesium: 0.6,
    WaterParam.sodium: 1,
    WaterParam.conductivity: 58,
  }),

  /// Sant'Anna (magnesium not determined).
  santAnna("Sant'Anna", {
    WaterParam.tds: 22,
    WaterParam.bicarbonate: 12.5,
    WaterParam.calcium: 3.3,
    WaterParam.sodium: 1.5,
    WaterParam.conductivity: 25,
  }),

  /// Lauretana.
  lauretana('Lauretana', {
    WaterParam.tds: 14,
    WaterParam.bicarbonate: 4.9,
    WaterParam.calcium: 1,
    WaterParam.magnesium: 0.4,
    WaterParam.sodium: 0.9,
    WaterParam.conductivity: 15,
  }),

  /// Rocchetta.
  rocchetta('Rocchetta', {
    WaterParam.tds: 176,
    WaterParam.bicarbonate: 185,
    WaterParam.calcium: 55.9,
    WaterParam.magnesium: 4,
    WaterParam.sodium: 4.2,
    WaterParam.conductivity: 323,
  }),

  /// San Benedetto.
  sanBenedetto('San Benedetto', {
    WaterParam.tds: 273,
    WaterParam.bicarbonate: 300,
    WaterParam.calcium: 49.8,
    WaterParam.magnesium: 28.5,
    WaterParam.sodium: 5.9,
    WaterParam.conductivity: 420,
  }),

  /// Consilia.
  consilia('Consilia', {
    WaterParam.tds: 289,
    WaterParam.bicarbonate: 230,
    WaterParam.calcium: 82.7,
    WaterParam.magnesium: 10.7,
    WaterParam.sodium: 3.2,
    WaterParam.conductivity: 453,
  }),

  /// Boario.
  boario('Boario', {
    WaterParam.tds: 565,
    WaterParam.bicarbonate: 300,
    WaterParam.calcium: 120,
    WaterParam.magnesium: 40,
    WaterParam.sodium: 4.9,
    WaterParam.conductivity: 745,
  }),

  /// Fonte Essenziale.
  fonteEssenziale('Fonte Essenziale', {
    WaterParam.tds: 2430,
    WaterParam.bicarbonate: 259,
    WaterParam.calcium: 520,
    WaterParam.magnesium: 99,
    WaterParam.sodium: 15.5,
    WaterParam.conductivity: 2200,
  });

  const LegacyPresetWater(this.label, this.analysis);

  /// Stored as the name; brand names are not translated.
  final String label;

  /// The label values (absent = not determined). Not `values`: enums
  /// reserve that name.
  final WaterValues analysis;
}

/// `water:<enum name>` (ADR-0008 id shape).
String legacyPresetWaterId(LegacyPresetWater p) => builtInId('water', p.name);

/// The v11–v13 `waters` value columns: param, JSON key, SQL name (frozen).
const List<(WaterParam, String, String)> legacyWaterColumns = [
  (WaterParam.tds, 'tdsMgL', 'tds_mg_l'),
  (WaterParam.calcium, 'calciumMgL', 'calcium_mg_l'),
  (WaterParam.magnesium, 'magnesiumMgL', 'magnesium_mg_l'),
  (WaterParam.bicarbonate, 'bicarbonateMgL', 'bicarbonate_mg_l'),
  (WaterParam.ph, 'ph', 'ph'),
  (WaterParam.conductivity, 'conductivityUsCm', 'conductivity_us_cm'),
  (WaterParam.sodium, 'sodiumMgL', 'sodium_mg_l'),
  (WaterParam.potassium, 'potassiumMgL', 'potassium_mg_l'),
  (WaterParam.chloride, 'chlorideMgL', 'chloride_mg_l'),
  (WaterParam.sulfate, 'sulfateMgL', 'sulfate_mg_l'),
  (WaterParam.nitrate, 'nitrateMgL', 'nitrate_mg_l'),
];

/// The preset seeded with [id], or null.
LegacyPresetWater? legacyPresetOf(String id) {
  for (final p in LegacyPresetWater.values) {
    if (legacyPresetWaterId(p) == id) return p;
  }
  return null;
}

/// Whether [row] (a water's export JSON keys; absent = null) still holds
/// exactly what its preset seeded, sort order aside, and is not archived:
/// the untouched test of the v13 → v14 step and `exportSteps[13]`.
bool isUntouchedLegacyPreset(Map<String, Object?> row) {
  final p = legacyPresetOf('${row['id']}');
  if (p == null ||
      row['name'] != p.label ||
      row['brand'] != null ||
      (row['kind'] ?? WaterKind.bottled.name) != WaterKind.bottled.name ||
      row['notes'] != null ||
      (row['archived'] == true || row['archived'] == 1)) {
    return false;
  }
  for (final (param, json, _) in legacyWaterColumns) {
    final value = row[json];
    final want = p.analysis[param];
    if (value is! num? || value?.toDouble() != want) return false;
  }
  return true;
}
