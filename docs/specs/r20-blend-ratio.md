# R20 — Blends and the live ratio (spec)

Owner: **Arturo** · Owner round 2026-12-08 (mockups `Blend e rapporto`, ratio A, blend A + split bar and computed %)
· Branch `feat/r20-blend-ratio` · ADR-**0059** (brew parts table, schema and export v22) · Schema **v21 → v22** (one
migration) · No new Dart or native dependency, no new permission, no new setting.

Owner decisions: `docs/OWNER_DECISIONS.md` → "Blends and the live ratio (R20, 2026-12-08)" (binding).

**Part 2** (same milestone, same v21 → v22 migration and `exportSteps[21]`): roaster blends (a coffee of several
origins) and coffee species — [r20-roaster-blends-species.md](r20-roaster-blends-species.md), ADR-0060. In part 2 a
brew's country shares multiply: bag share (BL15) × origin share.

Scope:
1. **Live ratio** (option A): Dose and the ratio's other field side by side, the ratio pill right under them.
   **Already applied** on this branch (226a9a1, Sergio): §3.1 only records it and its acceptance.
2. **Blend** (option A): a brew can use several coffees (bags), each with its own grams; Dose = their sum; split bar
   + legend with computed %; each bag's stock drops by its own grams.

How each golden rule applies:
- **Offline:** everything is local.
- **Reuse:** the blend rows are the existing `LotField` (R18 `LotChoiceRow` inside) plus the existing `NumberField`;
  the bag sheet is extracted from `LotField` once and called by the field and by "Add a coffee to the blend"; the
  read-only sum is the existing Dose `NumberField` in `BrewValuesFields` (one new hook); remove = the `PickerField` ✕
  that already exists. New kit pieces: `SplitBar` (bar + legend) only. One pure file holds every blend rule
  (`core/brew/blend.dart`). Link-table merge, import checks and depletion are the existing mechanisms.
- **Lightweight:** no package.
- **Exportable:** the new `brewLots` array is in `data.json` v22 and imported in the same change (§2). CSV lists every
  coffee with its grams.
- **Localized:** EN and IT (§5). **One-hand:** §6. **Metric:** grams, %.

## 0. Decisions (BL1–BL24)

"Owner" = binding owner decision (2026-12-08). "CD" = coordinator/architect decision (to validate). The owner
validated "each coffee counts its share" in stats and cost per cup; BL15–BL17 say exactly what that means.

### Live ratio
| # | Decision | Source |
|---|---|---|
| BL1 | Dose and the ratio basis field (Grammi acqua, or Caffè in tazza when `effectiveRatioBasis` says so) share one `FieldPair` row; "Rapporto 1:15" is a tinted `RatioPill` right under them, live while typing, visible with the keyboard open. The old ratio line at the bottom of the fields is gone. | Owner |
| BL2 | The pill shows only when both numbers are valid (as the old line). Fields hooked with `afterOf` on the paired fields (TDS after Coffee in cup) come right after the pill. | CD (shipped) |

### Blend: data
| # | Decision | Source |
|---|---|---|
| BL3 | A brew holds **0..5 parts**: each part = one bag + its grams + its position. A part always has a bag ("No bag" = no parts). Up to `maxBlendParts = 5`. The same bag at most once per brew; two bags of the same coffee are allowed (finish an old bag, top up from a new one). | Owner (blend) + CD (5, one row per bag) |
| BL4 | **One shape for every brew:** a single-bag brew is one part whose grams always equal the dose; a blend (2+ parts) has dose = Σ part grams (rounded to 0.1 g). `brews.lotId` is **removed** (no denormalised "first bag"). | CD (ADR-0059) |
| BL5 | Part grams: 1–1000 g, ≤ 1 decimal (the `BrewField.dose` limits); the sum must stay within the dose limits. Too many decimals are rejected, never rounded (as every brew value). | CD |
| BL6 | Order = position (the order the user added them). The first part comes first in titles, legends and CSV cells. | CD |

