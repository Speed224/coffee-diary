# ADR-0061: Dial-in suggestions: rules as code with data tables, method brew style and quick taste (schema and export v23)

- Status: Accepted · 2026-12-19 (to be implemented in R22, schema **v23**; spec `docs/specs/r22-suggestions.md`)
- Builds on ADR-0010/0020 (export, import, merge), ADR-0011 (method behaviour is data), ADR-0035 (grinder scales),
  ADR-0043 (sync targets), ADR-0052/0058 (text enums with a fallback), ADR-0058 (TDS and extraction yield),
  ADR-0026 (own chart painters).

## Context
The owner approved a dial-in assistant (R22): from the brews of one coffee on one method it proposes ONE change
for the next brew, with the reason and a confidence level. It must be general ("voglio qualcosa di più
generale"): the same rules for every user, method, grinder and roast, with per-method and per-grinder numbers as
data (golden rule 2). A quick taste "Com'era?" (five choices) is saved with the brew, so it must be exported
(golden rule 4). The rules come from an approved research prototype and a check against peer-reviewed studies.

Three questions: where the rules and their numbers live; how a method says which family it belongs to
(flow-through, where total time is a result, or immersion, where steep time is a lever); where the quick taste is
stored.

## Options and decisions

### Rules and numbers
- **A sync dataset in `data/`** (rules or per-method numbers downloaded by "Sync online"). Rejected for now: a core
  feature would depend on an online step to be useful (offline first), it needs a second schema and validator,
  and the numbers are still starting points to tune. Possible later as an optional override of the same tables.
- **Numbers as method/grinder columns the user edits.** Rejected: the owner does not want numbers he cannot read
  ("non capisco i magic number"); it would also need migrations for every tuning change.
- **A learned model over the user's brews.** Rejected: a few brews per coffee, opaque reasons, no confidence the
  owner can read.
- **Chosen: a pure Dart engine (`core/brew/dial_in.dart`) and one const data file (`core/brew/dial_in_config.dart`).**
  Method numbers are keyed by `BuiltInMethod`, with one default per family for every other method; roast
  temperature bands are keyed by the built-in roast level keys; thresholds, flavour-tag groups and the cited
  studies are consts. The rules never name a method or a grinder. Tuning = editing a table in one file, with
  table-driven tests.
- **Grinder step without new columns:** the smallest change worth tasting is derived from the existing scale
  (`clickStep`, doubled when the scale has 30+ positions); no scale = words only. A per-grinder "taste step" or
  "finer is higher" column was rejected until a real grinder needs it.
- Suggestions, targets and readings are derived on every build, never stored or exported.

### Method family: `brew_methods.brewStyle` TEXT NULL
- **Infer from fields or icon** (pours → flow-through, press icon → immersion). Rejected: AeroPress has a bloom but
  steeps; a synced "Kalita" record has no pours; icons are cosmetic.
- **Chosen: a nullable text column** `percolation` | `immersion` (null = no suggestions), a text enum with a
  fallback like `BurrType`: unknown text is kept and read as null, so a later family needs no bump. Built-ins are
  seeded from a new `BuiltInMethod.style` (v60, chemex, hoop → percolation; aeropress, frenchPress → immersion;
  the rest null) and `resetBuiltIn` restores it; the user sets it in the method form for any method. The
  "untouched built-in" content check of later default changes includes it.
- **Sync:** the `methods` target becomes record schema 2 with optional `brewStyle`; schema 1 baselines stay equal
  (missing key = null), nothing is released.

### Quick taste: `brews.quickTaste` TEXT NULL
- **In `ratings`.** Rejected: a rating requires an overall score, and the quick taste exists exactly for brews
  without one.
- **As a flavour tag.** Rejected: tags hang on ratings, and the five choices are a reading, not a flavour.
- **Chosen: a nullable text column on the brew** (`sour` | `bitter` | `weak` | `flat` | `good`, text enum with a
  fallback). Written only by `BrewsRepository.setQuickTaste`, which bumps `updatedAt` (merge follows the brew
  row); the brew form never writes it and Brew again never copies it. The same `CupTaste` enum is the engine's
  taste reading, so there is one vocabulary.

### One migration and one export step
- DB `from22To23`: `addColumn` × 2 and one `UPDATE` per family for built-in rows (lists built from
  `BuiltInMethod.style`); `updatedAt` unchanged.
- `exportSteps[22]` = `_v22To23`: sets the default `brewStyle` on built-in method rows that lack the key (mirrors
  the DB step, so merging an old file never clears a built-in's style); `quickTaste` absent = null. Fixture
  `test/fixtures/export/v22.json`.
- Import checks: both values null or 1–32 characters (`invalidData`); blank → null. CSV gains "How was it" /
  "Com'era" before the overall score (localized value). No CSV column for the method style.

### Chart reuse
The page's small chart of trial times is the stats `BarChart` with a new optional target `band`. The chart files
move from `features/stats/ui/charts/` to `core/ui/charts/` (no feature imports another feature's `ui/`), which
also clears the year card's import debt. No chart package (ADR-0026 stands).

## Consequences
- A v23 file is refused by older apps, as with every bump. Merge needs no new code.
- Adding a built-in method's numbers or a roast band is a data edit plus a test row; adding a family is a new
  `BrewStyle` value (no bump) plus its rules.
- Custom methods (Kalita, Origami, Clever, batch brew) get the family's general numbers until the user's best cups
  set personal targets; the method form gains one choice.
- Every suggestion carries a confidence; rules without a supporting study (pours, pouring, temperature by roast)
  are "low". Studies are cited in the app by author, year and journal only.
- Registry and guard tests cover the new columns through the existing mechanisms (`exportSteps` keys 1..22,
  fixture, round trip, migration v22 → v23).
