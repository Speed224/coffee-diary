# R5 — Water conductivity, preset waters and the coffee judgement (spec)

Owner: **Arturo** · Branch `feat/r5-water` (off `main` 2f53498, rc.8, schema **v10**) · **ADR-0040** (schema
**v11**; supersedes the "no built-in waters" point of ADR-0039) · builds on ADR-0039 (waters), ADR-0038
(`sortOrder`), ADR-0024 (label words as data), ADR-0010/0020 (export, import), ADR-0008 (deterministic ids).

Source: owner test of rc.8, 2026-12-02. He sent a table of 12 Italian bottled waters with their label
values, a conductivity column, a "Tester (stima)" column (about half the conductivity) and a "Giudizio"
column. He asked for three things: (1) conductivity as a value, (2) these waters ready in the app for
everyone, (3) a judgement of each water for coffee, with a "?" that explains it. Details filled in by the
architect are marked *(architect)* and go on the owner verification list (§9).

## 0. Decisions

| # | Decision |
|---|---|
| WP1 | **Conductivity** (owner): a new optional value, electrical conductivity in **µS/cm** ("Conducibilità elettrica specifica a 20 °C" on Italian labels). *(architect)* Stored as printed. The reference temperature (20 °C or 25 °C) is not stored or converted. 0–20,000, up to 2 decimals. In the form it is a full-width field after pH, not under "Other minerals". |
| WP2 | **TDS meter estimate** (owner: "Tester (stima)"): derived and never stored. **conductivity × 0.5**, whole number, "ppm". Pen TDS meters measure conductivity and convert it with a fixed factor; cheap meters usually use about 0.5 (the NaCl scale; "442" meters use about 0.65–0.7). The owner's table uses 0.5. Shown in the form readout. It is **not** the dry residue and is **not** used by the judgement. |
| WP3 | **Label reading** reads conductivity: names in IT, EN, DE, FR (+ ES, PT, as for the other values), unit µS/cm. The temperature after the name ("a 20 °C", "at 25 °C", "bei 20 °C") is skipped, as it already is for the dry residue. mS/cm is not converted (ignored). |
| WP4 | **12 preset waters** (owner table, §2.4) for every user. Nothing is downloaded: the data is compiled into the app. They are **ordinary rows**: the user can edit, archive, delete and reorder them. They are exported like any water. |
| WP5 | *(architect)* **Stable ids** `water:<key>` (e.g. `water:levissima`) and the fixed timestamp `builtInTimestamp`. Two devices seed the same rows, so a merge import never duplicates them. A user edit is newer and wins a merge. |
| WP6 | *(architect)* Name = the brand as the owner wrote it ("Levissima", "Sant'Anna"). **Brand null**, so the list does not say "Levissima · Levissima". Type **Bottled**. Notes null. |
| WP7 | **Seeded once** (owner): a new install seeds them when the DB is created. An existing install seeds them in the v10 → v11 migration. A preset is **skipped when any water already has the same name** (case-insensitive, trimmed, typographic apostrophes equal to `'`, archived waters included). They are **never re-seeded**: not at app start, not after a delete, not after an import. |
| WP8 | **Order** (owner): after the user's own waters, in the table order. *(architect)* Waters the user adds later go at the end of the list, after the presets (ADR-0038 rule). The user can drag them. |
| WP9 | *(architect)* **Label values change** with every new analysis. The form of a preset water shows a hint: the values come from the bottle label and change, so check your bottle. The "?" sheet says the same. |
| WP10 | *(architect)* **Old backups:** importing a v10 file adds no presets. A **merge** keeps the device's presets. A **replace** leaves only the file's waters, which is the same as a user who deleted them. A v11 backup carries the presets like any water. **Merge reconciles untouched presets** (ADR-0040 amendment, round-5 review): after merging a v11+ file, a device preset that is untouched (content equal to the compiled data, not judged by `updatedAt`), used by no brew, and either missing from the file or named like a file water with another id (`waterNameKey`) is deleted. The import sheet's Replace hint recommends Replace for restoring onto a new phone. |
| WP11 | **Coffee judgement** (owner "Giudizio"): computed from the values and never stored. Levels: **Excellent · Good · Light · Only for blending · Not recommended** (IT **Ottima · Buona · Leggera · Solo nei mix · No**), plus **Not enough data**. |
| WP12 | *(architect)* **The rule** (§2.6): three measures, each rounded to whole mg/L: total hardness as CaCO₃, alkalinity as CaCO₃ and TDS. Each measure gets a level from fixed ranges anchored on the SCA water standard. **The water gets the worst level.** The rule needs **at least two of the three** measures, otherwise "Not enough data". pH, sodium, the other minerals and conductivity are not used. It reproduces the owner's 12 verdicts (§2.6.3). |
| WP13 | **Where it shows** (owner): (a) the water form, as a "For coffee" chip with a **"?"** button under the derived values, updated live; (b) the waters list, as a compact chip at the end of the row (short label); (c) the water picker in the brew form, as a second line under each water. The "?" opens a sheet: the water's three measures and their levels, the ranges, what each level means, why, the sources, and that it is guidance for filter and espresso brewing. |
| WP14 | Not in R5: verdict on the share card, brew detail or stats; a verdict per brew method (espresso vs filter); converting conductivity between 20 °C and 25 °C; reading µS/cm from a TDS meter photo; a "restore preset waters" action. |

## 1. Dependencies, permissions, assets
None. No network: the preset values are Dart constants.

## 2. Data (Sergio, S1)

