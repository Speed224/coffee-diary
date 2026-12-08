# ADR-0059: Brew parts table for blends; schema and export v22

- Status: Accepted · 2026-12-08 (to be implemented in R20, schema **v22**; spec `docs/specs/r20-blend-ratio.md` §1–2)
- Builds on ADR-0009 (stock usage and depletion), ADR-0010/0020 (export, import, merge; link tables follow their
  parent), ADR-0025 (stats as live SQL aggregates), ADR-0054 (removals; correlated subqueries for child sums),
  ADR-0055 (opened date derived from the first brew).

## Context
The owner (R20, 2026-12-08) wants a brew to use several coffees (bags), each with its own grams; the dose becomes
their sum and each bag's stock drops by its own grams. Until v21 a brew points at **one** bag (`brews.lotId`,
nullable) and its `doseGrams` is what that bag loses. Stock, stats (per coffee, origin, roaster, cost per cup),
the diary, detail, compare, share card, CSV, brew again and grind hints all read that one bag.
Golden rule 4: the new data is exported and imported in the same change; older backups must still import.

## Options

1. **Child table for every brew with a bag; `brews.lotId` removed (chosen).** `brew_lots(brewId, lotId, grams,
   position)`, PK `(brewId, lotId)`; one row for a single-bag brew (grams = dose), 2–5 rows for a blend
   (dose = Σ grams). One shape for every brew: every reader handles a list, never "the bag or the parts".
2. **Child table only for blends; `brews.lotId` kept for single-bag brews.** Smallest migration, but two shapes:
   every reader (stock sum, stats, labels, CSV, export) needs both paths and a rule for which one wins. Rejected:
   reuse over copies.
3. **Child table for every brew + `brews.lotId` kept as a denormalised "first bag".** Old queries keep working,
   but the same fact is stored twice: import must check they agree, merge can make them disagree, and stats on
   the first bag would silently ignore the other coffees. Rejected.
4. **A JSON column `brews.parts`** (`[{lotId, grams}]`, like `pours`). Merge and export ride on the brew row for
   free, but there is no foreign key (a bag in use could be deleted; import needs its own reference walk), the
   stock sum and every stats grouping would go through `json_each` over all brews, and no index can serve "the
   brews of this bag". Rejected: stock is the hot path and integrity matters more than a few lines of merge code.

## Decision
- **Table** `brew_lots` (drift `BrewLots`, data class `BrewLot`): `brewId` → brews **cascade**, `lotId` → lots
  **restrict**, `grams` REAL (1–1000, ≤ 1 decimal), `position` INTEGER (0-based order). PK `(brewId, lotId)` (a bag
  at most once per brew); index `brew_lots_lot (lotId)` for the stock query. No id and no timestamps: a link
  table that belongs to its brew, like `rating_flavor_tags`.
- **Invariant**, checked by one pure rule `checkBlend` (`core/brew/blend.dart`) in the repository and in import:
  0..5 parts, distinct bags; one part → its grams equal the brew's dose; 2+ parts → the dose equals Σ grams
  rounded to 0.1 g and stays within the dose limits. A bag-less brew has no parts and keeps its typed dose.
- **Writes**: only `BrewsRepository` writes `brew_lots`, replacing a brew's rows with the brew row in one
  `DepletionService.track` over the old and new bags; every change bumps the brew's `updatedAt`.
- **Derived values** stay derived: remaining grams = weight − (Σ the bag's part grams + Σ removals); percentages,
  per-coffee grams and costs are never stored.
- **Stats** read one row per part: grams and cost by each coffee's share; whole brew counts per coffee; the
  average score weighted by share; a brew is priced only when every bag it used has a price (spec BL15–BL18).
- **Migration** `from21To22`: create the table and index; `INSERT … SELECT id, lot_id, dose_grams, 0 FROM brews WHERE
  lot_id IS NOT NULL`; `DROP INDEX brews_lot` (drift's `alterTable` re-creates a table's old indexes from
  `sqlite_master`, and this one would point at the dropped column); `alterTable(TableMigration(schema.brews))`
  to drop `lot_id`. Brew `updatedAt` unchanged.
- **Export v22**: array `brewLots` right after `brews` (`brewId, lotId, grams, position`, rows by PK); `brews` loses
  `lotId`. Registry entry with `ExportLink(parentKey: 'brews', parentColumn: 'brewId', itemColumn: 'lotId')`, so
  merge replaces a brew's parts only when the file's brew wins (the existing link path, no new merge code).
  `_checkLinks` applies its catalog-kind rules only to links whose items are catalog items; a new `_checkBlends`
  runs `checkBlend` per brew. `exportReferences`: `brewLots: {brewId → brews, lotId → lots}`; `brews.lotId` gone.
- **`exportSteps[21]`** (`_v21To22`) turns each brew's `lotId` into one `brewLots` row (grams = `doseGrams`,
  position 0) and removes the key; v1–v21 files import through it. Fixture `test/fixtures/export/v21.json`.
- **CSV** stays one row per brew; coffee cells list each part (spec BL24) plus a `coffeeGrams` column.

## Consequences
- `BrewEntry.lot` / `.coffee` become `parts` (`List<BrewPart>`): every reader is revisited (spec §3.5), the compiler
  lists them. "Same coffee" becomes "same set of coffees" (compare, grind hints).
- Rows multiply in the diary query (brews × parts) and are folded in Dart; at ≤ 5 parts per brew this is cheaper
  than a second stream.
- A v22 file is refused by older apps, as with every bump. A downgrade is not supported (as always).
- Registry guard tests cover the new table (export list, FK map vs `PRAGMA foreign_key_list`, `exportSteps` keys
  1..21); the migration test covers v21 → v22 with `PRAGMA foreign_key_check`.
- Not done: named/saved blends, blend shares on recipes, removals split across bags (spec §9). Any of them is a
  new decision.

## Notes
- 2026-12-08: the same v22 migration (`from21To22`) and `exportSteps[21]` also carry ADR-0060 (coffee origins and
  species). R20 is unreleased, so no v23. Stats country shares = this ADR's bag share × ADR-0060's origin share.
