import '../db/built_ins.dart';
import 'water_params.dart';

// The preset waters (ADR-0040). Pure Dart: the DB seeder, the form hint and
// the tests read it. The rows are ordinary waters once seeded.

/// The bottled waters every install starts with (ADR-0040, owner table
/// 2026-12-02). Values are the bottle labels as of 2026; they change with
/// each analysis. Declaration order is the seed order.
enum PresetWater {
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

  const PresetWater(this.label, this.analysis);

  /// Stored as the name; brand names are not translated.
  final String label;

  /// The label values (absent = not determined). Not `values`: enums
  /// reserve that name.
  final WaterValues analysis;
}

const String _namespace = 'water';

/// The first schema version that seeds the presets: from it on, a backup
/// carries the presets the user kept (ADR-0040).
const int presetWatersSchemaVersion = 11;

/// `water:<enum name>` (ADR-0008 id shape; ordinary rows, ADR-0040).
String presetWaterId(PresetWater p) => builtInId(_namespace, p.name);

final Set<String> _presetIds = {
  for (final p in PresetWater.values) presetWaterId(p),
};

/// True for an id that was seeded from [PresetWater] (shows the "check your
/// bottle" hint).
bool isPresetWaterId(String id) => _presetIds.contains(id);

final RegExp _apostrophes = RegExp('[’‘`´]');
final RegExp _spaces = RegExp(r'\s+');

/// The key used to compare water names: trimmed, lower case, inner spaces
/// collapsed, ’ ‘ ` ´ written as '.
String waterNameKey(String name) => name
    .trim()
    .toLowerCase()
    .replaceAll(_apostrophes, "'")
    .replaceAll(_spaces, ' ');