### 2.1 Units and the conductivity param — `lib/core/equipment/water_params.dart` (pure Dart)
```dart
/// The unit of a water value. Not persisted.
enum WaterUnit { mgPerL, none, microSiemensPerCm }

enum WaterParam {
  tds, calcium, magnesium, bicarbonate,
  ph(unit: WaterUnit.none),
  conductivity(unit: WaterUnit.microSiemensPerCm),   // NEW: after pH, advanced == false
  sodium(advanced: true), potassium(advanced: true), chloride(advanced: true),
  sulfate(advanced: true), nitrate(advanced: true);

  const WaterParam({this.advanced = false, this.unit = WaterUnit.mgPerL});
  final bool advanced;
  final WaterUnit unit;
  bool get isPh => this == ph;
  double get min => 0;
  double get max => isPh ? 14 : 20000;   // conductivity 0–20,000 µS/cm
  int get decimals => 2;
}
```
- `checkWaterValues` is unchanged. It covers conductivity through the enum limits (the "range check" of WP1).
- New derived value next to hardness and alkalinity:
  ```dart
  /// Pen TDS meters convert conductivity with about this factor (NaCl scale; WP2).
  const double tdsMeterFactor = 0.5;

  /// What a pen TDS meter would read (ppm ≈ mg/L), or null without conductivity.
  double? waterTdsMeterEstimate(WaterValues v);   // conductivity * tdsMeterFactor
  ```
- Callers that used `isPh` to choose a unit switch on `unit` instead (form suffix, `formatWaterValue`).
  `isPh` stays for the range only.

### 2.2 Column mapping — `water_values.dart`
Both exhaustive switches gain `WaterParam.conductivity => conductivityUsCm` /
`c.copyWith(conductivityUsCm: x)`. This file is still the only place that maps params to columns.

### 2.3 Schema v11 — `lib/core/db/` (ADR-0040)
- `tables/waters_table.dart`: `/// Electrical conductivity, µS/cm (as printed, usually at 20 °C).
  RealColumn get conductivityUsCm => real().nullable()();`. Declare it after `ph` (SQL column order of an
  added column is the end anyway; the export key order follows the declaration).
- `app_database.dart`: `latestSchemaVersion = 11`;
  ```dart
  onCreate: (m) async {
    await m.createAll();
    if (_seedPresetWaters) await _seedPresets();
  },
  ...
  from10To11: (m, schema) async {
    await m.addColumn(schema.waters, schema.waters.conductivityUsCm);
    await _seedPresets();
  },
  ```
  **Not** in `beforeOpen`. That would re-seed after every delete (WP7).
- Constructor: `AppDatabase(super.executor, {bool seedPresetWaters = true})` and
  `AppDatabase.inMemory({bool seedPresetWaters = true})`. The flag only affects `onCreate`. The app always
  seeds. `test/helpers/test_db.dart` `createTestDb({bool presetWaters = false})` passes it, so tests of other
  features keep an empty waters table. Migration tests use the default (`true`).
- `_seedPresets()` uses **raw SQL with a fixed column list**, like `_seedSortOrders`. The generated `waters`
  table of a later version may have more columns than v11, and a migration step must still run against v11:
  1. `SELECT name, sort_order FROM waters`. `taken = {waterNameKey(name)}`,
     `next = (max sort_order) + 1`, or 0 when there are none.
  2. For each `PresetWater` in declaration order whose `waterNameKey(label)` is not taken:
     `INSERT INTO waters (id, created_at, updated_at, name, brand, kind, tds_mg_l, calcium_mg_l,
     magnesium_mg_l, bicarbonate_mg_l, ph, conductivity_us_cm, sodium_mg_l, potassium_mg_l, chloride_mg_l,
     sulfate_mg_l, nitrate_mg_l, notes, sort_order, archived) VALUES (...) ON CONFLICT(id) DO NOTHING`.
     Use `id = presetWaterId(p)`, timestamps `Variable<DateTime>(builtInTimestamp)` (drift writes them as ISO
     text, like every date), brand and notes NULL, kind `'bottled'`, archived 0 and `sort_order = next++`.
     Absent values are bound as NULL.
- Run `dart run drift_dev make-migrations`. Commit `drift_schemas/app_database/drift_schema_v11.json` and the
  generated test files.
- AC: a fresh DB has the 12 presets with `sort_order` 0–11. Reopening adds none. After deleting one and
  reopening, 11 are left. A migrated v10 DB keeps every row and value, has `conductivity_us_cm` NULL on old
  rows, and gets the presets after its own waters, minus the same-name skips. The fresh and migrated schemas
  validate equal.

