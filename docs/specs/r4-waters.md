# R4 — Waters (spec)

Owner: **Arturo** · Branch `feat/r4-water` (off `main` d282841, schema **v9**) · **ADR-0039** (waters, schema
**v10**) · builds on ADR-0011, ADR-0012, ADR-0023/0024 (OCR, label reading), ADR-0035, ADR-0038 (`sortOrder`),
ADR-0010/0020 (export, import).

Source: owner request 2026-12-02 (round 4): "Add a section like brew methods/grinders for WATERS: brand and
water parameters (residuo fisso at 180 °C, minerals). Read the labels with OCR too." Confirmed by the owner:
the water is chosen in every brew like the grinder, and it shows in the diary, the share card and the stats
filters. Details filled in by the architect are marked *(architect)* and go on the owner verification list (§9).

Parallel branches: `feat/r4-stats` changes the stats period options and the filters button
(`stats_filters.dart`, `stats_format.dart`, `chips_field.dart`); `feat/r4-ui` changes the brew detail FAB and
the rating section. Every change here to those files is **additive** and placed away from their hunks (§2.7,
§4.4, §4.6).

## 0. Decisions

| # | Decision |
|---|---|
| WA1 | **Settings → Equipment → "Waters"**, after Grinders (owner). *(architect)* Same list as grinders: user order (drag, Move up/down), archived waters in their own section, delete only when no brew uses it ("archive it instead"). |
| WA2 | **A water** = name (required, may repeat), brand (optional), type **Bottled · Tap · Filtered · Recipe** (default Bottled; "Recipe" = water you mineralize yourself), the analysis values, notes. *(architect)* No photo is kept: the label photo is only read. |
| WA3 | **Values** (owner list): dry residue at 180 °C ("TDS"), calcium, magnesium, bicarbonate, sodium, potassium, chloride, sulfate, nitrate in **mg/L**; pH. *(architect)* All optional; mg/L 0–20,000 and pH 0–14, up to 2 decimals. |
| WA4 | *(architect)* **Form:** TDS, calcium, magnesium, bicarbonate, pH always visible; **"Other minerals"** (sodium, potassium, chloride, sulfate, nitrate) collapsed, its subtitle names them; it opens when one has a value, after a label fills one, or when Save finds an error inside it. |
| WA5 | *(architect)* **Derived, never stored:** hardness as CaCO₃ = 2.497 × Ca + 4.118 × Mg (mg/L, needs both) and in **French degrees °f** (÷ 10, as on Italian labels); alkalinity as CaCO₃ = 0.8202 × HCO₃ (mg/L). Shown live under the values, in the list subtitle, the brew detail and the share card. |
| WA6 | **Read the label** (owner) in the water form: camera or gallery, up to 3 sides, the "Check the label" review with one chip per value read; a chip is preselected unless the form already has that value. Fill → the form; nothing is saved before Save. *(architect)* Name and brand are not read (logos are stylized). A value below a limit ("< 0,1") fills the limit (0.1); its chip shows "< 0.1". |
| WA7 | *(architect)* Labels understood: IT, EN, DE, FR, ES, PT value names; chemical formulas with or without charges (Ca++, Ca2+, HCO3-, SO4--, SO₄²⁻); decimal comma or point; mg/l, mg/L, ppm. Durezza, conductivity, CO₂, silica, nitrite, fluoride are ignored. |
| WA8 | **Brew form "Brew water" picker** (owner: like the grinder). *(architect)* After the method's values, before Notes; shown when the user has an active water or the brew has one. Search + create on the spot (name only). Not a method field, not part of recipes (a recipe pick does not change it). |
| WA9 | **New brew default** (owner: last used). *(architect)* The water of the most recent brew while that water exists and is not archived; else none. |
| WA10 | **Diary** (owner). *(architect)* Brew detail: a "Brew water" row (name · TDS · hardness), tap = edit the water. Diary row subtitle ends with the water name (it wraps when long); the rating screen header shows the same subtitle. |
| WA11 | **Share card** (owner). *(architect)* Under the recipe chips: a water line (drop icon, name · TDS · hardness), with a "Water" switch in the preview (on by default), shown only when the brew has a water. |
| WA12 | **Stats filters** (owner). *(architect)* "Brew water" after Method in the filters sheet: every water in the user order, archived ones last; hidden while the user has no water. Like the method, it does not narrow "bags bought". |
| WA13 | *(architect)* Brews CSV: a "Brew water" column (the name) after RPM. Backups carry waters and `waterId`. |
| WA14 | **Superseded in R5** by owner decision (preset waters, `r5-water-presets.md`, ADR-0040). Was: *(architect)* **No built-in waters**: bottled analyses differ by source and change with each analysis; tap water differs by town. Nothing is downloaded. The empty list explains how to add one from the label. |
| WA15 | Not in R4: water on recipes, "average score by water", water photo, target ranges/advice (SCA), reading name/brand, °dH. |

## 1. Dependencies, permissions, assets
None. OCR, capture and the photo janitor are reused unchanged (ADR-0022, ADR-0023). No network.

## 2. Data (Sergio, S1)

### 2.1 Shared ordered items — `lib/core/equipment/` (ADR-0039)
- `ordered_item.dart` (new):
  ```dart
  /// A user-ordered, archivable row with a name: grinders, waters (ADR-0039).
  abstract class OrderedItem extends DataClass {
    const OrderedItem();
    String get id;
    String get name;
    String? get notes;
    int get sortOrder;
    bool get archived;
  }

  /// The writes the shared list page needs (ADR-0038 order, archive, delete).
  abstract interface class OrderedItemsRepository<T extends OrderedItem> {
    Future<void> reorder(List<String> ids);
    Future<void> setArchived(String id, bool archived);
    Future<void> delete(String id);           // InUseException when referenced
  }
  ```