### Blend: form
| # | Decision | Source |
|---|---|---|
| BL7 | **One coffee looks exactly as today:** one "Caffè" field, Dose typed, ✕ = No bag, the sheet offers "No bag". | Owner |
| BL8 | Under the bag rows: **"Aggiungi un caffè al blend"** (text button with +, `HandedAlign`). Shown when at least one bag is chosen, fewer than 5 rows, and some active bag is not used yet. It opens the same bag sheet (bags already in the blend hidden, no "No bag"); picking adds a row, dismissing adds nothing (never an empty row). | Owner (label) + CD (when, sheet) |
| BL9 | With **2+ rows** every row shows a **"Grammi"** field right under its bag field (required, BL5). Going from 1 to 2 rows: the first row's grams = the typed dose, the new row's Grammi gets focus. | Owner (field) + CD (prefill) |
| BL10 | With 2+ rows the Dose field becomes **read-only**, labelled **"Dose · somma"**, showing the live sum; ratio, yield estimate and extraction keep reading the dose. Going back to 1 row: Dose is editable again and takes the remaining row's grams. | Owner |
| BL11 | **Remove a coffee from the blend:** the row's ✕ (the `PickerField` clear button that already exists), tooltip **"Togli dal blend"**. Only with 2+ rows; with one row ✕ is "No bag" as today. | CD |
| BL12 | **Split bar + legend** above the rows, only with **2+ different coffees** and a sum > 0: one segment per coffee sized by its grams (bags of the same coffee add up), colours a **fixed app-palette sequence** by first appearance (not label colours), legend "Etiopia 67 %" per coffee. Percentages = whole numbers by largest remainder (they always add up to 100). An empty Grammi counts 0 g. | Owner (bar, legend, %) + CD (colours, rounding) |
| BL13 | **Stock per bag:** each row's helper is today's "Dopo questa estrazione restano X g" / overdraw warning for **its own grams** (single row: the dose). Saving runs depletion on every bag of the old and new parts. | Owner |
| BL14 | Picking a **recipe** in blend mode loads every value but the dose: the parts stay and Dose stays their sum. | CD |

### Blend: reading and stats
| # | Decision | Source |
|---|---|---|
| BL15 | **Quantities count each coffee's share exactly:** grams per coffee/origin/roaster = Σ of that coffee's part grams; **cost** of a part = its grams × its bag's price ÷ bag weight. | Owner (share) |
| BL16 | **A brew is priced only when every bag it used has a price** (and a weight); its cost = Σ part costs; cost per cup = Σ cost ÷ priced brews (unchanged formula). A blend with an unpriced bag is "not priced" (left out, like a bag without price today) — never half-counted. | CD |
| BL17 | **Counts stay whole brews:** a blend counts once in the totals and once in **each** coffee (origin, roaster) it used, so per-coffee counts can add up to more than the brews; the **average score** of a coffee weights each rated brew by that coffee's share (grams ÷ dose). Totals are unchanged (shares of one brew add up to 1). Why not fractional counts: "2,7 estrazioni" cannot be shown with the brew-count plurals and a 10 % part would round to 0. | CD (interpretation of the owner's "share") |
| BL18 | A **coffee filter** (origin, roaster, process, Preferiti) keeps only the **matching parts**: grams, cost and averages count only those parts; a blend counts as a brew when at least one part matches. Brew-time quartiles count the brew once when any part matches. | CD |
| BL19 | **Titles:** a blend's title = its coffee names in position order joined with " + " ("Etiopia + Brasile"); the method follows in the subtitle as for one coffee. The diary subtitle's dose becomes the parts "10 g + 5 g". | CD |
| BL20 | **Detail:** for a blend, the split bar + legend, then one tile per coffee (title = coffee name, value "10 g · 67 %", tap opens the coffee). Cost tile = the brew cost of BL16 (none when not priced). | Owner (list grams) + CD (layout) |
| BL21 | **Brew again copies the blend:** every part with its grams, each bag replaced by BT3's rule (same bag if active with grams, else the newest active bag of that coffee with grams, else kept); two parts landing on the same bag merge their grams. One SnackBar if any bag was switched. A **new** brew starts with the first bag of the latest brew only (single). | Owner (copy) + CD (rest) |
| BL22 | **"Same coffee"** (compare pick sheet group, grind hint chips) = the **same set** of coffees (order and grams ignored). A blend's grind hints come only from brews of that same blend. | CD |
| BL23 | **Share card** of a blend: title = BL19 title; subtitle = the distinct roasters joined " · "; info lines = one per coffee "🇪🇹 Etiopia · 10 g (67 %)" (max 3; the third becomes "+N" when more); photo and generated label of the **first** coffee. | CD |
| BL24 | **CSV** keeps one row per brew: `coffee`, `roaster`, `roastDate` list each part's value joined "; " in position order; a new column `coffeeGrams` after `roaster` ("10; 5", "15" for one bag); origin/process/roast/variety = the union of the coffees' values; `altitudeMin`/`Max` = lowest min / highest max. | Owner (list grams) + CD (columns) |

## 1. Data model — schema v22 (ADR-0059)

### 1.1 Table

`lib/core/db/tables/brew_lots_table.dart` (new):

```dart
/// The bags a brew used with their grams (R20, ADR-0059): one row for a
/// single-bag brew (grams = dose), 2-5 for a blend (dose = sum). A link table
/// (no id, no timestamps): it follows its brew in merge.
@DataClassName('BrewLot')
@TableIndex(name: 'brew_lots_lot', columns: {#lotId})
class BrewLots extends Table {
  /// The brew; parts go with it.
  TextColumn get brewId =>
      text().references(Brews, #id, onDelete: KeyAction.cascade)();

  /// The bag; a bag used by a brew cannot be deleted.
  TextColumn get lotId =>
      text().references(Lots, #id, onDelete: KeyAction.restrict)();

  /// Grams taken from this bag (1-1000, <= 1 decimal).
  RealColumn get grams => real()();

  /// 0-based order in the brew (the order the user added the bags).
  IntColumn get position => integer()();

  @override
  Set<Column> get primaryKey => {brewId, lotId};
}
```