### 2.4 Preset data — `lib/core/equipment/preset_waters.dart` (new, **pure Dart**)
```dart
/// The bottled waters every install starts with (ADR-0040, owner table 2026-12-02).
/// Values are the bottle labels as of 2026; they change with each analysis.
enum PresetWater {
  levissima('Levissima', {WaterParam.tds: 88, WaterParam.bicarbonate: 58, ...}),
  ...;
  const PresetWater(this.label, this.values);
  final String label;          // stored as the name; brand names are not translated
  final WaterValues values;
}

/// `water:<enum name>` (ADR-0008 id shape; ordinary rows, ADR-0040).
String presetWaterId(PresetWater p) => builtInId('water', p.name);

/// True for an id that was seeded from [PresetWater] (shows the "check your bottle" hint, WP9).
bool isPresetWaterId(String id);

/// The key used to compare water names: trimmed, lower case, inner spaces collapsed,
/// ’ ‘ ` ´ written as '.
String waterNameKey(String name);
```
The data, in declaration (seed) order. mg/L, conductivity in µS/cm, "—" = absent (n.d.):

| Enum (`id` = `water:<enum>`) | label | tds | bicarbonate | calcium | magnesium | sodium | conductivity |
|---|---|---|---|---|---|---|---|
| `levissima` | Levissima | 88 | 58 | 23.1 | 1.8 | 2.1 | 135 |
| `panna` | Panna | 143 | 107 | 32.3 | 6.7 | 7.0 | 225 |
| `fiuggi` | Fiuggi | 150 | — | 25.0 | 7.8 | 8.1 | 210 |
| `puraDiRoccia` | Pura di Roccia | 53 | 32 | 9.3 | 2.4 | 2.6 | 67 |
| `sanBernardo` | San Bernardo | 36 | 36 | 11.7 | 0.6 | 1.0 | 58 |
| `santAnna` | Sant'Anna | 22 | 12.5 | 3.3 | — | 1.5 | 25 |
| `lauretana` | Lauretana | 14 | 4.9 | 1.0 | 0.4 | 0.9 | 15 |
| `rocchetta` | Rocchetta | 176 | 185 | 55.9 | 4.0 | 4.2 | 323 |
| `sanBenedetto` | San Benedetto | 273 | 300 | 49.8 | 28.5 | 5.9 | 420 |
| `consilia` | Consilia | 289 | 230 | 82.7 | 10.7 | 3.2 | 453 |
| `boario` | Boario | 565 | 300 | 120 | 40 | 4.9 | 745 |
| `fonteEssenziale` | Fonte Essenziale | 2430 | 259 | 520 | 99 | 15.5 | 2200 |

pH, potassium, chloride, sulfate and nitrate are absent for all 12 (the owner's table has none). The label
uses an ASCII apostrophe. A data test pins: every value passes `checkWaterValues`, the 12 ids and labels are
unique, and no two labels share a `waterNameKey`.

### 2.5 Export, import — `lib/core/export/` (ADR-0010, ADR-0020)
- `waters` rows gain `conductivityUsCm` (number or null). `checkWater` is unchanged: `checkWaterValues` covers
  it, and a value out of range gives `invalidData`.
- `export_migrations.dart`: `10: _same, // v11 added waters.conductivityUsCm (null in v10); presets are not
  added to old files (ADR-0040)`.
- Fixture `test/fixtures/export/v10.json` (hand-written v10 file): one water with all ten v10 values and
  `kind: "tap"`, one archived water, a grinder, a method, a bag and a brew with `waterId`.
- The preset rows are ordinary rows. They need no registry entry. The one import rule is the merge
  reconciliation of untouched presets (WP10, `Importer._dropUntouchedPresets`). A backup round trip is
  unchanged (byte-identical `data.json`). Neither the TDS meter estimate nor the judgement is exported
  (both are derived).

### 2.6 Coffee judgement — `lib/core/equipment/water_judgement.dart` (new, **pure Dart**)
```dart
/// The coffee-brewing level of a water. Declaration order = severity (worst last).
enum WaterVerdict { excellent, good, light, onlyForBlending, notRecommended }

/// A measure the judgement uses, with its ranges (ADR-0040).
enum WaterMetric {
  hardness([(16, WaterVerdict.onlyForBlending), (49, WaterVerdict.light),
            (85, WaterVerdict.excellent), (150, WaterVerdict.good)]),
  alkalinity([(9, WaterVerdict.onlyForBlending), (29, WaterVerdict.light),
              (75, WaterVerdict.excellent), (120, WaterVerdict.good)]),
  tds([(29, WaterVerdict.onlyForBlending), (74, WaterVerdict.light),
       (250, WaterVerdict.excellent)]);

  const WaterMetric(this.bands);

  /// Ascending inclusive upper bounds in whole mg/L, from 0. Above the last: notRecommended.
  final List<(int, WaterVerdict)> bands;

  /// True when the value is "as CaCO₃" (hardness, alkalinity); TDS is plain mg/L.
  bool get asCaCO3 => this != tds;

  /// The unrounded value of this measure for [v], or null when it cannot be computed.
  double? of(WaterValues v);   // waterHardness(v) · waterAlkalinity(v) · v[WaterParam.tds]

  /// The level of a rounded value.
  WaterVerdict levelOf(int value);
}

/// Fewer measures than this → "Not enough data".
const int minJudgedMetrics = 2;

class WaterJudgement {
  /// The rounded value (`double.round()`) of every measure that can be computed, in WaterMetric order.
  final Map<WaterMetric, int> values;
  /// The level of each value in [values].
  Map<WaterMetric, WaterVerdict> get levels;
  /// The worst level, or null when fewer than [minJudgedMetrics] measures exist.
  WaterVerdict? get verdict;
}

