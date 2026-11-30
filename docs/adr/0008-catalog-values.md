# ADR-0008: One catalog for predefined + custom values

- Status: Accepted · 2026-11-30 (implemented in M2)
- Refines ADR-0002 (ids). Replaces the planned `flavor_tags` / `coffee_flavor_tags` tables in ARCHITECTURE.

## Context
F2 needs origin country, process, roast level and varieties as "predefined localized list + user-added
values" (owner decision 2026-11-29). F5 needs flavor tags (built-in + custom), and a coffee already has
flavor notes. The values must be exportable, merge-safe across devices, and usable in queries
(M8 stats by origin, M10 map by ISO country).

## Options
- **A. Built-ins as Dart const lists; only custom values in the DB.** Coffees store a string reference
  (a built-in key or a custom uuid).
  - Pro: nothing to seed.
  - Con: no FK integrity, and two namespaces share one column. Multi-valued fields (varieties, flavors)
    need JSON or extra tables, and stats joins become awkward.
- **B. One `catalog_items` table.** Built-ins are seeded rows with deterministic ids, and every coffee
  attribute goes through one link table. **(chosen)**
  - Pro: one FK-checked reference path for every attribute. Single vs multi is config, not schema. The
    export is self-contained. M5 flavor tags reuse it as they are.
  - Con: about 130 rows are inserted-or-ignored on every open (a few ms). Built-in ids are not UUIDs.
- **C. One table per list** (origins, processes, ...).
  - Con: N copies of the same table, repository and picker. This breaks golden rule 2.

## Decision (B)
- Table: `catalog_items(id, kind, builtInKey?, label?, createdAt, updatedAt)`, with a unique key on
  `(kind, builtInKey)`.
- `CatalogKind` is an enum that also holds the config: `multiple`, `sortByLabel` and the ordered
  built-in keys. There are no per-kind code branches outside the enum and the label switch.
- Built-in rows:
  - The id is `<kind>:<key>` (e.g. `origin:ET`), so two devices agree and merge works.
  - Timestamps are fixed at `2026-01-01T00:00:00.000Z`. `label` is null.
  - They are seeded with insert-or-ignore in `beforeOpen`. Adding a built-in is a code change with no
    migration. Built-in keys are data: they are never renamed or removed.
- Display labels:
  - A built-in label comes from one ICU `select` ARB message per kind (e.g. `catalogOrigin(key)`).
  - An empty result (an unknown key, e.g. from a newer app's export) falls back to the raw key.
  - A custom item shows its `label`.
- Origin: the built-in key **is** the ISO 3166-1 alpha-2 code, so origins are ready for the M10 map.
  Custom origins have no ISO code in M2. M10 may add an optional mapping column.
- Coffee attributes: a link table `coffee_catalog_items(coffeeId, itemId)` holds every kind. The
  repository allows at most one item per single-valued kind, so flipping a kind to multi-valued
  (e.g. origin for blends) needs no migration.
- Flavor (F5) is `kind = flavor`. M2 seeds a starter list (our own selection of common cupping terms),
  so M5's built-ins do not duplicate custom notes users created in M2. M5 adds categories as data
  and `brew_flavor_tags(brewId, itemId)`.
- Renaming and deleting custom values are deferred to M3's generic list/edit scaffold.

## Consequences
- The ARCHITECTURE data model drops `coffees.originCountry/varieties/process/roastLevel`, `flavor_tags`
  and `coffee_flavor_tags`.
- Export gains `catalogItems` and `coffeeCatalogItems`. Built-in rows are exported too, so an import
  never meets a dangling reference.
- A test checks that every built-in key has a non-empty label in every shipped locale.