`lib/core/db/tables/brews_table.dart`: remove `lotId` and `@TableIndex(name: 'brews_lot', …)`; doc comment
"A brew: method, values and timing; its bags are `BrewLots`".

`AppDatabase`: add `BrewLots` to `tables` (after `Brews`), `latestSchemaVersion = 22`, `make-migrations`
(`drift_schema_v22.json`, steps), then **one** step:

```dart
from21To22: (m, schema) async {
  // R20 (ADR-0059): a brew's bags move to brew_lots; brews.lot_id goes.
  await m.create(schema.brewLots);
  await m.create(schema.brewLotsLot);
  await m.database.customStatement(
    'INSERT INTO brew_lots (brew_id, lot_id, grams, position) '
    'SELECT id, lot_id, dose_grams, 0 FROM brews WHERE lot_id IS NOT NULL',
  );
  // alterTable re-creates the table's old indexes from sqlite_master:
  // brews_lot would point at a dropped column, so it goes first.
  await m.database.customStatement('DROP INDEX IF EXISTS brews_lot');
  await m.alterTable(TableMigration(schema.brews)); // drops lot_id
},
```

`updatedAt` of brews is unchanged (same data, new shape). Foreign keys are off during migrations (as every step).

### 1.2 Rules — `lib/core/brew/blend.dart` (new, pure; the only place)

```dart
/// Most bags in one brew (BL3).
const int maxBlendParts = 5;

/// One bag of a brew as the form and the repository pass it; [grams] is
/// ignored for a single bag (it takes the dose).
typedef BlendPartDraft = ({String lotId, double? grams});

/// Checks [parts] and returns the brew's dose: [dose] for 0 or 1 part, else
/// the sum of the parts rounded to 0.1 g (BL4-BL5). Throws ArgumentError /
/// RangeError: more than 5 parts, a bag twice, a blend part without grams,
/// grams out of 1-1000 or with > 1 decimal, a sum out of the dose limits.
double checkBlend(List<BlendPartDraft> parts, double dose);

/// Whole percentages of [grams] adding up to 100 (largest remainder; ties go
/// to the earlier part); all zeros when the total is 0 (BL12).
List<int> blendPercents(List<double> grams);

/// Grams per coffee in first-appearance order (bags of one coffee add up):
/// what the bar and the legend draw.
List<({String coffeeId, String name, double grams})> blendByCoffee(
    List<({String coffeeId, String name, double? grams})> parts);
```

`lib/core/stock/stock_math.dart`: next to `brewCost`, the one cost rule of BL16 (the stats SQL mirrors it, tested
against it):

```dart
/// Cost of a brew's parts: the sum of grams x price / weight, or null when a
/// part's bag has no price or weight, or there is no part (BL16).
double? partsCost(Iterable<({double grams, double? price, int weightGrams})> parts);
```

### 1.3 Repository and entries — `lib/core/brew/brews_repository.dart`

- `BrewDraft.lotId` → `final List<BlendPartDraft> parts` (default `const []`).
- `_checked` runs `checkBlend(d.parts, values.doseGrams!)` after `checkBrewValues`, checks every `lotId` exists
  (`NotFoundException`), and uses the returned dose (a blend's draft dose is ignored: the sum wins).
- `create`/`update`: write the brew row, then **replace** its `brew_lots` rows (delete by `brewId`, insert with
  `position` = list index; a single part gets `grams` = dose) inside the same `DepletionService.track`, whose set is
  `{old part lotIds} ∪ {new part lotIds}`. Every change bumps the brew's `updatedAt` (already: update always writes
  it), so merge follows (§2).
- New entry part type and `BrewEntry` change (the old `lot` and `coffee` fields are **removed**, so every reader
  shows up as a compile error — §4 is the checklist):

```dart
/// One bag of a brew with its coffee and grams.
class BrewPart {
  const BrewPart({required this.lot, required this.coffee, required this.grams});
  final Lot lot;        // archived included
  final Coffee coffee;
  final double grams;
}

// BrewEntry:
  /// Its bags in position order; empty = no bag (R20).
  final List<BrewPart> parts;
  bool get isBlend => parts.length > 1;
  /// The coffees used (BL22 "same coffee" compares these sets).
  Set<String> get coffeeIds => {for (final p in parts) p.coffee.id};
```

- `_joined()`: `LEFT JOIN brew_lots p ON p.brew_id = b.id`, `LEFT JOIN lots`, `LEFT JOIN coffees` (from `p.lot_id`),
  the other joins unchanged; order `brewedAt desc, createdAt desc, brews.id, p.position`; consecutive rows of one
  brew fold into one `BrewEntry` (one query, one stream; rows = brews × parts). `watchDiary`, `watch(id)`,
  `watchUnratedSince` keep their contracts.

