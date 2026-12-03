# ADR-0049: Guided recipes — one ordered step list for every recipe plan, a guided mode of the brew timer

- Status: Accepted · 2026-12-03 (R12, schema **v17**, to be implemented in R12, spec `docs/specs/r12-guided-recipes.md`)
- Supersedes ADR-0047 §3 (the recipe pour plan as `recipes.bloomPourGrams` + `recipes.pourGrams`, "grams only: the
  owner did not ask for planned times"). The rest of ADR-0047 (grams per pour on brews, the water rule, Coffee in
  cup, retention) stands.
- Amends ADR-0044 (the timer gains a guided mode: auto marks, Next step, Pause as a hold) and ADR-0034 (which cue
  the guided events play). Builds on ADR-0010/0020 (export, import), ADR-0011 (methods as data), ADR-0043 (sync).

## Context
The owner wants a recipe type "where times and doses are fixed and it only tells you how to make it and how much
to pour in real time; we have no scale". His answers (binding): the guide says how much to pour and estimates what
should be in by now; times are recorded from the plan with no taps; Pause/Resume, Undo and a Next step stay; a
recipe can also have action steps (a fixed set with icons, and free text); three or four classic guided recipes
ship in the sync dataset.

ADR-0047 gave recipes a pour plan of grams only: `bloomPourGrams` REAL and `pourGrams` (JSON array of numbers).
A guided plan needs, per step, a kind, a start, an end for water and grams, interleaved in time with actions.
Golden rule 2 forbids a second, parallel plan model next to the first.

## Options — the plan model
1. **Keep the two v16 columns and add `pourTimes` + `actions` columns.** Four columns describe one plan; the time
   list can disagree in length with the grams list (the reason ADR-0044 and 0047 refused parallel lists), and
   actions must be merged back into time order by every reader. Rejected.
2. **Turn `pourGrams` items into objects (`{grams, startMs, endMs}`), add bloom time columns and an `actions`
   column.** Still three places for one ordered sequence; the Blooming stays special in the schema. Rejected.
3. **A `recipe_steps` child table.** A step has no identity of its own; one row per recipe keeps export, merge by
   `updatedAt` and the sync baseline (one content string per record) simple — the ADR-0013/0044/0047 reasoning.
   Rejected.
4. **One ordered list `recipes.steps` replacing both columns (chosen).** Each item is `{kind, startMs?, endMs?,
   grams?, text?}`, kinds `bloom`, `pour`, six fixed actions, `note`. **A grams-only plan is the same list without
   times**, so a v16 plan migrates losslessly (`legacyRecipePlan`) and the ADR-0047 recipe UI keeps working on it.
   Times are all-or-none: a plan is guided exactly when its steps have times (derived, no flag that could
   disagree). Field names reuse the brew pour vocabulary (`startMs`, `endMs`, `grams`), so a planned pour reads
   like a recorded one.

## Decision
1. **Data (schema v17).** `recipes.steps` TEXT NULL (`RecipeStepsConverter`; strict `fromJson`, tolerant
   `fromSql`; canonical `toJson` with null keys left out; empty → null). `recipes.bloomPourGrams` and
   `recipes.pourGrams` are dropped, `PourGramsConverter` and `PourPlan` deleted; `RecipePlan`
   (`core/brew/recipe_plan.dart`) is the one plan type and `checkRecipePlan` the one rule (repository, import,
   sync, form). `RecipeStepKind` is a persisted enum (a new kind bumps the schema). Water steps follow the
   method (`RecipePlan.only`: Blooming needs `BrewField.bloom`, pours need `pours`); actions and notes fit every
   method. Brews are unchanged: a guided brew stores ordinary marks and grams; actions are never recorded.
2. **Migration.** v16 → v17: add `steps`, fill it from the two columns in Dart (raw SQL, v16 column list), drop
   them; **no `updatedAt` bump** (same content, new shape; an old backup converted by the export step merges as a
   tie). The same step rewrites every `sync_records` baseline of target `recipes` with
   `upgradeLegacyRecipeJson`; otherwise `SyncContentEquality` would see `pourGrams` in the baseline and `steps` in
   the row, call the record edited and release it. `exportSteps[16]` applies the same function to `recipes` rows
   and to `recipes` baselines in `syncRecords`; fixture `v16.json`.
3. **Sync.** The `recipes` target moves to record schema **3** (`steps` instead of the two keys). A small
   `SyncTarget.upgrade` hook converts records of datasets with `schemaVersion ≤ 2` through the same
   `upgradeLegacyRecipeJson`, so an older third-party dataset keeps working and lands on the same content as a
   migrated baseline (no spurious update). One function, four callers (DB rows use `legacyRecipePlan` directly).
   The default source gains `data/recipes.json` with three guided recipes.
4. **Timer.** Options: a separate `GuidedTimer` (a second state machine for the same marks: rejected, rule 2) or
   **a guided mode of `BrewTimer` (chosen)** that fires the same transitions the buttons use (end of the Blooming
   water, start pour with its auto-close of the bloom, end pour) at planned instants. The plan is attached while
   idle and fixed at Start; detaching while paused makes the rest manual.
   - Pending events are `atMs + shift` in elapsed time. Paused time is not counted (ADR-0044), so a pause needs no
     shift. **Next step** fires the next group of events now and sets `shift = now − atMs` (always ≤ 0): one
     scalar is enough because a skip always moves every later event. `shift`, the fired count and the cue
     position are in the undo snapshot.
   - `tick()` (called by the bar's ticker and before every guided tap) records due events **at their planned
     instants**, so a late frame or a return from the background never skews the data, and returns at most one
     cue.
   - **Pause is a hold** in guided mode: open parts stay open and close at the total only in `marks`/
     `toTiming()`; Resume continues them, so a paused pour is not split. Manual mode keeps ADR-0044's Pause.
   - Invariant: every guided timing passes `checkBrewTiming`; zero-length parts at a pause are dropped.
5. **Cues (ADR-0034 amended).** `stepSoon` (3 s before a group, not within 4 s of the previous one) → `mark`;
   `stepDue` → `edge`; `stepSkipped` (Next) → `mark`. Same settings, same channel and sounds; keep-awake
   unchanged (setting, on by default).
6. **Derived, never stored.** The live estimate (linear over each water window), the running total, the next
   step and "over the plan" are computed by the pure `guideProgress` (`core/brew/guided_plan.dart`).
7. **CSV.** No change: recipes are not in the CSV and guided brews are ordinary rows.

## Consequences
- One plan type for grams-only and guided recipes; the recipe form switches between two views of it
  (`RecipePlanController`), the brew form keeps `PourGramsController` for grams beside the timer.
- Schema v17, one migration test, one export fixture, one sync test; no new dependency, permission or asset.
- A plan's time order is canonical (stored sorted). Amended by R13: guided rows can be reordered between the
  existing time slots (`moveStep`: a step takes the start of the slot it lands in and keeps its window length);
  the Blooming is pinned at 0:00 and blank-time rows have no moves, so the stored list stays sorted.
- The built-in AeroPress has no timed pours, so it cannot guide a second pour until its user turns Pours on;
  changing that default is left to a later decision (spec §13 Q1, ADR-0011 content rule).
- Cues run only while the app is in the foreground (B17); missed steps are recorded at their planned times.
