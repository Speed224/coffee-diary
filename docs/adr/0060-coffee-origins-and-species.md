# ADR-0060: Coffee origins (roaster blends) and species; part of schema and export v22

- Status: Accepted · 2026-12-08 (to be implemented in R20 with ADR-0059 in the **same** v21 → v22 migration and
  `exportSteps[21]`; spec `docs/specs/r20-roaster-blends-species.md`)
- Builds on ADR-0008 (catalog values), ADR-0010/0020 (export, merge, link tables), ADR-0025 (stats SQL), ADR-0042
  (altitude), ADR-0043 (catalog sync targets), ADR-0050 (coffee links), ADR-0059 (brew parts, share rules).

## Context
The owner (R20, 2026-12-08) wants a **coffee** to be a roaster blend of several origins, each with species, country,
region, varieties, process, altitude and an optional percentage; one origin = single origin, two or more = blend
(derived). Species is new: built-ins Arabica, Robusta, Liberica, Excelsa. Until v21 a coffee has one country and one
process (single-valued catalog links), varieties (multi-valued links), and `region`, `altitudeMinM/MaxM` columns.
R20 is unreleased, so this joins ADR-0059's v22 instead of a v23.

## Options
1. **Child table `coffee_origins` + link table `coffee_origin_items` for the per-origin catalog values; the moved
   coffee columns and links removed (chosen).** One shape: a single-origin coffee is one origin row.
2. **Keep the coffee's fields as "origin 1" and add a table for extra origins.** Two shapes for every reader and
   filter; rejected (same reasoning as ADR-0059 option 2).
3. **Catalog FK columns on the origin row** (`countryId`, `processId`, `speciesId`) + a link table for varieties.
   Two mechanisms for catalog usage, delete guard, replace and import kind checks; rejected: one link table keeps
   `CatalogRepository`'s one-list rule and the import's `checkSingleValued` per parent.
4. **Add an origin index column to `coffee_catalog_items`.** Its PK `(coffeeId, itemId)` forbids the same variety in
   two origins (Bourbon from Brazil and from Ethiopia); changing the PK touches every catalog path. Rejected.
5. **Species as an enum column** (text with fallback, like `BurrType`). Rejected: the owner expects more species
   later; a catalog kind gives custom values, localized built-in labels, sync targets and the label-reading lexicon
   with no new code.

## Decision
- `coffee_origins(id, coffeeId → coffees cascade, position, percent 1–100 nullable, region, altitudeMinM,
  altitudeMaxM)`, index on `coffeeId`, no timestamps (it follows the coffee). `coffee_origin_items(originId →
  coffee_origins cascade, itemId → catalog_items restrict)`, PK `(originId, itemId)`, index on `itemId`.
- `coffees` loses `region`, `altitudeMinM`, `altitudeMaxM`; `coffee_catalog_items` keeps roast level and flavour.
  `farm` stays on the coffee.
- `CatalogKind.species` (single, built-ins `arabica, robusta, liberica, excelsa`), appended last. Where a kind lives
  is data: `CatalogKind.perOrigin` (`species, origin, process, variety`) and `originKinds` (block order).
- 0..5 origins; percent rules and effective shares in one pure file (`core/stock/coffee_origins.dart`:
  `checkOriginPercents`, `originShares`, `speciesMix`); the stats SQL mirrors `originShares` and is tested against it.
- **Migration** (inside `from21To22`): one origin row per coffee that has any origin data, id `<coffeeId>:origin`
  (deterministic, so the DB step and `exportSteps[21]` agree); the origin/process/variety links move to it; no species
  is set (never guessed, also not from the Robusta/Liberica varieties); `alterTable` drops the three coffee columns.
- **Export**: arrays `coffeeOrigins`, `coffeeOriginItems` right after `coffees`; both are registry links. `ExportLink`
  gains `onlyKinds` (a set) and a nullable `itemColumn`; the importer's merge records a link table's inserted keys as
  winners, so a link of a link follows its parent (origin items → origin → coffee).
- **Stats**: a country's grams and score weight = bag share × origin share; counts stay whole (ADR-0059's rule).
- **Coffee links** (ADR-0050) are unchanged: format v1 carries the first origin only.

## Consequences
- `CoffeeView.items` stays the union of coffee and origin values, so most readers do not change; the form, detail,
  share card, stats origin group and filters, CSV, catalog repository, sync uses and the import checks do.
- A v22 file is refused by older apps. Coffees migrated from v21 have no species until the user sets one.
- Not done: coffee link v2 with origins, species filters, species mix of a brew (spec §9).
