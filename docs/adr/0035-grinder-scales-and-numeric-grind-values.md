# ADR-0035: Grinder click/RPM scales on the grinder, numeric grind values on brews and recipes

- Status: Accepted · 2026-11-30 (to be implemented in F1, schema **v8**, spec `docs/specs/f1-owner-feedback.md`)

## Context
The owner wants grinders to carry optional click settings (min, max, step) and, for electric grinders, an
optional RPM range; the brew form then offers sliders instead of the free-text grind setting. Brews today
store `grinderId` + free-text `grindSetting` (ADR-0011, M3/M4). Rules that apply: behaviour per method or
entity is data (rule 2), every stored field is exported (rule 4), editing never drops stored data (B11), and
the merge/import pipeline validates every row with the same checks as the repositories (ADR-0020).

## Options
1. **New `BrewField` values `grindClicks`, `grindRpm`** shown per method.
   Con: whether a slider makes sense depends on the **grinder**, not the method; users would have to edit
   every method; a persisted-enum change. Rejected.
2. **A `grinder_scales` child table** (kind, min, max, step). Con: one more table, export entry, merge link
   rules — for at most two fixed scales. Rejected.
3. **Nullable columns on `grinders` + two numeric columns on `brews` and `recipes`. (chosen)**

## Decision
- `grinders`: `clickMin REAL?`, `clickMax REAL?`, `clickStep REAL?`, `rpmMin INTEGER?`, `rpmMax INTEGER?`.
  Clicks are all three set or all null; RPM both set or both null. `clickStep` ∈ {1, 0.5, 0.25, 0.1}; RPM step
  is a constant 10. One rule `checkGrinderScales` (`lib/core/equipment/grind_scale.dart`) used by the
  repository, the import check and the form.
- `brews` and `recipes`: `grindClicks REAL?` (0–999, ≤ 2 decimals), `grindRpm INTEGER?` (10–5000). They belong
  to the `grindSetting` method field (shown, kept and dropped with it by `BrewValues.only`), so no `BrewField`
  change. Checked by `checkBrewValues` with **fixed** limits, never against the grinder's current scale: editing
  a grinder's range must not make old brews invalid or un-importable.
- The form derives the controls from the chosen grinder (data, no method branch): click scale → clicks slider
  instead of the text field; RPM scale → RPM slider; no scale → the text field as before. A stored value is
  always shown (B11): out-of-range values widen the slider, values without a scale get a plain number field.
  Picking another grinder clears clicks and RPM (they are grinder-specific); the text setting stays.
- Migration v7 → v8 = `addColumn` × 9; `exportSteps[7]` identity (a v7 row has no such keys → null).
  Brews CSV gains `grindClicks` and `grindRpm` columns after `grindSetting`.

## Consequences
- Nine nullable columns, no new table, no enum change, no cross-row import rule.
- Clicks without a grinder can only come from a hand-made import; accepted (harmless, shown as stored).
- A later "per-grinder default value" or "remember last clicks per coffee" can build on these columns.