### 1.4 Stock — `lib/core/stock/lots_repository.dart`, `features/stock/data/coffees_repository.dart`

- `_stockQuery`: `lots LEFT JOIN brew_lots p ON p.lot_id = lots.id LEFT JOIN brews b ON b.id = p.brew_id`;
  `usedGrams = SUM(p.grams)`, `lastBrewedAt = MAX(b.brewed_at)`, `firstBrewedAt = MIN(b.brewed_at)` (a chain, not
  two child tables of `lots`: no multiplied sums; removals stay a correlated subquery). Uses `brew_lots_lot`.
- `remainingGrams(lotId)`: `SUM(brew_lots.grams) WHERE lot_id = ?`.
- `LotStock` text: "used grams = Σ of the bag's part grams". `remainingAfterBrew(stock, dose:, counted:)` is
  unchanged in shape; the callers pass the **part's** grams (renamed param `grams:` in `LotField`, §3.2).
- `LotsRepository.delete`: in use when a `brew_lots` row has the lot. `CoffeesRepository.delete`: brew count =
  `COUNT(DISTINCT brew_lots.brew_id)` over the coffee's bags.
- Opened date (ADR-0055): `firstBrewedAt` now comes through the parts — same rule, a blend opens every bag in it.

## 2. Export and import — v22 (golden rule 4, ADR-0059)

| File | Change |
|---|---|
| `lib/core/export/export_tables.dart` | New entry `ExportTable<BrewLot>(key: 'brewLots', …, check: checkBrewLotRow, link: ExportLink(parentKey: 'brews', parentColumn: 'brewId', itemColumn: 'lotId'))` **right after `brews`**. `exportReferences`: drop `brews.lotId`; add `'brewLots': {'brewId': 'brews', 'lotId': 'lots'}`. |
| `lib/core/export/import_checks.dart` | `_checkLinks` runs its catalog-kind rules only for links whose item table is `catalogItems` (brewLots items are lots). New `_checkBlends`: per brew of the file, its brewLots rows have positions 0..n-1 and `checkBlend(parts, brew.doseGrams)` returns the brew's dose (one part: grams = dose; 2+: round(Σ) = dose). Failure = `invalidData` (table `brewLots`, row = brew id). |
| `lib/core/export/row_checks.dart` | `checkBrewLotRow`: grams 1–1000, ≤ 1 decimal; position 0..4. |
| `lib/core/export/export_migrations.dart` | `21: _v21To22, // v22: brews.lotId -> brewLots (one row, grams = dose, position 0); ADR-0059`. For every brew row with a non-null `lotId`: add `{brewId, lotId, grams: doseGrams, position: 0}` to `brewLots`; remove the `lotId` key from every brew row. |
| `lib/core/export/brews_csv.dart` + `csvColumn` | BL24: `coffee`, `roaster`, `roastDate` per part joined `; `; new `coffeeGrams` after `roaster`; `BrewCsvRow.coffeeItems` = union of the coffees' items (by id); altitudes min/max over parts. |
| `lib/core/export/data_transfer.dart` | `buildBrewsCsv`: `coffeeItems` = the union for `e.coffeeIds`. |
| `test/fixtures/export/v21.json` | A v21 export (Tommaso): 2 coffees, 3 bags, 4 brews (3 with a bag, 1 without), 1 rating. |

- `data.json` arrays: `catalogItems, coffees, coffeeCatalogItems, lots, lotWithdrawals, grinders, maintenanceItems,
  waters, brewMethods, recipes, brews, brewLots, ratings, ratingFlavorTags, syncSources, syncRecords`.
- Key order (drift column order): `brews: id, createdAt, updatedAt, methodId, recipeId, doseGrams, …` (no `lotId`);
  `brewLots: brewId, lotId, grams, position`; rows ordered by `(brewId, lotId)`. The round-trip test pins it.
- **Merge:** `brewLots` is a link table: when the file's brew wins (strictly newer `updatedAt`), its parts replace
  the device's; otherwise the device's stay (the existing "link rows follow their parent" path, no new code).
- **Replace / local reset:** `deleteAllRows` covers it through the registry (children first).
- **Not exported (derived):** percentages, per-coffee grams, costs, remaining grams.
- CSV and sync: no sync target touches brews. Coffee links unchanged. Found-backup summary unchanged.
- `schemaVersion` 22 = DB version; a v22 file is refused by older apps ("update the app").

## 3. Features and UI

Kit widgets live in `lib/core/ui/` unless a path is given. "Reuse" = the existing widget, extended only by the
parameter listed.

### 3.1 Live ratio — `core/equipment/brew_values_fields.dart`, `core/ui/ratio_pill.dart` — **already applied (226a9a1)**
- `BrewValuesFields` puts `[dose, basis.field]` in a `FieldPair` when both are shown, then `RatioPill(label:
  brewRatioCaption, value: brewRatioText)` when the ratio is computable, then the `afterOf` widgets of the pair,
  then the other fields. The bottom ratio line is gone. Independent of the blend model.