- `grinders_table.dart`: `@DataClassName('Grinder', extending: OrderedItem)` (**no schema change**). Same on
  `waters_table.dart`. Fallback only if drift_dev rejects `extending`: a record view `toOrdered(row)` used by the
  shared code — say so in the PR.
- `equipment_order.dart`: `sortGrinders` → `List<T> sortByUserOrder<T extends OrderedItem>(Iterable<T>)`
  (sortOrder, ties by `compareNames`); replace every call site. `reorderedPositions`, `nextSortOrder` unchanged.
- `ordered_rows.dart` (new): `class OrderedRows<T extends OrderedItem>(AppDatabase db, TableInfo<Table, T>
  table, DateTime Function() now)` with `Future<int> next()`, `reorder(ids)` (sorted rows →
  `reorderedPositions` → write `sortOrder` + `updatedAt` of moved rows only, one transaction) and
  `setArchived(id, archived)` (bumps `updatedAt`). Writes go through drift (`update(table)` with
  `RawValuesInsertable`) or `customUpdate(..., updates: {table})` so streams refresh. `GrindersRepository`
  delegates `reorder`, `setArchived` and the position of `create` to it and implements
  `OrderedItemsRepository<Grinder>`; its public API does not change.
- AC: grinder behaviour is unchanged (existing grinder repository and screen tests pass untouched except
  renames).

### 2.2 Water values — `lib/core/equipment/water_params.dart` (new, **pure Dart**: no Flutter, drift, l10n)
```dart
enum WaterKind { bottled, tap, filtered, recipe }   // persisted (text enum): a new value bumps schemaVersion

enum WaterParam {
  tds, calcium, magnesium, bicarbonate, ph,          // form order; advanced == false
  sodium, potassium, chloride, sulfate, nitrate;     // advanced == true ("Other minerals")
  bool get advanced;
  bool get isPh;                                     // no unit
  double get min => 0;
  double get max => isPh ? 14 : 20000;
  int get decimals => 2;
}

typedef WaterValues = Map<WaterParam, double>;

/// Throws ArgumentError/RangeError like checkBrewValues: non-finite, out of range, more decimals than allowed.
void checkWaterValues(WaterValues v);

double? waterHardness(WaterValues v);      // 2.497*Ca + 4.118*Mg; null unless both present
double? waterAlkalinity(WaterValues v);    // 0.8202*HCO3; null without HCO3
double frenchDegrees(double caco3MgL) => caco3MgL / 10;
```
The factors are constants with a comment (CaCO₃ 100.09 / Ca 40.08, / Mg 24.305; ½ CaCO₃ 50.04 / HCO₃ 61.02).

`water_values.dart` (new, drift): `extension WaterRowValues on Water { WaterValues get values; }` and
`WatersCompanion waterValuesCompanion(WaterValues v)` (every param column set, absent = null). **The param ↔
column mapping lives only in this file** (two exhaustive switches).

### 2.3 Schema v10 — `lib/core/db/` (ADR-0039)
- `tables/waters_table.dart` (new): `@DataClassName('Water', extending: OrderedItem) class Waters extends Table
  with EntityColumns`, columns in this order: `name` (text), `brand` (text?), `kind`
  (`textEnum<WaterKind>()`, default `'bottled'`), `tdsMgL`, `calciumMgL`, `magnesiumMgL`, `bicarbonateMgL`,
  `ph`, `sodiumMgL`, `potassiumMgL`, `chlorideMgL`, `sulfateMgL`, `nitrateMgL` (all `real().nullable()`),
  `notes` (text?), `sortOrder` (int, default 0), `archived` (bool, default false).
- `tables/brews_table.dart`: `TextColumn get waterId => text().nullable().references(Waters, #id, onDelete:
  KeyAction.restrict)();` declared after `grindRpm`; `@TableIndex(name: 'brews_water', columns: {#waterId})`.
- `app_database.dart`: add `Waters` to `@DriftDatabase`; `latestSchemaVersion = 10`; step
  ```dart
  from9To10: (m, schema) async {
    await m.create(schema.waters);
    await m.addColumn(schema.brews, schema.brews.waterId);
    await m.create(schema.brewsWater);
  },
  ```
  SQLite accepts `ADD COLUMN ... REFERENCES` with a NULL default. If `migrateAndValidate` reports a difference
  for the FK, rebuild instead with `TableMigration(schema.brews, newColumns: [schema.brews.waterId])` (FKs are off
  during migrations here) and say so in the PR. Run `dart run drift_dev make-migrations`; commit
  `drift_schemas/drift_schema_v10.json` and the generated test files.
- AC: fresh install and migrated v9 DB validate equal; existing rows keep every value; `waterId` null.

### 2.4 Waters repository — `lib/core/equipment/waters_repository.dart` (new)
- `WaterDraft({required String name, String? brand, WaterKind kind = WaterKind.bottled, String? notes,
  WaterValues values = const {}})`.
- `WatersRepository implements OrderedItemsRepository<Water>` (same shape as `GrindersRepository`):
  `watchAll()`, `watch(id)`, `create(WaterDraft) → Future<Water>` (at the end of the order via
  `OrderedRows.next`), `update(id, WaterDraft)`, `reorder`, `setArchived`, `delete(id)` (`InUseException` when a
  brew references it). `requireName`, `blankToNull` on
  brand and notes, `checkWaterValues` on every write.
