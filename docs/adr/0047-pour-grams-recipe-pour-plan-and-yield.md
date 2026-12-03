# ADR-0047: Grams per pour, the recipe pour plan, and "Coffee in cup" on every method

- Status: Accepted · 2026-12-03 (R10, schema **v16**). §3 (the recipe pour plan columns) superseded 2026-12-03 by
  ADR-0049 (one `recipes.steps` list, schema v17).
- Amends ADR-0044 (a pour now carries optional grams; recipes now plan pours) and, for this one default
  change, the ADR-0011 rule for migrating built-in method defaults. Builds on ADR-0010/0020 (export, import) and
  ADR-0043 (recipes are a synced dataset).
- Owner requests (R10, confirmed): "a field to fill in after the brew with the total grams of coffee out", for
  every method; "indicate the grams of water for each pour", entered after the brew and planned in recipes.
  Coordinator addition (owner context): the cup is always a bit less than the water ("from 260 g of water I get
  about 220–230 g"); show what the grounds retained and estimate the yield.

## Context
`BrewField.beverage` (the yield) existed but only espresso had it by default; its label "Resa" / "Yield" is not
the owner's word. Pours (ADR-0044) are start–end intervals with no data of their own, and recipes store no
times or pours. The owner pours by weight: bloom water, then pours of a planned size, reused from a recipe.

## Decision
1. **Yield on every built-in method.** `BuiltInMethod` defaults gain `beverage` (optional, like every value
   field). The ratio basis stays per method (water for all but espresso). Label: "Coffee in cup" / "Caffè in
   tazza", suffix g; CSV "Coffee in cup (g)" / "Caffè in tazza (g)".
   - Method fields are **persisted per row** (ADR-0011), so existing installs need a step. ADR-0011 migrates
     only rows still equal to the previous defaults; here that would skip every V60 whose user only switched
     the bloom off. The absence of the yield on those built-ins was never a user choice (it was not offered by
     default), so **v15 → v16 adds `beverage` to every built-in row except espresso** (its default already had
     it: a missing yield there is a user's removal and stays). Custom methods are untouched. The DB step bumps
     `updatedAt` of the rows it changes; `exportSteps[15]` does the same addition on a v15 file (no bump: a
     file's rows keep their stamps, so a merge of an old backup is decided by the device's newer stamp).
2. **Grams per pour (brews).**
   - Each item of `brews.pours` gains an optional `grams`: `{"startMs": int, "endMs": int|null, "grams": num}`;
     the key is **left out when unknown**, so v13–v15 rows and files read unchanged (no SQL rewrite).
     `grams` = the water of that pour, not the scale reading.
   - New column `brews.bloomPourGrams` REAL NULL: the bloom water. It needs a bloom end (the bloom exists).
   - Rule (`checkPourGrams`, `core/brew/pour_grams.dart`, used by `checkBrewTiming`): finite, 0–5000 g, at most
     1 decimal (too many decimals is rejected, never rounded). Forms reuse the constants.
   - Rejected again: a `brew_pours` child table (one row, one export object, merge by `updatedAt` still hold);
     a parallel grams list column (can disagree in length with the pours).
3. **Pour plan (recipes).** `recipes.bloomPourGrams` REAL NULL and `recipes.pourGrams` TEXT NULL (JSON array of
   numbers in pour order, `PourGramsConverter`; at most 30). Null = no plan; an empty list is stored as null.
   Grams only: the owner did not ask for planned times. Same per-value rule as above. The repository drops the
   bloom grams when the method has no bloom and the list when it has no pours (like `BrewValues.only`); the
   sync recipe check (`checkRecipeFits`) refuses them on such a method.
   - **Sync:** the `recipes` target moves to record schema 2 with `bloomPourGrams` and `pourGrams`. Both columns
     are nullable with no default, so `SyncContentEquality` reads a baseline without the keys as "no plan" and a
     linked recipe does not look edited after the upgrade.
4. **Water rule** (pure, `adviseWater` in `core/brew/pour_grams.dart`): the parts are the bloom water (when the
   brew has a bloom) and every pour. When every part has grams, their sum (rounded to 0.1 g) is the poured
   water. Water empty → fill it with the sum (only within the water field's range); water set and different
   (> 0.05 g) → an inline hint "Pours add up to 240 g" under the water field. The form never overwrites a value
   the user typed: it updates the water only while it still holds the value it filled itself.
5. **Brew form.** Grams are entered **after the timer** (paused, or loaded on edit): a "Pours" block lists the
   bloom and each pour with its interval and a grams field (one shared row, `PourGramsRow`); the edit-times page
   shows the same grams field with each pour (`PourGramsField`). Grams live in a `PourGramsController` beside the
   timer (the timer keeps times only); its list grows with the pours and never shrinks on Undo, so an undone and
   redone pour keeps its grams. Picking a recipe while every grams field is blank pre-fills them from the plan by
   order (extra pours stay empty; planned pours not made are not saved). No planned "ghost" rows.
6. **Recipe form.** A "Pours" section (only for a method with bloom or pours): the bloom water grams and an
   ordered list of pour grams (add with the icon-only `+`, remove, drag to reorder; screen readers get Move up /
   Move down on the handle), with the planned total.
7. **Retention and yield estimate** (derived, never stored or exported; `core/brew/retention.dart`):
   - Detail: with water and yield both known and yield ≤ water, "Retained by the grounds: 35 g (2.1 g per g)"
     (`retainedWater`: water − yield, per gram of dose).
   - Form: with the yield empty and water and dose known, the yield field's helper shows "≈ 224 g" =
     water − retention × dose, where retention is the user's average g/g over ≥ 3 earlier brews of the same
     method with water, yield and dose (`averageRetention`, computed from the diary list already loaded by the
     form), else 2 g/g. Never pre-filled.
   - No rule anywhere compares the yield with the water: a yield below the water is the normal case.
8. **Export / import / CSV.** v16 rows carry `bloomPourGrams` (brews, recipes), `pourGrams` (recipes) and
   `grams` inside pours. `exportSteps[15]`: built-in methods gain `beverage` as in 1; nothing else (missing
   keys read as null / no grams). Fixture `v15.json`. Import runs `checkBrewTiming` (pour and bloom grams) and
   `checkRecipe` (plan). CSV: `pours` reads `0:45–1:05 · 100 g; 1:15–1:40`; a `bloomPourGrams` column
   ("Blooming water (g)") follows `bloomPourEnd`.

## Consequences
- Every built-in brew form shows "Coffee in cup"; tests that typed "Yield" now type the new label.
- The share card shows nothing new. Statistics are unchanged.
- A later default change to built-ins goes back to the ADR-0011 content rule unless an ADR argues otherwise.
