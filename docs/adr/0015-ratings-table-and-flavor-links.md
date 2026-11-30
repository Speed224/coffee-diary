# ADR-0015: Ratings in a 1:1 table keyed by the brew; flavor tags link the rating to catalog `flavor` items

- Status: Accepted · 2026-11-30 (to be implemented in M5)
- Builds on ADR-0008 (one catalog; flavor = `kind = flavor`), ADR-0010 (row JSON, merge by `updatedAt`)
  and ADR-0013 (a brew is one row).
- Replaces the *planned* `brew_flavor_tags` table and `brewFlavorTags` export array in ARCHITECTURE
  (never built), and the planned `ratings.id`.

## Context
F5: a brew gets an overall score 1–10, optional scores 1–10 for aroma, acidity, body, sweetness and
aftertaste, flavor tags (built-in + custom, from the same list as coffee flavor notes) and free notes.
A brew is often rated later than it is logged (reminder, M5), on another screen. M4 makes
`BrewsRepository` the only writer of `brews`, inside `DepletionService.track`. M6 merges devices
row by row (newer `updatedAt` wins; link rows follow their parent). M8 averages scores in SQL.

## Options for where the rating lives
- **A. Columns on `brews`** (`overall`, five scores, `ratingNotes`; tags linked to the brew).
  - Pro: no join; 1:1 by construction.
  - Con: rating writes go through (or around) the brew writer and its depletion tracking. Rating on
    phone A and editing the dose on phone B conflict on one `updatedAt`: merge drops one of them.
    Two notes columns on one row. "Unrated" is `overall IS NULL` on a row that otherwise must be valid.
- **B. A `ratings` table with its own uuid `id` and a unique `brewId`.**
  - Con: two devices rating the same brew create two ids; merge-by-id then violates the unique key.
- **C. A `ratings` table whose primary key is `brewId`** (→ brews CASCADE). **(chosen)**
  - Pro: its own writer (`RatingsRepository`) and its own `updatedAt`, so a rating and a brew edit merge
    independently. 1:1 is the primary key. Merge upserts by `brewId`, so two devices agree. "Unrated" =
    no row (`LEFT JOIN … IS NULL`). Brew delete cascades.
  - Con: one LEFT JOIN in the diary query; `ratings` is the only entity table without an `id` column.

## Options for the score columns
- **One column per attribute** (`aroma`, `acidity`, `body`, `sweetness`, `aftertaste`, int?). **(chosen)**
  `AVG(acidity)` works in SQL (M8). A new attribute is a migration (rare; owner-defined list).
- A JSON map column or a `rating_scores(brewId, attribute, score)` table: flexible, but stats need JSON
  functions or pivots, and the export gets an extra array or an untyped object.

## Options for flavor tags
- **Link to the brew** (`brew_flavor_tags.brewId → brews`). Tag edits would have to bump the brew's
  `updatedAt` (the parent) and go through the brew writer again.
- **Link to the rating** (`rating_flavor_tags.brewId → ratings.brewId` CASCADE, `itemId → catalog_items`
  RESTRICT). **(chosen)** Tags are edited on the rating screen, together with the scores; the rating is
  their parent for merge, and removing a rating removes its tags. The column is still named `brewId`
  because it is the same value.

## Decision
- `ratings(brewId PK → brews CASCADE, overall int, aroma int?, acidity int?, body int?, sweetness int?,
  aftertaste int?, notes text?, createdAt, updatedAt)`. No SQL CHECKs; `checkRating` is the rule
  (1–10, overall required), as `checkBrewValues`/`checkBrewTiming`.
- `rating_flavor_tags(brewId → ratings CASCADE, itemId → catalog_items RESTRICT)`, PK `(brewId, itemId)`,
  index on `itemId`. Items must be `kind = flavor` (repository check). No second tag system.
- `RatingAttribute` enum (`aroma, acidity, body, sweetness, aftertaste`) drives the UI; the enum↔column
  mapping lives only in `RatingsRepository`.
- Saving a rating upserts the row (keeps `createdAt`, bumps `updatedAt`) and replaces its tag links in
  one transaction. Only `RatingsRepository` writes `ratings` and `rating_flavor_tags`.
- `CatalogRepository.watchUsage`, `deleteCustom` and `replace` cover both link tables (coffees and
  ratings) through one private list of link tables; `replace` bumps `updatedAt` of affected coffees
  **and** ratings.

## Consequences
- Export (schemaVersion 5): arrays `ratings` (keyed by `brewId`) and `ratingFlavorTags`; no
  `brewFlavorTags`. M6 merges ratings by `brewId`.
- ARCHITECTURE: `ratings` joins `settings` and the link tables as tables without an `id` column.
- Diary rows read the overall score through the existing joined brew query (one more LEFT JOIN).