- `equipment_providers.dart`: `watersRepositoryProvider`, `watersProvider` (`StreamProvider<List<Water>>`, all,
  unsorted), `waterProvider` (family by id).
- `water_labels.dart` (new, Flutter + l10n): `const IconData waterIcon = Icons.water_drop_outlined;`
  `String waterKindLabel(l10n, WaterKind)`, `String waterParamLabel(l10n, WaterParam)`,
  `String formatWaterValue(String locale, WaterParam p, double v)` (`NumberFormat('0.##', locale)` + " mg/L"
  via `unitMgPerLValue`, none for pH), `List<String> waterFacts(l10n, locale, Water w)` = the parts that exist
  of `[TDS 150 mg/L, Hardness 11.8 °f, Alkalinity 105 mg/L CaCO₃]`, and `String? waterSubtitle(l10n, locale,
  Water w)` = `[brand, kind, ...waterFacts.take(2)]` joined with ` · `. Every screen formats water through
  these (list, form readout, detail, share card, review chips).

### 2.5 Brews — `lib/core/brew/`
- `BrewDraft.waterId` (String?); `BrewEntry.water` (Water?, archived included) via one more
  `leftOuterJoin(_db.waters, ...)` in `_joined()`.
- `_checked`: a non-null `waterId` must exist (`NotFoundException`, like the lot). `create` and `update` write it.
  It is not in `BrewValues`, so method changes and `only(fields)` never drop it.
- `brew_defaults.dart`: `chooseBrewDefaults(..., required String? lastWaterId, required List<Water> waters)`;
  `BrewDefaults.waterId` = `lastWaterId` when that water exists and is not archived, else null (WA9).
  `lastWaterId` = `diary.firstOrNull?.brew.waterId` (the most recent brew, as for the bag).
- `brew_labels.dart` `brewSubtitle`: append `e.water?.name` as the last part when set (WA10).

### 2.6 Export, import, CSV — `lib/core/export/` (ADR-0010, ADR-0020)
- `export_tables.dart`: `ExportTable<Water>(key: 'waters', table: (db) => db.waters, fromJson: ..., check:
  checkWater)` **right after `grinders`** (parents first). `exportReferences['brews']['waterId'] = 'waters'`.
- `row_checks.dart`: `void checkWater(Water row) { requireName(row.name); checkWaterValues(row.values); }`. An
  unknown `kind` fails in `fromJson` (text enum) → `invalidData`, like other enums.
- `export_migrations.dart`: `9: _same, // v10 added waters and brews.waterId (none in v9)`.
- Fixture `test/fixtures/export/v9.json` (hand-written v9 file: a grinder with `sortOrder`, a method, a bag, a
  brew) per the M6 rule.
- `brews_csv.dart`: `CsvColumn('brewWater', (r, l) => r.entry.water?.name)` after `grindRpm`;
  `csvColumn` select gains `brewWater`.
- Field list line for ARCHITECTURE (done in this branch): "v10 adds `waters` and `brews.waterId`".

### 2.7 Stats filter — `lib/features/stats/data/` (additive, keep the r4-stats merge trivial)
- `stats_models.dart` `StatsFilter`: new field `final String? waterId;` (constructor param last), included in
  `count`, `==`, `hashCode` and carried by `withOrigin`; new `StatsFilter withWater(String? id)`. No existing
  line other than those five changes.
- `stats_repository.dart` `_brewWhere`: after the method line add
  `final waterId = filter.waterId; if (waterId != null) sql.write(' AND +b.water_id = ${bind(waterId)}');`.
  `_coffeeWhere` and `watchBagsBought` unchanged (a bag has no water). Update the doc comments that list the
  filter fields.

## 3. Label reading (Sergio, S3) — `lib/features/scan/`

### 3.1 Shared pieces (extract, do not copy)
- `data/text_fold.dart`: move the phrase matcher of `label_bag_facts.dart` (`_headings` + `_headingsIn`) into a
  generic `List<PhraseHit<T>> findPhrases<T>(String raw, List<Phrase<T>> phrases)` (longest phrase first, exact
  folded tokens; hit = start, end (raw offsets), tag). `readBagFacts` uses it; its tests pass unchanged.
- `data/label_layout.dart`: `_rightOf` → public `isRightOf(OcrLine a, OcrLine b)`; callers updated.
- `data/ocr_pages.dart` (new): `class OcrPages { OcrPages(TextRecognizer ocr); Future<List<OcrPage>>
  read(List<String> paths); Future<void> release(); }` — the per-path page cache and debug log now inside
  `ScanService.read`; `ScanService` uses it.
- `ui/label_reading.dart` (new): `class LabelReading<T> extends ChangeNotifier` — `images` (front first),
  `loading`, `result` (null after a failure), `canAddSide` (< 3 images and not loading), `read()` (generation
  guard: a stale read never overwrites a newer one; any `Exception` → failed), `addSide(context, ref)`
  (`takePhoto(keep: false)` then `read()`), `dispose()` deletes the sides it added. Constructor
  `LabelReading({required List<String> images, required Future<T> Function(List<String>) parse})`.
  `ScanReviewScreen` moves its `_images`, `_sides`, `_generation`, `_loading`, `_scan`, `_read`, `_addSide` and
  their dispose to it; behaviour and tests unchanged.