- Note for the review: with `ratio != null` the pair always exists (the ratio needs the basis field shown), so the
  "no pair" pill branch is a fallback that should not trigger; keep it (cheap) or drop it — no behaviour depends
  on it.

### 3.2 Kit changes (Dario) — reuse, no parameter-copies

| Widget | Change |
|---|---|
| `core/stock/lot_field.dart` | Extract the sheet into `Future<({String? lotId})?> showLotSheet(BuildContext, WidgetRef, {String? selectedId, Set<String> hiddenIds = const {}, bool allowNone = true})` (null = dismissed); `LotField` and the add button both call it. `LotField` gains `hiddenIds`, `allowNone` (default true), `clearTooltip` (String?, passed to `PickerField`); `dose` is renamed `grams` ("grams this brew takes from the bag"). No new row widget: `LotChoiceRow` unchanged. |
| `picker_field.dart` | `clearTooltip` (String?, default the Material "Clear"). |
| `number_field.dart` | `readOnly` (bool, default false): not editable, no keyboard, still validated (the sum's range error shows under it), read-only look per `DESIGN.md`. |
| `core/equipment/brew_values_fields.dart` | `computedLabels` (`Map<BrewField, String>`, default empty): a field in the map is read-only and uses that label. The brew form passes `{BrewField.dose: l10n.brewDoseSum}` in blend mode. |
| `split_bar.dart` (new) | `SplitBar({required List<({String label, double value})> parts, String? semanticLabel})`: a rounded bar (8 dp) with one segment per part sized by value, colours from `AppColors.splitColors` in order, and below it a `Wrap` legend (swatch + `"{label} {percent} %"`, percentages from `blendPercents`). One semantics node: "Blend: Etiopia 67 %, Brasile 33 %". Nothing when fewer than 2 parts with a value. |
| `theme.dart` | `AppColors.splitColors`: 5 colours per theme from the app palette (not `LabelColor`), adjacent ones distinguishable, ≥ 3:1 against the surface. |

### 3.3 Brew form — `features/brew/ui/brew_form.dart`, `brew_blend_controller.dart` (new), `widgets/brew_blend_fields.dart` (new), `brew_form_screen.dart`

- `BrewBlendController extends ChangeNotifier` (`features/brew/ui/brew_blend_controller.dart`): holds the rows
  `({String lotId, TextEditingController grams})` and the dose `TextEditingController` of `BrewValuesController`
  (`textOf(BrewField.dose)`). API: `rows`, `isBlend` (≥ 2), `add(lotId)`, `replace(i, lotId)`, `remove(i)`,
  `setSingle(String? lotId)`, `drafts` → `List<BlendPartDraft>`. In blend mode every grams change writes the
  formatted sum (`formatFieldDecimal`, empty parts = 0, empty when all empty) into the dose controller; 1 → 2 and
  2 → 1 follow BL9/BL10. After `BrewValuesController.load` (recipe, BL14) the form calls `controller.resync()` so
  Dose is the sum again.
- `BrewBlendFields` (`features/brew/ui/widgets/brew_blend_fields.dart`), in place of today's `LotField`:
  1. `SplitBar` (BL12) from `blendByCoffee` when 2+ coffees and sum > 0;
  2. per row: `LotField(selectedId, grams: part grams or the dose, counted: stored grams of that bag in the edited
     brew, hiddenIds: the other rows' bags, allowNone: !isBlend, clearTooltip: isBlend ? l10n.brewBlendRemove :
     null)` and, in blend mode, right under it `NumberField(label: l10n.brewBlendGrams, controller: row.grams,
     decimals: 1, min: 1, max: 1000, required: true, suffixText: g)`;
  3. "Aggiungi un caffè al blend" (BL8): `HandedAlign(TextButton.icon(Icons.add, l10n.brewBlendAdd))` →
     `showLotSheet(hiddenIds: used, allowNone: false)`.
- `BrewForm`: `initialLotId` → `initialParts` (`List<({String lotId, double grams})>`); `_save` passes
  `parts: _blend.drafts`; `BrewValuesFields(computedLabels: isBlend ? {dose: brewDoseSum} : const {})`; the grind
  hints get `coffeeIds` (BL22) from the rows' coffees. Every row change marks the page dirty.
- `BrewFormScreen`: edit → `entry.parts`; new → `[defaults.lotId]` (single) with `lastLotId:
  diary.firstOrNull?.parts.firstOrNull?.lot.id`; brew again → `start.parts`.

### 3.4 Brew again — `core/brew/brew_defaults.dart`
`BrewAgainStart.lotId` → `parts: List<({String lotId, double grams})>`; BT3's bag rule runs per part, parts that land
on the same bag merge (grams added, first position kept); `bagSwitched` = any switched. Values copied (dose = sum).

### 3.5 Reading a brew — every reader of the old `lot`/`coffee` (Sergio)

| File | Change |
|---|---|
| `core/brew/brew_labels.dart` | `brewTitle`: no parts → method; else coffee names joined `" + "` (BL19). `brewSubtitle`: method when there are parts; the dose segment is `"10 g + 5 g"` for a blend (`unitGramsDecimal` per part). New `brewCoffeesText(l10n, e)` = `"Etiopia 10 g + Brasile 5 g"` (compare). |
| `features/brew/ui/brew_detail_screen.dart` | BL20: one coffee → today's tile; blend → `SplitBar` + one tile per part (`brewBlendPartValue`). Cost = `partsCost` (BL16). |
| `features/brew/data/brew_compare.dart` | Coffee row = `brewCoffeesText`; Days from roast = per part joined `" + "` (`–` for a bag without roast date; null when none has one). |
| `features/brew/ui/brew_compare_pick.dart` | "Same coffee" = equal non-empty `coffeeIds` (BL22). |
| `core/brew/grind_hints.dart` | `coffeeId` → `Set<String> coffeeIds`; a brew matches when its `coffeeIds` equals the set (empty set → no hints). |
| `features/share/data/share_card_mapper.dart`, `share/ui/share_card_screen.dart` | BL23: `brewCardData(…, List<CoffeeView> coffees)` (parts order); the screen watches `coffeeViewProvider` per coffee id. |
| `core/rating/rating_reminders.dart` | `if (e.coffee != null)` → `if (e.parts.isNotEmpty)`; text via `brewTitle`. |
| `features/stock/data/bag_history.dart` | A brew line for a bag when its parts include the bag; grams = **that part's** grams. |
| `core/export/brews_csv.dart`, `data_transfer.dart` | BL24 (§2). |
| `core/maintenance/*` | **Unchanged:** grams ground = Σ dose of the grinder's brews (a blend's dose is the sum). |
| `features/stats/data/stats_repository.dart` | §3.6. |

