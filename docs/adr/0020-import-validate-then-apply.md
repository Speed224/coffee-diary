# ADR-0020: Import — read, migrate, normalize and validate first, then apply in one transaction

- Status: Accepted · 2026-11-30 (to be implemented in M6)
- Builds on ADR-0010 (row JSON, export schemaVersion = DB schemaVersion), ADR-0008/0011 (deterministic
  built-in ids), ADR-0012 (no tombstones) and ADR-0015 (ratings keyed by `brewId`).
- Corrected 2026-11-30 before implementation (cross-spec consistency pass): decision 3 now matches spec
  m6 §2.8 — references resolve inside the file in **both** modes (it said "file ∪ device for merge").
- Clarified 2026-11-30 before release (M6 review): decision 5 compares `updatedAt` at **millisecond**
  precision (sub-ms differences are ties); decision 7's Undo **swaps** (snapshots the current data before
  restoring, so an undo can be undone) and the page row asks a destructive confirm (spec m6 E9, §2.12).

## Context
F6 / N1: a backup must be re-importable on the same or another phone, in two modes: **replace** (wipe +
load) and **merge** (upsert by id, newer `updatedAt` wins; link rows follow their parent). Files can come
from an older app (lower `schemaVersion`), a newer app, or be damaged or hand-edited. A half-applied import
would be worse than none. Data must never be silently changed beyond normalization the app would do anyway.

## Options for failure handling
- **A. Best effort:** skip bad rows and dangling references, import the rest, report a count.
  - Con: a skipped lot silently drops its brews' stock link or forces more skips; the result is a state
    the app never produced, and "what was lost" is hard to show.
- **B. All-or-nothing (chosen):** read and check everything before touching the DB; any problem refuses
  the whole file with a message naming the problem (and the table/row for support). The apply step runs
  in one transaction with `PRAGMA defer_foreign_keys = ON`, so the SQLite FK check at commit is the
  backstop and a failure rolls everything back.

## Decision
1. **Pipeline** (pure Dart, run in `Isolate.run`): container (ZIP or a bare `data.json`) →
   `format == "coffee-diary"` → `schemaVersion` (> current: refused "update the app"; < current: migrated
   by `exportSteps`, one pure JSON step per DB version, identity allowed) → decode rows with drift's
   generated `fromJson(serializer: exportSerializer)` → **normalize** (one file) → **check** with the same
   rule functions the repositories use → references. Output: an `ImportPlan` (typed rows + summary).
2. **Normalization, in one place (`import_normalizer.dart`)** — only what the app itself would store:
   - settings through `AppSettings.fromJson` + the shared supported-locale rule;
   - date-only fields to `DateTime.utc(y, m, d)` of their UTC date; optional text trimmed, blank → `null`;
   - `BrewField` sets and pour marks through their converters (unknown names dropped, marks sorted).
   - **Kept as is**, because they are valid future values and display falls back: unknown built-in catalog
     keys (label = raw key, ADR-0008), unknown built-in method keys (`methodLabel` → key), unknown
     `MethodIcon` names (→ cup).
   - **Refused** (invalid data): unknown values of strict enums (`CatalogKind`, `RatioBasis`) — a newer
     app would have bumped `schemaVersion` (ADR-0011); built-in rows whose id is not `<kind>:<key>` /
     `method:<key>`; duplicate primary keys; values outside the domain rules.
3. **References:** every non-null reference must resolve to a row **in the file**, for replace and merge
   alike (exports are always complete; one rule, checked before the DB is touched). A dangling reference
   refuses the import (it is never "fixed" to null or skipped). Single-valued
   catalog kinds and flavor-kind tags are checked with the repositories' rules.
4. **Replace:** cancel pending reminders → safety snapshot → transaction: delete every data table, insert
   every file row (parents first), write the imported settings rows, re-seed built-ins (insert-or-ignore:
   an older backup gets the built-ins added since) → after commit, publish the settings through
   `SettingsController.change`.
5. **Merge** (per entity table, parents first): no device row → insert; file `updatedAt` > device
   `updatedAt` → overwrite the whole row with **upsert** (`INSERT … ON CONFLICT DO UPDATE`, never
   `INSERT OR REPLACE`, which deletes and cascades children); otherwise keep the device row (ties keep the
   device, so merging the same file twice changes nothing). Link rows (`coffeeCatalogItems`,
   `ratingFlavorTags`) follow their parent: when the file's parent won (inserted or newer), the device's
   links of that parent are replaced by the file's; otherwise the file's links are ignored. Ratings merge
   by `brewId`, independently of their brew. Device settings are kept.
6. **No tombstones** (ADR-0012): merge never deletes; a row deleted on this phone after the backup was
   made comes back. Two custom values with the same label (made on two phones) both survive; the user
   merges them with Coffee lists → delete → replace (M3 P13).
7. A safety snapshot (a normal export) is written to app storage before **every** import; "Undo" replaces
   the data with it.

## Consequences
- Every DB schema bump adds an `exportSteps` entry (identity allowed) and a fixture test; a test fails if
  the steps do not cover `1..schemaVersion-1`.
- Rule functions that are private helpers today (lot ranges, required names, single-valued kinds) move to
  public pure functions next to their repositories, which call them (no copies).
- An import never triggers depletion prompts or auto-archive: archived flags come from the file.
- M5's "a rating whose brew is absent after merge is skipped" becomes "refused" (one rule).