### 3.2 Parser — `data/label_water.dart` (new, pure Dart)
```dart
class WaterReading { final double value; final bool below; }      // below = "< value"
class WaterLabelScan { final Map<WaterParam, WaterReading> readings; final List<String> lines; }
WaterLabelScan readWaterLabel(List<OcrPage> pages);               // synchronous: a few regexes, no isolate
```
Rules, per line in page order then line order (first reading of a param wins):
1. **Normalize** sub/superscript digits and signs to ASCII (`₃`→`3`, `²`→`2`, `⁺`→`+`, `⁻`/`−`→`-`).
2. **Name hits:** `findPhrases` over `waterNames` (exact folded tokens, no edit distance).
3. **Formula hits:** the variants in `waterFormulas`, case-insensitive, longest first, not touching a letter or
   digit on either side. A formula **of the same param** right after its name hit (only spaces, `(`, `)`
   between) is **absorbed** into it (the value search starts after it, so the 3 of HCO3 or the 42 of SO42- is
   never a value). A formula alone is a hit
   only when it contains a digit or a charge sign (`Ca2+`, `HCO3-`, `Cl-`; never a bare `Mg`, which is the unit).
4. **Value:** in the text between the hit's end and the next hit on the line (or the line end), the first
   number `\d+([.,]\d+)?`, optionally after a below word (`<`, `≤`, "inferiore a", …) and optionally followed by
   a mass unit (`mg/l`, `mg/L`, `mg`, `ppm`). A number followed by another unit (`°C`, `°`, `µS`, `°f`, `%`, …)
   is skipped and the search goes on ("a 180 °C 158 mg/l" → 158; "pH a 20 °C 7,6" → 7.6). An absent word
   ("n.r.", "assenti", "non rilevabile", "absent", "n.d.") before any number means no value.
5. **Same row:** no value on the line and the hit is the last one on it → the nearest line with
   `isRightOf(hitLine, other)` that has no hit of its own; its first number by rule 4.
6. **Number text:** `,` is a decimal separator; `.` is a decimal separator except `[1-9]\d{0,2}\.\d{3}` with
   nothing after (thousands: "1.250" → 1250).
7. **Plausible:** round to `param.decimals` (half up), keep only values inside the param's range (pH "76,2" is
   dropped). The repository still rejects, never rounds.

### 3.3 Words as data — `data/label_water_words.dart` (new; natural spelling, folded on load)
- `waterNames` (`Map<WaterParam, List<String>>`), at least:
  - tds: residuo fisso, residuo secco, total dissolved solids, tds, dry residue, dried residue, evaporation
    residue, residu sec, trockenruckstand, abdampfruckstand, residuo seco, residuo solido.
  - calcium: calcio, calcium, kalzium; magnesium: magnesio, magnesium; sodium: sodio, sodium, natrium;
    potassium: potassio, potassium, kalium, potasio (PT accents fold to these).
  - bicarbonate: bicarbonato, bicarbonati, bicarbonate, bicarbonates, hydrogencarbonate, hydrogenocarbonate,
    hydrogenocarbonates, hydrogencarbonat, idrogenocarbonato, bicarbonatos.
  - chloride: cloruro, cloruri, chloride, chlorides, chlorure, chlorures, chlorid, cloruros, cloretos.
  - sulfate: solfato, solfati, sulfate, sulfates, sulphate, sulphates, sulfat, sulfatos.
  - nitrate: nitrato, nitrati, nitrate, nitrates, nitrat, nitratos. ph: ph.
- `waterFormulas` (ASCII after rule 1): Ca, Ca++, Ca2+, Ca+2, Ca 2+ · Mg, Mg++, Mg2+, Mg+2 · Na, Na+ · K, K+ ·
  HCO3, HCO3-, HCO3 - · Cl, Cl- · SO4, SO4--, SO42-, SO4 2-, SO4-2 · NO3, NO3-.
- `belowWords`, `absentWords`, `massUnits`, `otherUnits` (the skip list of rule 4).
- A data test pins that no name of one param folds to a name of another and that "nitriti", "silice",
  "fluoruri", "durezza", "conducibilita" match nothing.

### 3.4 Review — `ui/water_review_screen.dart` (new) and route
- `data/water_scan_models.dart` (new): `WaterScanRequest({required List<String> images, Set<WaterParam>
  filled})`, `WaterPrefill({required WaterValues values, String? notes})`.
- Route `AppRoutes.scanWater = '/scan/water'` (`extra`: `WaterScanRequest`, else redirect to the diary like
  `/scan`); pops `WaterPrefill?`.