WaterJudgement judgeWater(WaterValues v);
```
Hardness needs both calcium and magnesium (ADR-0039). A missing value is **unknown, not zero**. A label "n.d."
means "not determined", and a user who leaves Mg blank has not measured it. So a water missing one value is
judged on the other two measures (WP12).

#### 2.6.1 The ranges (whole mg/L, inclusive)
| Level | Hardness as CaCO₃ | Alkalinity as CaCO₃ | TDS (dry residue 180 °C) |
|---|---|---|---|
| Only for blending | 0–16 | 0–9 | 0–29 |
| Light | 17–49 | 10–29 | 30–74 |
| Excellent | 50–85 | 30–75 | 75–250 |
| Good | 86–150 | 76–120 | — |
| Not recommended | 151 or more | 121 or more | 251 or more |

TDS has no "Good" band. Inside the SCA acceptable range it does not lower the verdict, and outside it the
verdict comes from the other rows.

#### 2.6.2 Why these numbers (anchors; the boundaries are this app's choice)
- **SCA (SCAA) Water Standard** for brewing coffee: TDS target 150 mg/L, acceptable 75–250. Calcium hardness
  target 68 mg/L as CaCO₃, acceptable 17–85. Total alkalinity at or near 40 mg/L as CaCO₃. pH 7.0
  (6.5–7.5). Sodium at or near 10 mg/L.
  - Hardness: "Only for blending" is below the SCA minimum (17). "Excellent" 50–85 runs from a little under the
    68 target up to the SCA maximum. "Good" is above the SCA maximum but still brews well, with a heavier cup
    and more scale. Above 150, about 1.75 × the SCA maximum, the water is not recommended. We apply the SCA
    *calcium* range to *total* hardness (Ca + Mg) because magnesium extracts too (Hendon et al.).
  - Alkalinity: "Excellent" 30–75 is a band around the SCA 40 target. Above 120, about three times the target,
    the buffering flattens the cup. Below 10 the acids of the coffee are left almost unbuffered.
  - TDS: "Excellent" is the SCA acceptable range, 75–250. "Light" is below it. Under 30 the water is almost
    without minerals.
- **Hendon, Colonna-Dashwood & Colonna-Dashwood, "The role of dissolved cations in coffee extraction",
  J. Agric. Food Chem. 62 (2014)**, and **M. Colonna-Dashwood & C. H. Hendon, "Water for Coffee" (2015)**.
  Magnesium and calcium bind flavour compounds and help extraction, magnesium the most. Bicarbonate buffers
  the coffee's acids: too much alkalinity flattens the cup and makes it chalky, too little leaves it sour and
  harsh.
- **L. Navarini & D. Rivetti, "Water quality for Espresso coffee", Food Chemistry 122 (2010) 424–428**: for
  espresso, hardness and alkalinity change the cup, and hardness also forms scale in the machine.
- Not used: pH, because in bottled water it follows the bicarbonate and CO₂, and the alkalinity is what
  buffers the cup. Sodium and the other minerals, because their effect at label levels is small next to
  hardness and alkalinity. Conductivity, because it duplicates TDS. Not inventing a weight for them keeps the
  rule readable in one table.

#### 2.6.3 The owner's 12 waters (fixtures for `water_judgement_test.dart`)
H = 2.497·Ca + 4.118·Mg, A = 0.8202·HCO₃, T = TDS, all as mg/L. The values in brackets are rounded; levels are
H/A/T.

| Water | H exact (rounded) · °f | A exact (rounded) | T | Levels H / A / T | **Verdict** | Owner | Meter ≈ |
|---|---|---|---|---|---|---|---|
| Levissima | 65.09 (65) · 6.5 | 47.57 (48) | 88 | Exc / Exc / Exc | **Excellent** | Ottima ✓ | 68 |
| Panna | 108.24 (108) · 10.8 | 87.76 (88) | 143 | Good / Good / Exc | **Good** | Buona ✓ | 113 |
| Fiuggi | 94.55 (95) · 9.5 | — | 150 | Good / — / Exc | **Good** (2 measures) | Buona ✓ | 105 |
| Pura di Roccia | 33.11 (33) · 3.3 | 26.25 (26) | 53 | Light / Light / Light | **Light** | Leggera ✓ | 34 |
| San Bernardo | 31.69 (32) · 3.2 | 29.53 (30) | 36 | Light / Exc / Light | **Light** | Leggera ✓ | 29 |
| Sant'Anna | — (Mg n.d.) | 10.25 (10) | 22 | — / Light / Blend | **Only for blending** (2 measures) | Solo nei mix ✓ | 13 |
| Lauretana | 4.14 (4) · 0.4 | 4.02 (4) | 14 | Blend / Blend / Blend | **Only for blending** | Solo nei mix ✓ | 8 |
| Rocchetta | 156.05 (156) · 15.6 | 151.74 (152) | 176 | No / No / Exc | **Not recommended** | No ✓ | 162 |
| San Benedetto | 241.71 (242) · 24.2 | 246.06 (246) | 273 | No / No / No | **Not recommended** | No ✓ | 210 |
| Consilia | 250.56 (251) · 25.1 | 188.65 (189) | 289 | No / No / No | **Not recommended** | No ✓ | 227 |
| Boario | 464.36 (464) · 46.4 | 246.06 (246) | 565 | No / No / No | **Not recommended** | No ✓ | 373 |
| Fonte Essenziale | 1706.12 (1706) · 170.6 | 212.43 (212) | 2430 | No / No / No | **Not recommended** | No ✓ | 1100 |

The "Meter ≈" column is conductivity × 0.5, shown as a whole number (the exact half: 67.5, 112.5, 105, 33.5,
29, 12.5, 7.5, 161.5, 210, 226.5, 372.5, 1100). Rocchetta is in the SCA TDS range, but its alkalinity alone
makes it "Not recommended". A TDS-only rule could not reproduce the table, so the rule uses three measures.

## 3. Label reading (Sergio, S3) — `lib/features/scan/data/`

### 3.1 Words — `label_water_words.dart`
- `waterNames[WaterParam.conductivity]`: `conducibilità`, `conduttività`, `conductivity`, `conductance`,
  `leitfähigkeit`, `conductivité`, `conductividad`, `condutividade`. Single nouns are enough. The value is the
  first number after the name, so "elettrica specifica a 20 °C" between the name and the value is passed over.
- Units become data per unit. This replaces `massUnits`:
  ```dart
  /// Units allowed after a value, by the param's unit (lower case).
  const Map<WaterUnit, List<String>> unitWords = {
    WaterUnit.mgPerL: ['mg/l', 'mg', 'ppm'],
    WaterUnit.microSiemensPerCm: ['µs/cm', 'μs/cm', 'us/cm', 'µs', 'μs', 'us cm'],
  };
  /// Units after a number that make it a value of no param (temperatures, mS/cm, %, hardness degrees).
  const List<String> otherUnits = ['°c', '°f', '°', 'ms/cm', '%'];
  ```
  (`µ` U+00B5 and `μ` U+03BC both appear in OCR output.)

### 3.2 Rule 4 change — `label_water.dart` `_valueIn(text, param)`
In the text after a hit, the value is the first number that is followed by nothing, or by one of
`unitWords[param.unit]`. A number followed by an `otherUnits` word, by a `_bareCelsius` letter, or by a word
of **another** unit's list is skipped, and the search goes on. pH (`WaterUnit.none`) accepts no unit word. So:
- "Conducibilità elettrica specifica a 20°C 231 µS/cm" → 20 (°C) skipped → 231 (µS) accepted.
- "Residuo fisso a 180 °C 231 µS/cm" → no TDS: µS is not a mass unit.
- "Calcio 39,8 mg/l" is unchanged.

Every other rule is unchanged (normalize, hits, absorbed formulas, same row, thousands, plausible range).

### 3.3 Label samples (add to `label_water_test.dart`)
- Sample A (r4 §3.5) now also reads **conductivity 231** from its line "Conducibilità elettrica specifica a
  20°C 231 µS/cm". Update its expectations (11 readings). Do the same for any real-label fixture in
  `label_real_labels_test.dart` that has a conductivity line.
- F-table changes and new rows:

| Line | Expect |
|---|---|
| `Conducibilità elettrica specifica a 20 °C 231 µS/cm` | conductivity 231 |
| `Conducibilità 410 µS/cm` (was "nothing" in r4) | conductivity 410 |
| `Conductivity at 25 °C: 410 μS/cm` (Greek mu) | conductivity 410 |
| `Elektrische Leitfähigkeit bei 20 °C 650 µS/cm` | conductivity 650 |
| `Conductivité à 25°C : 1.250 µS/cm` | conductivity 1250 |
| `Conducibilità elettrica specifica χ20 231 uS/cm` | conductivity 231 (χ20 touches a letter, so it is not a number) |
| `Conducibilità elettrica (µS/cm a 20 °C) 231` | conductivity 231 |
| `Conducibilità 0,45 mS/cm` | nothing |
| `Residuo fisso a 180 °C 231 µS/cm` | no tds |
| `Durezza totale 21 °F` | nothing (unchanged) |

- The words data test: "conducibilita" is removed from the "matches nothing" list, and it now folds only to
  conductivity (the "no name of one param folds to another's" check covers it).

## 4. UI

### 4.1 Kit (Dario, D1) — `lib/core/ui/`
- `choice_sheet.dart`: `showChoiceSheet` gains `String? Function(T)? subtitleOf` and passes it through to the
  sheet view, which already supports it for `showPickSheet`. No other change.
- DESIGN.md: the verdict chip (a `StatusChip`; tones in §4.2) and the judgement sheet layout (§4.4).

### 4.2 Labels — `lib/core/equipment/water_labels.dart` (Sergio, S2)
- `formatWaterValue`: `switch (p.unit)` → `unitMgPerLValue` · bare digits · `unitMicroSiemensValue`.
  `String? waterUnitLabel(AppLocalizations l10n, WaterUnit u)` (`unitMgPerL`, null, `unitMicroSiemensPerCm`)
  for the form suffix.
- `waterDerived` appends `l10n.waterTdsMeter(whole(meter))` when `waterTdsMeterEstimate` is not null.
- `String waterVerdictLabel(l10n, WaterVerdict? v)` (`waterVerdict` select; null → `none`) and
  `String waterVerdictShortLabel(l10n, WaterVerdict v)` (`waterVerdictShort`).
- `StatusTone waterVerdictTone(WaterVerdict? v)`: excellent and good → positive, light → neutral,
  onlyForBlending → warning, notRecommended → danger, null → neutral.
- `String waterMetricLabel(l10n, WaterMetric m)` (`waterMetric` select) and
  `String waterMetricValue(l10n, locale, WaterMetric m, int v)` → `"65 mg/L CaCO₃"` / `"88 mg/L"`
  (`unitMgPerLCaCO3Value` / `unitMgPerLValue`).
- `String? waterPickerSubtitle(l10n, locale, Water w)` = `[verdict full label if judged, first waterFact]`
  joined with ` · `, null when both are missing.

### 4.3 Water form — `lib/features/equipment/ui/water_form_screen.dart` (Sergio, S2)
- `_field`: `suffixText: waterUnitLabel(l10n, p.unit)`.
- Layout: TDS (full width), `FieldPair(calcium, magnesium)`, `FieldPair(bicarbonate, pH)`,
  **conductivity (full width)**, then the readout. "Other minerals" is unchanged.
- When `isPresetWaterId(widget.id)`: under the Analysis header, a `bodySmall` / `onSurfaceVariant` line
  `waterPresetHint` (WP9).
- Readout (same `ListenableBuilder`): the `waterDerived` lines, now with the meter estimate, then one `Row`:
  `Text(waterForCoffee)`, the `StatusChip(label: waterVerdictLabel(judgeWater(_typed).verdict), tone: …)` and
  an `IconButton(Icons.help_outline, tooltip: waterJudgeHelp)` → `showWaterJudgementSheet(context,
  judgeWater(_typed))`. The row is always shown ("Not enough data" teaches what to type).

### 4.4 Judgement sheet — `lib/features/equipment/ui/water_judgement_sheet.dart` (new; Sergio S2, look by Dario)
`Future<void> showWaterJudgementSheet(BuildContext context, WaterJudgement j)` via `showSafeSheet`
(`showDragHandle: true`), scrollable. Content, top to bottom:
1. Title `waterJudgeTitle`.
2. **This water:** the verdict chip, then one line per measure in `j.values`:
   `"${waterMetricLabel} ${waterMetricValue} · ${waterVerdictLabel(level)}"`. When `verdict` is null, the
   `waterVerdictMeaning(none)` text.
3. `waterJudgeIntro`.
4. **Ranges** (`waterJudgeRangesTitle`). Per `WaterMetric`: its label and unit, then one row per band,
   built from `WaterMetric.bands`: `waterRange(from, to)` or `waterRangeAbove(from)` and the level label.
   **The numbers come only from the enum. No threshold appears in an ARB string.**
5. **Levels** (`waterJudgeLevelsTitle`): for each `WaterVerdict` and for none, label + `waterVerdictMeaning`.
6. **Why** (`waterJudgeWhyTitle`): `waterJudgeWhyHardness`, `waterJudgeWhyAlkalinity`, `waterJudgeWhyTds`,
   `waterJudgeNotUsed`, `waterJudgeAnchors`, `waterJudgeTdsMeter(factor)` (factor = `tdsMeterFactor`
   formatted in the locale, "0,5").
7. `waterJudgeBottles` (presets: check your bottle) and **Sources** (`waterJudgeSourcesTitle`,
   `waterJudgeSources`).

### 4.5 Waters list — `waters_screen.dart` (Sergio, S2)
`EntityRow.trailing`: when `judgeWater(w.values).verdict` is not null, a `StatusChip(dense: true, label:
waterVerdictShortLabel, tone: waterVerdictTone)`. No chip for "Not enough data". `subtitleOneLine: true`, so a
long subtitle never pushes the chip.

### 4.6 Water picker — `core/equipment/ordered_item_field.dart`, `water_field.dart` (Sergio, S2)
`OrderedItemField<T>` gains `String? Function(T item)? subtitleOf`, passed to `showChoiceSheet` (null for the
"Not set" option). `WaterField` passes `(w) => waterPickerSubtitle(l10n, locale, w)`. `GrinderField` passes
nothing (unchanged).

## 5. Strings (Dario, D1; EN template + IT)
Numbers are formatted in Dart (`NumberFormat`, the app locale) and passed as Strings.

| Key | EN | IT |
|---|---|---|
| `waterParam` (select, add) | conductivity{Conductivity} | conductivity{Conducibilità elettrica} |
| `unitMicroSiemensPerCm` | µS/cm | µS/cm |
| `unitMicroSiemensValue` ({value}) | {value} µS/cm | {value} µS/cm |
| `unitMgPerLCaCO3Value` ({value}) | {value} mg/L CaCO₃ | {value} mg/L CaCO₃ |
| `waterTdsMeter` ({value}) | TDS meter ≈ {value} ppm | Tester TDS ≈ {value} ppm |
| `waterPresetHint` | Values from the bottle label. They change with each new analysis, so check your bottle. | Valori dall’etichetta della bottiglia. Cambiano a ogni nuova analisi: controlla la tua bottiglia. |
| `waterForCoffee` | For coffee | Per il caffè |
| `waterJudgeHelp` (tooltip) | How is this judged? | Come viene giudicata? |
| `waterVerdict` (select) | excellent{Excellent} good{Good} light{Light} onlyForBlending{Only for blending} notRecommended{Not recommended} other{Not enough data} | excellent{Ottima} good{Buona} light{Leggera} onlyForBlending{Solo nei mix} notRecommended{No} other{Dati insufficienti} |
| `waterVerdictShort` (select) | excellent{Excellent} good{Good} light{Light} onlyForBlending{Blend only} notRecommended{Avoid} other{} | excellent{Ottima} good{Buona} light{Leggera} onlyForBlending{Solo nei mix} notRecommended{No} other{} |
| `waterVerdictMeaning` (select) | excellent{Balanced minerals: extracts well and keeps the acidity bright.} good{A little harder or more alkaline than ideal: a rounder, less acidic cup and more scale.} light{Low in minerals: a clean but thinner cup that can taste sharper.} onlyForBlending{Too soft or too little buffer: it under-extracts and tastes flat or sour. Use it to dilute a harder water.} notRecommended{Too hard, too alkaline or too mineral-rich: a flat, chalky cup and heavy scale in the machine.} other{Enter at least two of: calcium and magnesium, bicarbonate, TDS.} | excellent{Minerali equilibrati: estrae bene e mantiene viva l’acidità.} good{Un po’ più dura o alcalina dell’ideale: tazza più rotonda e meno acida, più calcare.} light{Poco mineralizzata: tazza pulita ma più esile, che può risultare più aspra.} onlyForBlending{Troppo dolce o con troppo poco tampone: estrae poco e dà un caffè piatto o aspro. Usala per diluire un’acqua più dura.} notRecommended{Troppo dura, troppo alcalina o troppo mineralizzata: tazza piatta e gessosa, molto calcare nella macchina.} other{Inserisci almeno due tra: calcio e magnesio, bicarbonati, residuo fisso.} |
| `waterMetric` (select) | hardness{Hardness} alkalinity{Alkalinity} tds{TDS} other{} | hardness{Durezza} alkalinity{Alcalinità} tds{Residuo fisso} other{} |
| `waterRange` ({from}, {to}) | {from}–{to} | {from}–{to} |
| `waterRangeAbove` ({from}) | {from} or more | {from} o più |
| `waterJudgeTitle` | How the water is judged | Come viene giudicata l’acqua |
| `waterJudgeIntro` | A guide for brewing filter coffee and espresso, computed from the values you entered and rounded to whole mg/L. Each measure gets a level from the ranges below; the water gets the worst one. At least two of the three measures are needed. Taste decides. | Una guida per caffè filtro ed espresso, calcolata dai valori inseriti e arrotondata al mg/L. Ogni misura riceve un livello dagli intervalli qui sotto; l’acqua prende il peggiore. Servono almeno due delle tre misure. Decide il gusto. |
| `waterJudgeRangesTitle` | Ranges | Intervalli |
| `waterJudgeLevelsTitle` | Levels | Livelli |
| `waterJudgeWhyTitle` | Why | Perché |
| `waterJudgeWhyHardness` | Hardness (calcium and magnesium, as CaCO₃): these minerals help pull flavour out of the coffee, magnesium most of all. Too little gives a flat, under-extracted cup; too much a heavy cup and scale. | Durezza (calcio e magnesio, come CaCO₃): questi minerali aiutano a estrarre gli aromi del caffè, il magnesio più di tutti. Troppo poca dà una tazza piatta e sottoestratta; troppa una tazza pesante e calcare. |
| `waterJudgeWhyAlkalinity` | Alkalinity (bicarbonate, as CaCO₃) buffers the coffee’s acids. A little keeps the cup balanced; too much flattens the acidity and tastes chalky; too little leaves it sour and harsh. | Alcalinità (bicarbonati, come CaCO₃): tampona gli acidi del caffè. Un po’ mantiene la tazza equilibrata; troppa appiattisce l’acidità e dà un gusto gessoso; troppo poca la lascia aspra e pungente. |
| `waterJudgeWhyTds` | TDS (dry residue at 180 °C) is about the total of the dissolved minerals (part of the bicarbonate is lost at 180 °C): a quick check of how mineral the water is. | Residuo fisso a 180 °C: all’incirca il totale dei minerali disciolti (a 180 °C si perde parte dei bicarbonati), un controllo rapido di quanto è mineralizzata l’acqua. |
| `waterJudgeNotUsed` | pH, sodium, the other minerals and conductivity are not part of the judgement. The pH mostly reflects the bicarbonate and the dissolved CO₂ (sparkling waters have a low pH whatever their minerals). For espresso, hard water also builds scale in the machine: follow the maker’s advice too. | pH, sodio, gli altri minerali e la conducibilità non entrano nel giudizio. Il pH riflette soprattutto i bicarbonati e la CO₂ disciolta (le acque frizzanti hanno un pH basso qualunque siano i loro minerali). Per l’espresso l’acqua dura forma anche calcare nella macchina: segui anche i consigli del produttore. |
| `waterJudgeAnchors` | The ranges are this app’s choice, built around the SCA water standard: TDS 150 mg/L (acceptable 75–250), calcium hardness 68 mg/L CaCO₃ (acceptable 17–85), alkalinity near 40 mg/L CaCO₃, pH 7. | Gli intervalli sono una scelta di questa app, costruita attorno allo standard SCA per l’acqua: residuo fisso 150 mg/L (accettabile 75–250), durezza calcica 68 mg/L CaCO₃ (accettabile 17–85), alcalinità vicina a 40 mg/L CaCO₃, pH 7. |
| `waterJudgeTdsMeter` ({factor}) | TDS meter: pen meters measure conductivity and multiply it by a factor, often {factor} (some meters use 0.65–0.7). The estimate is conductivity × {factor}. It is not the dry residue on the label and is not used in the judgement. | Tester TDS: i tester a penna misurano la conducibilità e la moltiplicano per un fattore, spesso {factor} (alcuni tester usano 0,65–0,7). La stima è conducibilità × {factor}. Non è il residuo fisso dell’etichetta e non entra nel giudizio. |
| `waterJudgeBottles` | Preset waters use the values printed on their labels. Analyses change over time, so check your bottle. | Le acque predefinite usano i valori stampati in etichetta. Le analisi cambiano nel tempo: controlla la tua bottiglia. |
| `waterJudgeSourcesTitle` | Sources | Fonti |
| `waterJudgeSources` | SCA (SCAA), Water Standard for brewing coffee.\nC. H. Hendon, L. Colonna-Dashwood, M. Colonna-Dashwood, “The role of dissolved cations in coffee extraction”, J. Agric. Food Chem. 62 (2014).\nM. Colonna-Dashwood, C. H. Hendon, “Water for Coffee” (2015).\nL. Navarini, D. Rivetti, “Water quality for Espresso coffee”, Food Chemistry 122 (2010). | SCA (SCAA), standard dell’acqua per il caffè.\nC. H. Hendon, L. Colonna-Dashwood, M. Colonna-Dashwood, “The role of dissolved cations in coffee extraction”, J. Agric. Food Chem. 62 (2014).\nM. Colonna-Dashwood, C. H. Hendon, “Water for Coffee” (2015).\nL. Navarini, D. Rivetti, “Water quality for Espresso coffee”, Food Chemistry 122 (2010). |

The SCA numbers in `waterJudgeAnchors` describe the *source*. The app's own thresholds are never in ARB.

## 6. Tasks (order: S1 → D1 ∥ S3 → S2 → T1 → Rita, one round → C1)
| Id | Owner | Scope | Done when |
|---|---|---|---|
| S1 | Sergio | §2: `WaterUnit` + `conductivity`, `tdsMeterFactor`/`waterTdsMeterEstimate`, column mapping, schema v11 + generated files, `preset_waters.dart`, `_seedPresets` (onCreate + step, raw SQL), `seedPresetWaters` flag + test helper, export step 10 + fixture `v10.json`, `water_judgement.dart` | `flutter test test/core test/drift` green |
| D1 | Dario | §4.1 (`showChoiceSheet.subtitleOf`), §5 strings EN+IT, DESIGN note (chip tones, sheet layout) | `flutter analyze` clean, l10n test green |
| S3 | Sergio | §3: conductivity words, `unitWords`/`otherUnits`, rule 4 by unit, updated sample A | `flutter test test/features/scan` green |
| S2 | Sergio | §4.2–4.6: labels, form (field, hint, readout row, "?"), sheet, list chip, picker subtitle | screens work on a 360×640 emulator in EN and IT |
| T1 | Tommaso | §7 | full suite + integration green |
| C1 | Carlo | CHANGELOG, ROADMAP, memory | — |

## 7. Tests (Tommaso; lean, about 15 new cases)
- **Migration** `test/drift/app_database/migration_v10_v11_test.dart`. One v10 DB with three waters: "LEVISSIMA "
  (active, sortOrder 0), "Casa" (sortOrder 1), "Sant’Anna" (typographic apostrophe, archived, sortOrder 2),
  plus a brew on "Casa". Migrate to v11 and check:
  - 10 presets are added (Levissima and Sant'Anna are skipped), with ids `water:<key>`, `sortOrder` 3–12 in
    table order, `builtInTimestamp`, kind bottled, brand null, and the §2.4 values including conductivity.
  - The user rows are unchanged, with conductivity null.
  - The schema validates.

  The generated all-versions loop covers v1..v10 → v11.
- **Seed once** (same file): an `AppDatabase(NativeDatabase(file))` on a temp file (`test/helpers/temp_dir.dart`,
  default flag) has 12 presets in order. Close it and open the same file again: still 12. Delete
  `water:panna`, close, reopen: 11.
- **Export**: the v10 fixture imports (replace). Its waters have `conductivityUsCm` null and no preset is
  added. `Fixtures.everything()`: the "all values" water gains a conductivity, so the round trip covers the
  column. One import with conductivity 20000.01 → `invalidData`. `exportSteps` keys guard → 1..10.
- **Judgement** `test/core/equipment/water_judgement_test.dart`: for every `PresetWater`, the rounded H/A/T
  and the verdict of §2.6.3. This doubles as the preset data test: values pass `checkWaterValues`, ids and
  name keys are unique. Also:
  - TDS only → verdict null.
  - A band-edge check per metric: every `upTo` maps to its own level, `upTo + 1` to the next.
  - `waterTdsMeterEstimate({conductivity: 135})` = 67.5.
  - `waterNameKey(" Sant’Anna ") == waterNameKey("sant'anna")`.
- **Parser**: sample A with conductivity, and the §3.3 rows; the words data test is updated.
- **Widget** (360×640, EN): open the edit form of the seeded Levissima (`createTestDb(presetWaters: true)`).
  Check the preset hint, the "TDS meter ≈ 68 ppm" line and the "Excellent" chip. Tap "?", and the sheet shows
  "Hardness 65 mg/L CaCO₃ · Excellent", the ranges row "151 or more" and the Sources title. One case, no
  IT/theme matrix.
- Existing tests need no change for presets (`createTestDb` keeps them off). Only the parser expectations
  above change.

## 8. Phone-size checks and definition of done
- 360×640, EN and IT: the waters list rows with "Only for blending"/"Solo nei mix" chips, drag handle and menu
  (the title ellipsizes, the chip does not clip); the form readout row and the "?" sheet scroll; the picker
  sheet with two-line tiles.
- DoD: `flutter analyze` clean; full `flutter test` and headless integration green; `make-migrations` +
  `git diff --exit-code` clean; coordinator emulator check: install rc.8 with a water named "Panna", upgrade,
  and see 11 presets after it; fresh install shows 12; judge, "?", edit a preset, delete one, restart, and it
  stays deleted; export + re-import. One Rita round.

## 9. Owner verification (short list)
WP1 conductivity field place and name · WP2 meter estimate wording ("Tester TDS ≈ … ppm") · WP6 name without
brand · WP8 new waters after the presets · WP9 hint text · WP12 ranges (the app's choice, anchored on SCA) ·
WP13 chip places, EN short labels "Blend only" / "Avoid" in the list · the "?" texts in Italian.

## 10. Doc updates
- Done in this branch: ADR-0040; ADR-0039 status line (the "no built-in waters" point is superseded);
  ARCHITECTURE (stack ids row, layout, `waters` row, rules, export format v11); PRODUCT (R5 block, WA14
  superseded); r4-waters WA14 note.
- Tommaso: TESTING.md (`createTestDb(presetWaters:)` note). Dario: DESIGN.md (§4.1). Carlo: CHANGELOG,
  ROADMAP. Rita: CONVENTIONS only if the review finds a new rule.