### 3.6 Stats — `features/stats/data/stats_repository.dart` (the only stats SQL), `stats_models.dart`

`_groups` (totals and every group) reads one row per **part**:

```sql
FROM brews b
LEFT JOIN brew_lots p ON p.brew_id = b.id
LEFT JOIN lots l ON l.id = p.lot_id
LEFT JOIN coffees c ON c.id = l.coffee_id
LEFT JOIN ratings r ON r.brew_id = b.id
[LEFT JOIN coffee_catalog_items o … (origin group)]
WHERE b.brewed_at >= ?1 AND b.brewed_at < ?2 <method/water on b> <coffee filter on c, BL18>
```

with `g = COALESCE(p.grams, b.dose_grams)` (a bag-less brew counts its dose), `w = COALESCE(p.grams / b.dose_grams,
1.0)` (share), `priced = p.brew_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM brew_lots p2 JOIN lots l2 ON l2.id =
p2.lot_id WHERE p2.brew_id = b.id AND (l2.price IS NULL OR l2.weight_grams <= 0))` (BL16, correlated):

| Column | SQL |
|---|---|
| `brews` | `COUNT(DISTINCT b.id)` (BL17) |
| `coffees` | `COUNT(DISTINCT c.id)` |
| `grams` | `TOTAL(g)` (BL15) |
| `rated` | `COUNT(DISTINCT r.brew_id)` |
| `avg_overall` | `TOTAL(w * r.overall) / NULLIF(TOTAL(CASE WHEN r.brew_id IS NOT NULL THEN w END), 0)` (BL17) |
| `priced` | `COUNT(DISTINCT CASE WHEN <priced> THEN b.id END)` |
| `cost` | `TOTAL(CASE WHEN <priced> THEN p.grams * l.price / l.weight_grams END)` |

- `_brewWhere` keeps method and water; the coffee part becomes `AND EXISTS (SELECT 1 FROM brew_lots fp JOIN lots fl
  ON fl.id = fp.lot_id JOIN coffees fc ON fc.id = fl.coffee_id WHERE fp.brew_id = b.id<coffee conds on fc>)`, used
  by `watchBrewTimes` and `watchConsumption`. `_groups` applies `_coffeeWhere(filter, 'c', …)` on the part row
  instead (BL18).
- `watchConsumption`: brews per bucket unchanged; grams = `b.dose_grams` without a coffee filter, else the
  correlated `(SELECT TOTAL(fp.grams) FROM brew_lots fp … WHERE fp.brew_id = b.id<coffee conds>)` (BL18).
- `watchBagsBought`, `watchYearsWithBrews`, `watchFirstBrewAt`: unchanged.
- The query-plan test stays green: `b` is still the driving table on `brews_brewed_at`; parts are read by their
  primary key, bags by `brew_lots_lot` only in the stock query.
- `CupCost.unpriced` doc: "no bag, or a bag of it without price or weight". Year review, origins map, average card,
  Preferiti: no code change (they read these rows).

## 4. Acceptance criteria