- Screen: `LabelReading<WaterLabelScan>` with `parse: (imgs) async => readWaterLabel(await
  ocrPages.read(imgs))` (`ocrPagesProvider`, autoDispose, releases the engine). Body: `ScanSidesRow`,
  `scanHint`, one `ChipsField<WaterParam>(multiple: true, allowNone: true)` labelled `waterScanValues`, options
  in `WaterParam` order, chip = `waterReading(param, value)` ("Calcium 39.8 mg/L", "Nitrate < 0.1 mg/L",
  "pH 7.62"), preselected = read − `filled`, helper `scanReplaces` when read ∩ filled is not empty; then
  `ScanAllText` (its switch adds the text to the water's notes). Loading/failed/nothing = `ScanStatus`. Bottom:
  `HandedActionArea` FilledButton `scanFill` (or `scanContinue` when nothing was read). Title `scanTitle`.
- AC: nothing is written to the DB; Close pops null; the sides it added are deleted on dispose.

### 3.5 Label samples (fixtures for `test/features/scan/data/label_water_test.dart`)
Brand names are invented. Unless noted, one OCR line per text line, stacked top to bottom
(`test/fixtures/ocr/water_*.json` or a `pageOf(lines)` helper).

**A — Italian, one value per line** (`water_it_rows`)
```
ACQUA MINERALE NATURALE
FONTE AURORA
Oligominerale
ANALISI CHIMICA E CHIMICO-FISICA
Università degli Studi di Torino - 14/03/2025
Temperatura dell'acqua alla sorgente 9,1 °C
pH alla sorgente 7,62
Conducibilità elettrica specifica a 20°C 231 µS/cm
Residuo fisso a 180°C 158 mg/l
Durezza 11,8 °f
Anidride carbonica libera alla sorgente 3,4 mg/l
Sostanze disciolte in un litro d'acqua: mg/l
Calcio Ca++ 39,8
Magnesio Mg++ 4,6
Sodio Na+ 3,2
Potassio K+ 0,8
Bicarbonato HCO3- 128
Solfati SO4-- 18,5
Cloruri Cl- 4,1
Nitrati NO3- 5,6
Silice SiO2 7,2
Nitriti NO2- assenti
Fluoruri F- <0,1
```
Expect tds 158, ph 7.62, calcium 39.8, magnesium 4.6, sodium 3.2, potassium 0.8, bicarbonate 128, sulfate 18.5,
chloride 4.1, nitrate 5.6; nothing else. Derived: hardness 118 mg/L = **11.8 °f** (matches the printed
Durezza), alkalinity 105 mg/L.

**B — Italian two-column table, values in separate boxes** (`water_it_table`; boxes as fractions: name
column at left 0.05 / 0.52, value column at left 0.36 / 0.84; rows at the given top, height 0.03)
```
top 0.26: "pH"                    "6,9"
top 0.30: "Residuo fisso a 180 °C" "mg/L 48"
top 0.40: "Calcio (Ca2+)"  "12,4"     "Sodio (Na+)"    "1,9"
top 0.44: "Magnesio (Mg2+)" "2,1"     "Potassio (K+)"  "0,6"
top 0.48: "Bicarbonati (HCO₃⁻)" "45,7" "Cloruri (Cl⁻)" "2,8"
top 0.52: "Solfati (SO₄²⁻)" "3,5"     "Nitrati (NO₃⁻)" "< 1"
```
Expect ph 6.9, tds 48, calcium 12.4, sodium 1.9, magnesium 2.1, potassium 0.6, bicarbonate 45.7, chloride 2.8,
sulfate 3.5, nitrate 1 (below). Hardness 39.6 mg/L = 4.0 °f.

**C — English** (`water_en`)
```
TYPICAL ANALYSIS (mg/L)
Calcium (Ca) 55
Magnesium (Mg) 19
Potassium (K) 1.0
Sodium (Na) 24
Bicarbonate (HCO3) 248
Chloride (Cl) 40
Sulphate (SO4) 32
Nitrate (NO3) < 0.1
Fluoride (F) 0.2
Dry residue at 180°C 320
pH at source 7.4
```
Expect calcium 55, magnesium 19, potassium 1, sodium 24, bicarbonate 248, chloride 40, sulfate 32, nitrate 0.1
(below), tds 320, ph 7.4. Hardness 21.6 °f, alkalinity 203 mg/L.

**D — German, several values per line, flattened superscripts** (`water_de`)
```
Analysenauszug
Kationen mg/l: Natrium (Na+) 11,2 Kalium (K+) 2,4 Calcium (Ca2+) 75,2 Magnesium (Mg2+) 21,9
Anionen mg/l: Chlorid (Cl-) 16,0 Sulfat (SO42-) 38,4 Hydrogencarbonat (HCO3-) 290
```
Expect sodium 11.2, potassium 2.4, calcium 75.2, magnesium 21.9, chloride 16, sulfate **38.4** (not 42),
bicarbonate 290; no tds, no ph.

**E — French** (`water_fr`)
```
Composition analytique moyenne en mg/L
Résidu sec à 180°C : 345
pH : 7,2
Calcium (Ca2+) 94 Magnésium (Mg2+) 20
Sodium (Na+) 7 Potassium (K+) 1
Bicarbonates (HCO3-) 403
Sulfates (SO4 2-) 11 Chlorures (Cl-) 9
Nitrates (NO3-) 2,5
```
Expect tds 345, ph 7.2, calcium 94, magnesium 20, sodium 7, potassium 1, bicarbonate 403, sulfate 11, chloride 9,
nitrate 2.5.

**F — edge cases** (one assertion each; code-built lines)
| Line | Expect |
|---|---|
| `Residuo fisso a 180 °C: 1.250 mg/L` | tds 1250 |
| `Magnesio: n.r.` | no magnesium |
| `Nitriti NO2- 0,02` | no nitrate |
| `Nitrati: inferiore a 0,5` | nitrate 0.5, below |
| `pH 6,05 a 20 °C` | ph 6.05 |
| `pH 76,2` | no ph (out of range) |
| `Sodio 0,004 mg/l` | sodium 0 (rounded to 2 decimals) |
| `Durezza totale 21 °F` · `Conducibilità 410 µS/cm` | nothing |
| `Ca2+ 40,1` (no name) | calcium 40.1 |
| `mg/l 12` on the line of `Calcio` (same row, to the right) | calcium 12 |
| front page `FONTE AURORA 0,5 L` + back page A | readings of A only; first page first |

## 4. UI

### 4.1 Kit (Dario, D1) — `lib/core/ui/`
- `field_pair.dart` (new): `FieldPair(a, b)` = the two-field row of the grinder form (`Row` + two `Expanded`,
  `Spacing.m`, top-aligned). The grinder form's local `pair()` is replaced by it.
- `form_page.dart`: optional `VoidCallback? onInvalid` — called when Save finds an invalid field (before
  returning); `NameFormPage` passes it through. Used by the water form to open "Other minerals".
- DESIGN.md: the water line on the share card (drop glyph, `Sizes.shareCardGlyph`, one line, ellipsis).

### 4.2 Generic list and picker (Sergio, S2) — `lib/core/equipment/`
- `ordered_sections.dart` (new): `List<EntitySection> orderedSections<T extends OrderedItem>({required
  List<T> items, required OrderedItemsRepository<T> repository, required EntityRow Function(T item,
  List<EntityAction> actions) rowOf, required String archivedTitle, required String deleteTitle, required
  AppLocalizations l10n})` → section 1: active rows in user order with `onReorder: repository.reorder`; section 2
  (`archivedTitle`): archived rows. `actions` = Archive/Unarchive + Delete (destructive confirm
  `deleteTitle`). `GrindersScreen` uses it; `WatersScreen` too.
- `ordered_item_field.dart` (new): `OrderedItemField<T extends OrderedItem>({required String label, required
  List<T> items, required String? selectedId, required ValueChanged<String?> onChanged, required Future<T>
  Function(String name) onCreate})` = today's `GrinderField` body (active + current, `sortByUserOrder`, "Not
  set", searchable, create). `GrinderField` keeps its API and becomes a ≤ 20-line wrapper (`onCreate: (n) =>
  repo.create(GrinderDraft(name: n))`); `WaterField` (`water_field.dart`, label `fieldBrewWater`, `onCreate: (n)
  => repo.create(WaterDraft(name: n))`) is the same wrapper on `watersProvider`/`watersRepositoryProvider`.

### 4.3 Waters list and form (Sergio, S2) — `lib/features/equipment/ui/`
- `waters_screen.dart`: `EntityListPage` titled `equipmentWaters`; rows: title = name, subtitle =
  `waterSubtitle`, icon `waterIcon`, tap → edit; `orderedSections`; empty state `watersEmptyTitle` /
  `watersEmptyMessage`; add FAB `waterAdd`; `inUseMessage: waterInUse`.
- `water_form_screen.dart` (`waterId` null = new), a `NameFormPage` (`withNotes: true`, `controller`,
  `onInvalid`) whose children are, in order:
  1. Brand (`TextFormField`, `fieldBrand`).
  2. Type: `ChipsField<WaterKind>` single, `waterKindLabel`.
  3. `SectionHeader(waterAnalysis)` and an `OutlinedButton.icon(Icons.document_scanner_outlined,
     photoReadLabel)` → `takePhoto(context, ref, keep: false)` → push `AppRoutes.scanWater` with
     `WaterScanRequest(images: [original.path], filled: params with text)` → on a `WaterPrefill`, write each
     value into its controller (`formatWaterValue` digits, no unit), append notes with `appendNotes`, mark dirty,
     open "Other minerals" if an advanced value came; **always** `deleteCapture(original)` afterwards.
  4. `NumberField` TDS (full width), `FieldPair(calcium, magnesium)`, `FieldPair(bicarbonate, pH)`: `label =
     waterParamLabel`, `decimals: 2`, `min/max` from `WaterParam`, `suffixText: unitMgPerL` (none for pH).
  5. Derived readout (`bodySmall`, `onSurfaceVariant`, `ListenableBuilder` on the controllers): the
     `waterHardness` / `waterAlkalinity` texts that are computable, else nothing.
  6. `ExpansionTile` (`maintainState: true`, `initiallyExpanded` when an advanced value exists, an
     `ExpansibleController` the form opens on `onInvalid`/prefill) titled `waterOtherMinerals`, subtitle
     `waterOtherMineralsHint`: `FieldPair(sodium, potassium)`, `FieldPair(chloride, sulfate)`, nitrate.
  Save builds a `WaterDraft` (blank number fields → absent) and calls `create`/`update`, then pops.
- Router (`app/router.dart`): `waters = '/equipment/waters'`, `waterNew = '/equipment/waters/new'`,
  `waterEdit(id) = '/equipment/waters/$id/edit'`, `scanWater` (§3.4). Settings `_equipmentRows`: Waters after
  Grinders (`waterIcon`, `equipmentWaters`).

### 4.4 Brew form, detail, diary (Sergio, S2) — `lib/features/brew/ui/`
- `brew_form_screen.dart`: the wrapper also waits for `watersProvider` and passes `initialWaterId` (edit: the
  stored one; new: `defaults.waterId`). State `_waterId`; `WaterField` after `BrewValuesFields`, before Notes,
  when `waters.any((w) => !w.archived) || _waterId != null`; a change marks the page dirty. `BrewDraft.waterId`.
  Method change and recipe pick leave it alone.
- `brew_detail_screen.dart` `_rows` (r4-ui changes only the FAB and `RatingSection`; stay inside `_rows`):
  after the ratio row, `if (e.water case final w?) _tile(l10n.fieldBrewWater, [w.name, ...waterFacts(l10n,
  locale, w).take(2)].join(' · '), onTap: () => context.push(AppRoutes.waterEdit(w.id)))`.
- Diary row: from `brewSubtitle` (§2.5), no widget change.

### 4.5 Share card (Sergio, S2) — `lib/features/share/`
- `ShareCardData.water` (String?) + `hasWater`; `brewCardData` sets it to `[name, ...waterFacts.take(2)]`
  joined with ` · `; the coffee card has none.
- `ShareCardOptions.water` (bool, default true) in the constructor and `copyWith`.
- `share_card_body.dart`: after the recipe chips, when `options.water && data.water != null`: a `Row` with
  `Icons.water_drop_outlined` (`Sizes.shareCardGlyph`, `scheme.tertiary`) and the text (`bodySmall`, 1 line,
  ellipsis). The body's fit check covers it (no new size rule).
- `share_card_preview.dart` `_controls`: `if (data.hasWater) SwitchListTile(shareCardWater, ...)` after Notes.

### 4.6 Stats filters sheet (Sergio, S2) — `lib/features/stats/ui/widgets/stats_filters.dart`
Additive only; r4-stats rewrites the button, the period field and the Clear button.
- The local `set(...)` keeps its signature; its `StatsFilter(...)` gains `waterId: f.waterId` (one line).
- **Right after the Method picker** (brew filters first, then coffee filters):
  ```dart
  if (waters.isNotEmpty || f.waterId != null)
    ChoicePickerField<String?>(
      label: l10n.fieldBrewWater,
      options: [null, for (final w in sortedWaters) w.id],   // sortByUserOrder; archived last
      selected: f.waterId,
      labelOf: (k) => all(waterById[k]?.name),
      onChanged: (k) => filters.select(f.withWater(k)),
      searchable: true,
    ),
  ```
  with `waters = ref.watch(watersProvider).value ?? const []`.

## 5. Strings (Dario, D1; EN template + IT)
| Key | EN | IT |
|---|---|---|
| `equipmentWaters` | Waters | Acque |
| `waterAdd` | Add water | Aggiungi acqua |
| `waterNew` | New water | Nuova acqua |
| `waterEditTitle` | Edit water | Modifica acqua |
| `watersEmptyTitle` | No waters yet | Ancora nessuna acqua |
| `watersEmptyMessage` | Add the water you brew with to compare your brews. You can read its values from the bottle label. | Aggiungi l’acqua che usi per confrontare le estrazioni. Puoi leggere i valori dall’etichetta della bottiglia. |
| `watersArchived` | Archived | Archiviate |
| `waterDeleteTitle` | Delete this water? | Eliminare quest’acqua? |
| `waterInUse` | Brews use it. Archive it instead. | È usata in alcune estrazioni: puoi archiviarla. |
| `fieldBrand` | Brand | Marca |
| `waterKindLabel` | Type | Tipo |
| `waterKind` (select) | bottled{Bottled} tap{Tap} filtered{Filtered} recipe{Recipe} | bottled{In bottiglia} tap{Del rubinetto} filtered{Filtrata} recipe{Ricetta} |
| `waterAnalysis` | Analysis | Analisi |
| `waterOtherMinerals` | Other minerals | Altri minerali |
| `waterOtherMineralsHint` | Sodium, potassium, chloride, sulfate, nitrate | Sodio, potassio, cloruri, solfati, nitrati |
| `waterParam` (select) | tds{TDS at 180 °C} calcium{Calcium} magnesium{Magnesium} bicarbonate{Bicarbonate} ph{pH} sodium{Sodium} potassium{Potassium} chloride{Chloride} sulfate{Sulfate} nitrate{Nitrate} | tds{Residuo fisso a 180 °C} calcium{Calcio} magnesium{Magnesio} bicarbonate{Bicarbonati} ph{pH} sodium{Sodio} potassium{Potassio} chloride{Cloruri} sulfate{Solfati} nitrate{Nitrati} |
| `unitMgPerL` | mg/L | mg/L |
| `unitMgPerLValue` ({value} String) | {value} mg/L | {value} mg/L |
| `waterTds` ({value} String) | TDS {value} mg/L | Residuo fisso {value} mg/L |
| `waterHardness` ({mg}, {fr} String) | Hardness {mg} mg/L CaCO₃ ({fr} °f) | Durezza {mg} mg/L CaCO₃ ({fr} °f) |
| `waterHardnessShort` ({fr} String) | Hardness {fr} °f | Durezza {fr} °f |
| `waterAlkalinity` ({mg} String) | Alkalinity {mg} mg/L CaCO₃ | Alcalinità {mg} mg/L CaCO₃ |
| `waterReading` ({param}, {value} String) | {param} {value} | {param} {value} |
| `waterScanValues` | Values read | Valori letti |
| `fieldBrewWater` | Brew water | Acqua usata |
| `shareCardWater` | Water | Acqua |
| `csvColumn` (select, add) | brewWater{Brew water} | brewWater{Acqua usata} |

Reused: `photoReadLabel`, `scanTitle`, `scanReading`, `scanHint`, `scanAddSide`, `scanFill`, `scanContinue`,
`scanNothing*`, `scanFailed*`, `scanAllText`, `scanAddToNotes`, `scanReplaces`, `commonArchive`,
`commonUnarchive`, `commonDelete`, `commonNotSet`, `mapFilterAll`, `fieldName`, `fieldNotes`. Numbers are
formatted in Dart (`NumberFormat`, the app locale) and passed as Strings: hardness and alkalinity whole mg/L,
°f one decimal, values `0.##`.

## 6. Tasks (order: S1 → D1 ∥ S3 → S2 → T1 → Rita, one round → C1)
| Id | Owner | Scope | Done when |
|---|---|---|---|
| S1 | Sergio | §2: `OrderedItem` + `extending`, `sortByUserOrder`, `OrderedRows`, `water_params.dart`, `water_values.dart`, schema v10 + generated files, `WatersRepository` + providers, `water_labels.dart`, brews draft/entry/defaults/subtitle, export registry/check/step/fixture v9, CSV column, `StatsFilter.waterId` + SQL | `flutter test test/core test/drift test/features/stats/data` green |
| D1 | Dario | §4.1 kit (`FieldPair`, `FormPage.onInvalid`), §5 strings EN+IT, DESIGN note | `flutter analyze` clean, l10n test green |
| S3 | Sergio | §3: `findPhrases`, `isRightOf`, `OcrPages`, `LabelReading` (+ `ScanReviewScreen` on it), parser + words, review screen + route | `flutter test test/features/scan` green |
| S2 | Sergio | §4.2–4.6: generic list/picker (grinders on them), waters list/form, routes, settings row, brew form/detail, share card, stats sheet | screens work on a 360×640 emulator in EN and IT |
| T1 | Tommaso | §7 | full suite + integration green |
| C1 | Carlo | CHANGELOG, ROADMAP, memory | — |

## 7. Tests (Tommaso; lean — about 30 new cases, no locale × theme matrix)
- **Migration** `test/drift/app_database/migration_v9_v10_test.dart`: a v9 DB with a grinder, a method, a bag and
  a brew → v10: rows and values intact, `waterId` null, `waters` empty, index `brews_water` present,
  `PRAGMA foreign_key_list(brews)` has `water_id → waters(id)` RESTRICT; deleting a used water fails. The
  generated all-versions loop covers v1..v9 → v10.
- **Pure values** `test/core/equipment/water_params_test.dart`: hardness/°f/alkalinity on samples A and C (and
  null when Ca or Mg is missing); `checkWaterValues` edges (0, 20000, 20000.01, pH 14.01, 3 decimals, NaN).
- **Repository** `test/core/equipment/waters_repository_test.dart`: create at the end of the order, update,
  reorder (one case, the shared `OrderedRows`), archive, delete in use → `InUseException`; brews repository: an
  unknown `waterId` → `NotFoundException`; `chooseBrewDefaults` keeps an active last water and drops an archived
  one.
- **Export**: v9 fixture imports (no waters, `waterId` null); `Fixtures.everything()` gains two waters (one
  archived, one with all ten values) and a brew using one → byte-identical round trip; an import with pH 15 →
  `invalidData`; a brew whose `waterId` is not in the file → `brokenReference`; registry guards updated; CSV
  header pin gains `brewWater`.
- **Parser** `test/features/scan/data/label_water_test.dart`: samples A–E (all readings, exact values) and the
  F table; `label_water_words` data test (§3.3). Existing bag-facts and scan tests stay green after the
  `findPhrases`/`isRightOf`/`LabelReading` extraction.
- **Stats** (repository): a water filter narrows brews and leaves bags bought unchanged.
- **Widget, water form flow** (360×640): new water → Read the label (fake capture + `FakeTextRecognizer` page A)
  → review shows ten preselected chips → Fill → fields filled, "Other minerals" open, readout says 11.8 °f →
  Save → the list shows the row with its subtitle. Plus: an invalid sodium typed then the section collapsed →
  Save reopens it and does not save.
- **Widget, brew picker flow**: with two waters and a last brew on water 1, a new brew preselects water 1; pick
  water 2, save → the detail shows the "Brew water" row and the diary subtitle ends with its name. Share card
  preview: the Water switch hides the line.
- Grinder screens: existing tests pass on the generic list/picker (no new grinder tests).

## 8. Phone-size checks and definition of done
- 360×640, EN and IT, keyboard open: the water form scrolls, `FieldPair` labels ("Residuo fisso a 180 °C" is
  full width) do not clip; the review chips wrap; the brew form with the water picker; the stats sheet scrolls.
- DoD: `flutter analyze` clean; full `flutter test` and headless integration green; `make-migrations` +
  `git diff --exit-code` clean; coordinator emulator check (create a water from a printed label photo, use it in a
  brew, see it in the diary, share card, stats filter, export + re-import); one Rita round.

## 9. Owner verification (short list)
WA2 type names · WA4 which values are visible · WA5 °f · WA6 a real bottle label (keep the OCR JSON as a new
fixture if a value is missed) · WA8 picker place and visibility · WA9 default · WA10 diary row wrap · WA11 card
line · WA12 filter list · WA14 no presets.

## 10. Doc updates
- Done in this branch: ADR-0039, ARCHITECTURE (layout, data model, rules, export format), PRODUCT (R4 block).
- Tommaso: TESTING.md (water OCR fixtures, `LabelReading` note). Dario: DESIGN.md (§4.1). Carlo: CHANGELOG,
  ROADMAP. Rita: CONVENTIONS only if the review finds a new rule.

## 11. Implementation notes (Sergio, 2026-12-02)
Coordinator decisions on the open points, and where the code differs from the text above:
- **WA6:** a "< 0,1" value is stored as the bound (0.1); only the review chip says "< 0.1".
- **WA8 (changed):** the "Brew water" picker is shown **always** (optional, create on the spot), so the first water
  can be added from the brew form.
- **WA10 (changed):** the diary row subtitle stays on **one line** with an ellipsis (`EntityRow.subtitleOneLine`),
  so the row height never changes; the water name is its last part.
- Schema: `@DataClassName(..., extending: OrderedItem)` and `addColumn(brews.waterId)` with the FK both worked; no
  fallback (no record view, no `TableMigration`).
- `findPhrases` takes `TaggedPhrase<T>` (a `Phrase` class already exists in `label_lexicon.dart`) built with
  `TaggedPhrase.of(text, tag)`; `longestFirst` sorts a list once.
- `formatWaterValue(l10n, locale, param, value)` takes `l10n` (the unit is a string); the bare digits for the form
  are `waterDigits(locale, value)`. `waterDerived(l10n, locale, values)` is the form readout;
  `waterLine(l10n, locale, water)` the "name · TDS · hardness" line of the brew detail and the share card.
- `NameFormPage` gained `notesController` (the water form appends the label text to the notes) next to `onInvalid`.
