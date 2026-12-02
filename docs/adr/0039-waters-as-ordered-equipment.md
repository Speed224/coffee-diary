# ADR-0039: Waters as user-ordered equipment, one column per analysis value, a brew-level link

- Status: Accepted · 2026-12-02 (implemented in R4, rc.8, schema **v10**, spec `docs/specs/r4-waters.md`).
  The "No built-in waters" point is **superseded by ADR-0040** (preset waters, R5).
- Builds on ADR-0011 (equipment, FK rules), ADR-0012 (`EntityListPage`), ADR-0035 (nullable value columns on
  equipment), ADR-0038 (`sortOrder`), ADR-0024 (label reading as data) and ADR-0010/0020 (export, import).

## Context
The owner wants a "Waters" list like grinders: a brand and the values printed on a bottle label (dry
residue at 180 °C, calcium, magnesium, sodium, potassium, bicarbonate, chloride, sulfate, nitrate, pH), read
from the label with the on-device OCR. Every brew can name the water it used, like the grinder. The water
shows in the diary, on the share card and in the stats filters.

Rules that apply: behaviour is data and no parameter copies (rule 2), every stored field is exported (rule 4),
offline (rule 1), no new dependency (rule 3).

## Options for the analysis values
1. **A JSON object column** (`values TEXT`, `{"calcium": 39.8, ...}`). A new value needs no migration, but the
   export carries an untyped nested object, SQL cannot read one value (stats), and the import still needs a
   per-key check. Rejected.
2. **A child table** `water_values (waterId, param, value)`. One more export array and link-table merge rules
   for at most ten fixed values. Rejected (same reasoning as ADR-0035 option 2).
3. **One nullable `REAL` column per value. (chosen)** Typed, flat in the export, SQL-readable. Ten columns.
   A new value is a migration, which is acceptable: water chemistry for coffee needs no more than these.

## Options for sharing code with grinders
1. **One `equipment` table with a `kind` column** (grinder | water). Grinders and waters have different value
   columns; most columns would be null for half the rows, and every query would filter by kind. Rejected.
2. **Copy `GrindersRepository`, `GrindersScreen`, `GrinderField` into water versions.** Breaks rule 2.
   Rejected.
3. **Two tables, one shared row interface. (chosen)** Both drift data classes extend `OrderedItem`
   (`@DataClassName(..., extending: OrderedItem)`; `id`, `name`, `notes`, `sortOrder`, `archived`). The shared
   code is written once against it:
   - `sortByUserOrder<T extends OrderedItem>` (replaces `sortGrinders`);
   - `OrderedRows<T>`: `reorder`, `setArchived`, the next position (ADR-0038 rules);
   - `orderedSections<T>`: the two `EntityListPage` sections (user order, archived) and the row actions;
   - `OrderedItemField<T>`: the optional picker with search and create-on-the-spot (`GrinderField` and
     `WaterField` become thin providers-to-widget wrappers).
   Brew methods stay apart: built-ins, nullable `name` and hide-instead-of-archive make them a different
   shape (ADR-0011).

## Options for the brew link
1. **A `BrewField.waterType` method field.** Water is not method behaviour: every method uses water. A
   persisted-enum change, and users would have to turn it on per method. Rejected.
2. **Part of `BrewValues` (and so of recipes).** Picking a recipe overwrites every value field (B4), so a
   recipe without water would clear the water. Rejected for now.
3. **A brew-level `brews.waterId`, like `lotId`. (chosen)** Nullable, `REFERENCES waters ON DELETE RESTRICT`
   (archive instead, like grinders), index `brews_water`. Not on recipes. A new brew starts with the water of
   the most recent brew while that water is active (a household constant, unlike grind values).

## Decision
- Table `waters` (`EntityColumns` + `name`, `brand?`, `kind` (`WaterKind`: `bottled | tap | filtered |
  recipe`, text enum, default `bottled`), `tdsMgL?`, `calciumMgL?`, `magnesiumMgL?`, `bicarbonateMgL?`,
  `ph?`, `sodiumMgL?`, `potassiumMgL?`, `chlorideMgL?`, `sulfateMgL?`, `nitrateMgL?`, `notes?`, `sortOrder`,
  `archived`). `brews.waterId`. Schema **v10**: `create(waters)`, `addColumn(brews.waterId)`,
  `create(brews_water)`; `exportSteps[9]` is the identity (a v9 file has no waters and no `waterId`).
- Limits are data on the `WaterParam` enum (`core/equipment/water_params.dart`, pure Dart): mg/L values
  0–20,000, pH 0–14, at most 2 decimals; `checkWaterValues` is the one rule (repository, import, form,
  parser plausibility). Too many decimals are rejected, never rounded (as `checkBrewValues`); only the label
  parser rounds what it read.
- **Derived, never stored:** total hardness as CaCO₃ = 2.497·Ca + 4.118·Mg (mg/L; needs both), in French
  degrees = mg/L CaCO₃ ÷ 10; alkalinity as CaCO₃ = 0.8202·HCO₃⁻ (mg/L). Pure functions next to the limits.
- **Label reading:** a pure-Dart parser (`features/scan/data/label_water.dart`) with its words as data
  (`label_water_words.dart`: names in IT, EN, DE, FR, ES, PT; chemical formulas; "below" and "absent" words;
  units), on the same OCR channel and capture flow. Name phrases are matched exactly on folded tokens (no edit
  distance: "nitriti"/"nitrati" are one letter apart). The value is the first number after the name on the
  line, skipping formula digits and temperature qualifiers ("a 180 °C"), else a number-only line on the same
  row to the right. A shared review step (chips, Fill, nothing saved before the form's Save). Shared pieces are
  extracted, not copied: phrase matching (from the bag-facts headings), the row test (`isRightOf`), the OCR page
  cache (`OcrPages`) and the review's reading life cycle (`LabelReading`).
- **No built-in waters.** Bottled analyses differ by source and change with each new analysis; we cannot keep
  them true offline, and "tap water" has no values worth seeding. Built-in rows would also bring the ADR-0008
  machinery (fixed ids, l10n names, never deleted) for no benefit.

## Consequences
- One table, one brew column, one index, one persisted enum (`WaterKind`: a new value bumps `schemaVersion`).
  No dependency, no permission, no network.
- `Grinder` changes its superclass only (no schema change); `sortGrinders` call sites move to
  `sortByUserOrder`.
- Export arrays gain `waters` after `grinders`; older apps refuse v10 files (ADR-0010).
- A "<0,1" label value is stored as 0.1 (the bound): there is no "below" flag column. Negligible for coffee
  chemistry; the chip in the review says "< 0.1".
- Later, without a schema change: average score by water (`StatsGroup.water`), °dH display. Water on recipes
  needs a `recipes.waterId` column and its own migration.