### Ratio (already applied)
1. V60: Dose and Grammi acqua on one row; typing 15 and 225 shows "Rapporto 1:15" right under them while the
   keyboard is open; no ratio line at the bottom. Espresso (ratio on Caffè in tazza): Dose and Caffè in tazza paired.

### Blend
2. One coffee: the form, the saved brew, the diary row and the detail look exactly as in rc.25.
3. Add a coffee: the sheet hides the bag already used and has no "No bag"; the first row's Grammi = the typed
   dose, the new Grammi is focused; Dose turns read-only "Dose · somma" and follows the sum live; the ratio pill
   follows too.
4. Etiopia 10 g + Brasile 5 g → bar 2 segments, legend "Etiopia 67 %", "Brasile 33 %"; three equal parts → 34/33/33.
   Two bags of the same coffee → no bar.
5. ✕ on a blend row (tooltip "Togli dal blend") removes it; back to one row → Dose editable with that row's grams.
   With 5 rows the add button is gone.
6. Save a 10 + 5 blend: bag A drops 10 g, bag B 5 g; each row's helper said "Dopo questa estrazione restano …" for
   its own grams; a bag that ends at ≤ 0 g gets the usual depletion flow (both, if both run out).
7. Edit: change grams, swap a bag, remove one → stock of old and new bags is right; the brew's `updatedAt` moves.
8. A blend part without grams, 1,25 g, or a sum > 1000 g → inline errors, nothing saved.
9. Diary: "Etiopia + Brasile" / "V60 · 10 g + 5 g · 1:15 …"; detail: bar + one tile per coffee "10 g · 67 %"
   opening the coffee; compare: "Etiopia 10 g + Brasile 5 g"; share card per BL23; CSV per BL24.
10. Brew again on a blend → the same parts and grams (bag rule per part); a new brew after a blend starts with the
    first bag only.
11. Stats (one 10 + 5 blend rated 8, bag A 20 €/kg, bag B no price): Etiopia grams 10, Brasile 5; both coffees show 1
    brew, totals 1 brew, 15 g; Etiopia's average 8,0; the brew is not priced (cost per cup ignores it). With both
    bags priced: cost = 10 × A + 5 × B per kg rates, the brew counts in cost per cup. Origin filter = Etiopia →
    15 g becomes 10 g, 1 brew.
12. Grind hints: a blend shows hints only from brews of the same coffees; a single Etiopia brew does not see them.

### Data
13. Migration v21 → v22: every brew with a bag has one `brew_lots` row (grams = dose, position 0), `brews` has no
    `lot_id` and no `brews_lot`, other indexes present, `PRAGMA foreign_key_check` empty, `updatedAt` unchanged.
14. Import of `v21.json` → same brews, one part each; export → import → export is byte-identical; a v22 file with a
    blend whose sum ≠ dose, a part position gap, 6 parts or a part of a missing bag is refused (`invalidData` /
    `brokenReference`).
15. Merge: a newer file brew replaces the device's parts; an older one leaves them.
16. `flutter analyze` clean; the full suite passes once before review.

## 5. Strings (`app_en.arb` + `app_it.arb`, with `@` descriptions) — Dario

App terms kept: Caffè, sacchetto, Dose, Grammi, estrazione. "Blend" stays "blend" in Italian (owner's word).

| Key | EN | IT |
|---|---|---|
| `brewBlendAdd` | Add a coffee to the blend | Aggiungi un caffè al blend |
| `brewBlendRemove` | Remove from the blend | Togli dal blend |
| `brewBlendGrams` | Grams | Grammi |
| `brewDoseSum` | Dose · sum | Dose · somma |
| `brewBlendLabel` | Blend | Blend |
| `brewBlendShare` (`name` String, `percent` int) | {name} {percent} % | {name} {percent} % |
| `brewBlendSemantics` (`parts` String) | Blend: {parts} | Blend: {parts} |
| `brewBlendPartValue` (`grams` String, `percent` int) | {grams} · {percent} % | {grams} · {percent} % |
| `shareCardBlendLine` (`coffee` String, `grams` String, `percent` int) | {coffee} · {grams} ({percent} %) | {coffee} · {grams} ({percent} %) |
| `shareCardMoreCoffees` (`count` int, plural) | +{count} | +{count} |
| `csvColumn` + case `coffeeGrams` | Coffee grams (g) | Grammi per caffè (g) |

Existing strings reused: `brewLotField`, `brewNoLot`, `brewLotLeftAfter`, `brewLotOverdrawn`,
`brewAgainBagSwitched`, `brewRatioCaption` (shipped), `unitGramsDecimal`.

## 6. Handedness, thumb zone, offline, edge cases

- **Handedness:** no new primary action (Save stays the form's handed FAB). "Aggiungi un caffè al blend" is an
  inline secondary button in `HandedAlign` (DESIGN rule for inline secondaries). The remove ✕ is the field's own
  trailing button (48 dp, as every picker). The bag sheet keeps its search at the bottom (`showChoiceSheet`).
- **Keyboard:** the Grammi fields are ordinary `NumberField`s (next/done like the other values); the bar and Dose
  update while typing, so the sum is visible without closing the keyboard (the owner's ratio wish, extended).
- **Offline:** all local.
- **Edge cases:**
  - Editing an old blend whose bag is archived: the row shows it (pickers keep the current selection).
  - A blend row's bag changed to a bag of a coffee already in the blend: allowed; the bar merges that coffee.
  - Method change keeps the parts (a bag is not a method field).
  - Import of a brew without parts and dose 15: a bag-less brew, as before.
  - Brew again where two parts switch to the same newest bag: merged (grams added).
  - `blendPercents` with an empty Grammi: that coffee shows 0 % until typed.

## 7. Tasks (ordered for incremental commits)

Each step compiles and passes the touched tests; commit after each. The ratio (step 0) is done.

### Step 1 — data and export (one migration) — Sergio
- **S1 data:** §1.1 table + `brews` change, `from21To22`, make-migrations; `core/brew/blend.dart`; `partsCost`;
  `BrewDraft.parts`, `BrewPart`, `BrewEntry.parts`, `_joined` fold, create/update parts + depletion set; stock
  query, `remainingGrams`, lot/coffee delete checks (§1.4).
- **S2 export:** §2 (registry entry, references, `_checkLinks` scope, `_checkBlends`, `checkBrewLotRow`,
  `exportSteps[21]`, CSV columns).
- **T1** (Tommaso): `migration_v21_v22_test.dart` (AC13); export: `v21.json` fixture + step + round trip, one
  refused-blend table test (AC14 cases as one parametrized test), merge follows the brew (AC15); `blend_test.dart`
  (`checkBlend`, `blendPercents` 34/33/33 and zero total, `blendByCoffee`); stock: one test for a blend's two bags
  + edit moving grams (AC6–7). Existing guards (`exportTables`, FK map, `exportSteps` keys 1..21) updated, not
  duplicated.

### Step 2 — kit and strings — Dario
- **D1:** §3.2 (`showLotSheet` extraction, `LotField` params, `PickerField.clearTooltip`, `NumberField.readOnly`,
  `BrewValuesFields.computedLabels`, `SplitBar`, `AppColors.splitColors`), §5 strings, `docs/DESIGN.md` kit lines.
- **T2:** `split_bar_test` (segments by value, legend %, one semantics node, hidden below 2 parts).

### Step 3 — readers (compile-error checklist §3.5) — Sergio
- **S3:** labels, detail, compare + pick, grind hints, share card, reminders, bag history, CSV, brew again (§3.4),
  stats SQL (§3.6).
- **T3:** `stats_repository_test` one blend scenario (AC11: grams, counts, weighted average, priced rule, origin
  filter) + query-plan test still green; `brewAgainStart` blend (merge of parts, switch); `grindHints` by coffee
  set; diary/detail text of a blend (one widget test).

### Step 4 — brew form — Sergio
- **S4:** `BrewBlendController`, `BrewBlendFields`, form and screen wiring (§3.3).
- **T4:** one brew form widget test walking AC3–AC5 and AC8 (add, sum, read-only Dose, bar, remove, part error),
  one save test (AC6 grams per bag).

### Step 5 — wrap-up
- Full suite once, `flutter analyze`. No native code changes: no APK/iOS build needed (speed rule). Rita review (one
  round). Arturo: ARCHITECTURE doc pass against what landed. Carlo: CHANGELOG, ROADMAP.
- **Lean tests:** about **12 new tests** in total; update the existing ones that break (BrewEntry, LotField `grams`,
  CSV header snapshot, fixtures) instead of adding parallel ones. No language × theme matrix.
- Coordinator emulator check: blend of two bags end to end (form, stock of both bags, diary, detail, share card,
  Stats coffee list). iOS: compile check only.

## 8. Coordinator decisions to validate (summary)
BL3 (max 5, one row per bag, same coffee twice allowed), BL4 (`brews.lotId` removed), BL8 (when the add button
shows), BL9 (prefill), BL11 (✕ = remove), BL12 (colours, rounding), BL14 (recipe keeps the parts), BL16 (a blend with
an unpriced bag is not priced), **BL17 (whole brew counts per coffee, share-weighted average)**, BL18 (filters keep
matching parts), BL19–BL24 (titles, detail layout, brew again, same-coffee sets, share card, CSV).

## 9. Out of scope
Saved named blends (a "blend" entity or a blend recipe), blend percentages on recipes, splitting a removal (R17)
across bags, per-coffee TDS, a blend filter in Stats, more than 5 bags.

## 10. Deviations agreed during implementation

| # | Deviation from §0–§6 | Where |
|---|---|---|
| R20-D1 | **Grammi sits beside each bag**, not under it (f04daa6); the ratio pill is full width. BL9 and §3.3 item 2 read "beside". | `features/brew/ui/widgets/brew_blend_fields.dart`, `core/ui/ratio_pill.dart` |
