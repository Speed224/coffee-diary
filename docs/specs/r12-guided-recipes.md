# R12 — Guided recipes (spec)

Owner: **Arturo** · Branch `feat/guided-recipes` (from `main` c6ec102) · target **1.0.0-rc.15** · **ADR-0049**
(schema **v17**) · amends ADR-0044 (timer) and ADR-0047 (recipe pour plan) · builds on ADR-0010/0020 (export,
import), ADR-0011 (methods as data), ADR-0034 (cues), ADR-0043 (sync).

Owner request (2026-12-03): *"In ricette valutiamo anche un tipo di ricetta dove i tempi sono prestabiliti anche le
dosi e ti da solo le indicazioni di come farla quanto versare in tempo reale. Indicativamente non abbiamo la
bilancia."* Owner answers 1–4 and the accepted mockup are summarised in §0. Decision prefix **GR**. Lines marked
**coordinator decision (to validate)** are architect choices for the owner's final check (§13).

## 0. Decisions

| # | Decision |
|---|---|
| GR1 | **A guided recipe** (owner) is a recipe whose steps have planned times: a "Guided recipe" switch in the recipe form. Off = today's grams-only pour plan (ADR-0047), unchanged for the user. |
| GR2 | **Steps** (owner + mockup): one ordered list. Kinds: **Blooming** (water, 0:00–end, grams), **Pour** (water, start–end, grams), six **fixed actions** at a time — Swirl, Stir, Press, Flip, Steep, Drawdown ends — each with an icon and an EN/IT label, and **Note** (free text typed by the user, not translated, ≤ 80 characters). Action set: *coordinator decision (to validate)*. |
| GR3 | **No scale reading** (owner): during a water step the guide says how much to pour ("Pour 105 g" / "Versa 105 g") and shows a live **estimate** of what should be in by now, linear over the step's window ("≈ 37 g poured"), so the user sees how fast to pour. A small secondary line shows the running planned total ("total ≈ 82 / 250 g"). |
| GR4 | **Times are recorded from the plan** (owner): no taps. The Blooming water end, the Blooming end (= the next pour's start) and each pour's start and end are marked at their planned instants; each pour gets its planned grams. The brew saves like any brew; Coffee in cup etc. are filled after. |
| GR5 | **Controls while a guided brew runs** (owner + mockup): icon-only, handed like today: big **Pause**, **Next step** (skip icon), **Undo**. Paused: Save, Resume, Undo, Reset as today. |
| GR6 | **Next step** (owner: "the current step ends now, the plan shifts"): the next planned event (the end of the pour in progress, the next pour's start, the next action) happens **now**, and every later step moves earlier by the same amount. *Exact rule: coordinator decision (to validate).* |
| GR7 | **Pause holds the plan** (owner: "pause shifts the plan"): paused time is not counted (ADR-0044), so the rest of the plan continues after Resume where it was. A pour in progress is **not** split by a pause: it continues after Resume. Saving while paused closes what is open at the pause. *Hold semantics: coordinator decision (to validate).* |
| GR8 | **Past the plan**: the timer never stops itself. After the last step the card says "Pause when it stops dripping" and counts "+0:12 over the plan"; Pause records the real total. *Coordinator decision (to validate).* |
| GR9 | **Cues** (owner: "a few seconds before"): a light cue 3 s before each step, a strong cue when it starts; uses the existing Timer vibration / Timer sound settings (ADR-0034). Screen stays awake while the guide runs (existing "Keep screen awake" setting, on by default). Lead time and dedupe: *coordinator decision (to validate)*. |
| GR10 | **Water steps follow the method** (ADR-0011/0047): Blooming only on a method with Blooming, pours only on a method with Pours; actions and notes on every method (espresso, French press: actions only). The built-in AeroPress has Blooming but no timed pours, so it can plan Blooming + actions only until the user turns Pours on for it. *Coordinator decision (to validate); see §13 Q1.* |
| GR11 | **The plan is fixed at Start**: the linked recipe's plan is read when Start is tapped. Picking another recipe, clearing it or changing the method after Start turns the rest of the run into the normal manual timer. No separate "guide off" switch: to time a guided recipe by hand, clear the recipe. *Coordinator decision (to validate).* |
| GR12 | **Synced recipes** (owner): three guided recipes in the default source's `data/recipes.json` (V60 "Classic, 2 pours", V60 "4:6", Chemex "Classic, 3 pours"; §9). Generic names, no person or brand names. The app stays clean until Sync. English names, no notes or grind text (datasets are not translated, SY14): *coordinator decision (to validate)*. |
| GR13 | **One plan model** (golden rule 2, ADR-0049): the ADR-0047 columns `recipes.bloomPourGrams` + `pourGrams` are replaced by one ordered `recipes.steps` list; a grams-only plan is the same list without times. Schema v17. |
| GR14 | **Not in R12**: reading a Bluetooth scale, timers that keep running and cueing in the background (B17 still applies), per-brew "guide off" switch, guided steps on the brew detail or share card, statistics by recipe, translated dataset texts, a guided AeroPress dataset recipe (needs §13 Q1). |

## 1. Dependencies, permissions
No new package, permission, asset or platform channel. Cues reuse `coffee_diary/timer_cues` and the two WAVs;
keep-awake reuses `coffee_diary/screen`.

## 2. Data (Sergio, S1)

### 2.1 Pure domain — `lib/core/brew/recipe_plan.dart` (new; pure Dart, no Flutter/drift import)
```dart
/// Persisted by name inside recipes.steps (adding a value bumps the schema).
enum RecipeStepKind {
  bloom, pour,                                            // water steps (timer phases)
  swirl, stir, press, invert, steep, drawdownEnd,         // fixed actions
  note;                                                   // free text
  bool get isWater => this == bloom || this == pour;
}

class RecipeStep {                       // immutable, == / hashCode
  const RecipeStep(this.kind, {this.startMs, this.endMs, this.grams, this.text});
  final RecipeStepKind kind;
  final int? startMs;   // null in a grams-only plan
  final int? endMs;     // water steps of a guided plan
  final double? grams;  // water steps only
  final String? text;   // note only
  static RecipeStep fromJson(Object? json);   // strict: FormatException on anything malformed
  Map<String, Object?> toJson();              // keys kind, startMs, endMs, grams, text; null keys left out
}

class RecipePlan {                       // immutable, == / hashCode
  const RecipePlan([this.steps = const []]);
  final List<RecipeStep> steps;
  bool get isEmpty;
  bool get isGuided;                     // non-empty and its steps have times (checked: all or none)
  double? get bloomGrams;                // the Blooming step's grams
  List<double?> get pourGrams;           // each pour step's grams, in order
  double? get total;                     // sum of the water steps' grams (0.1 g, roundGrams); null when a
                                         //   water step has no grams or there is no water step
  int? get endMs;                        // guided: drawdownEnd's time, else the latest end/start
  RecipePlan only(Set<BrewField> fields);// drops bloom steps without BrewField.bloom, pours without .pours
}

const int maxRecipeSteps = 60;           // maxPlannedPours (30) still caps the pour steps
const int maxStepTextLength = 80;

RecipePlan checkRecipePlan(RecipePlan p);           // §2.2; returns the plan (guided: sorted by time)
RecipePlan legacyRecipePlan(double? bloomGrams, List<double>? pourGrams); // v16 columns → steps
Map<String, Object?> upgradeLegacyRecipeJson(Map<String, Object?> json);  // §2.5
```
`PourPlan` is **deleted**; its callers use `RecipePlan` (`bloomGrams`, `pourGrams`, `total`, `only`).
`pour_grams.dart` keeps `checkPourGrams`, `maxPourGrams`, `pourGramsDecimals`, `maxPlannedPours`, `roundGrams`,
`adviseWater`; `checkPourPlan` is replaced by `checkRecipePlan`.

### 2.2 Rules — `checkRecipePlan` (the only place; repository, import, sync, form all call it)
Throws `ArgumentError` / `RangeError`. Common to every plan:
- ≤ `maxRecipeSteps` steps, ≤ `maxPlannedPours` pour steps, ≤ 1 bloom, ≤ 1 drawdownEnd.
- Water step grams through `checkPourGrams`; water steps carry no `text`.
- Actions (fixed kinds) carry no `grams`, `endMs` or `text`. A note carries `text` only: trimmed, 1–80
  characters, no line break (the repository trims; the check refuses untrimmed text).
- **Times all or none**: every step has `startMs` (guided) or none has (grams-only); mixed → `ArgumentError`.

Grams-only plan (no times): only water steps, each with grams, no `endMs`; the bloom (if any) is first. This is
exactly the v16 plan.

Guided plan (times):
- `0 ≤ startMs`, every time ≤ `maxBrewTime` (48 h).
- Bloom: `startMs == 0`, `endMs > 0`, it is the first water step.
- Pour: `endMs > startMs`; water steps in time order do not overlap: each pour starts at or after the previous
  water step's end (touching allowed). So with a bloom, every pour starts at or after the Blooming water end; a
  pour at 0:00 is possible only without a bloom.
- Drawdown ends: its time ≥ every other step's start and every water step's end (it is the last step).
- Actions and notes may sit anywhere in time (also during a pour), several at the same time.
- Returned **sorted by `startMs`, stable** (equal times keep their order). Stored in that order.

Planned brew times follow ADR-0044 exactly: Blooming water 0 → bloom `endMs`; Blooming end = the first pour's
start (none → the pause); pours = their windows. Every guided plan therefore yields timings that pass
`checkBrewTiming` (test T3).

### 2.3 Storage — `recipes.steps`
- New column `steps` TEXT NULL via `RecipeStepsConverter` (`lib/core/db/recipe_steps_converter.dart`,
  `JsonTypeConverter2<List<RecipeStep>, String, List<Object?>>`): JSON array of `RecipeStep.toJson()`.
  `fromSql` is tolerant (a broken text or item is dropped; never throws on a DB read); `fromJson` is **strict**
  (throws `FormatException`, which import and sync report as invalid data — verify both paths map it). Null = no
  plan; an empty list is stored as null.
- Columns `recipes.bloomPourGrams` and `recipes.pourGrams` are **dropped**; `PourGramsConverter` is deleted.
- `extension RecipeValues on Recipe`: `RecipePlan get plan => RecipePlan(steps ?? const [])` replaces `pourPlan`.
- `RecipeDraft.plan` is a `RecipePlan`. `RecipesRepository._checked`: trims note texts, then
  `checkRecipePlan(draft.plan.only(method.fields))`; stores `steps` (null when empty).
- `checkRecipe` (row_checks): `checkRecipePlan(row.plan)`. `checkRecipeFits` (sync_content):
  `recipe.plan.only(methodFields) != recipe.plan` → `ArgumentError(…, 'steps', 'not shown by the method')`.
- Brews: **no change**. A guided brew stores ordinary marks and grams (`pours`, `bloomPourEndMs`, `bloomEndMs`,
  `bloomPourGrams`, `totalTimeMs`) and `recipeId`. Actions are cues, never recorded on the brew.

### 2.4 Migration v16 → v17 (`from16To17`, raw SQL on the v16 column list)
1. `addColumn(recipes.steps)`.
2. For every recipe: `steps = legacyRecipePlan(bloom_pour_grams, decoded pour_grams)` encoded with the
   converter, null when empty. **No `updatedAt` bump** (same content in a new shape; an old backup converted by
   `exportSteps[16]` merges as a tie).
3. Drop `bloom_pour_grams` and `pour_grams` (`TableMigration` rebuild or `dropColumn`; the indexes
   `recipes_method`, `recipes_grinder` must survive — the schema snapshot test proves it).
4. Sync baselines: every `sync_records` row with `target = 'recipes'` and a baseline → decode,
   `upgradeLegacyRecipeJson`, encode. Without this a linked recipe's baseline (with `pourGrams`) would differ from
   its new content (with `steps`) and read as **edited** → released (ADR-0043). Test T4.
5. `drift_dev make-migrations` → `drift_schemas/drift_schema_v17.json` + generated test schema.

### 2.5 `upgradeLegacyRecipeJson` (one function, four callers)
Input: a recipe JSON map (export row, sync baseline, or schema ≤ 2 dataset record). Removes `bloomPourGrams` and
`pourGrams`; when either was non-null sets `steps` = `legacyRecipePlan(...)` as JSON (else `steps` absent / null).
A map that already has `steps` **and** a legacy key → `FormatException`. Callers: DB step (baselines),
`exportSteps[16]` (rows + baselines), sync target `recipes` (records of datasets with `schemaVersion ≤ 2`).

### 2.6 Export / import / CSV
- `schemaVersion` 17. `recipes` rows carry `steps` (array or null) instead of `bloomPourGrams` / `pourGrams`.
- `exportSteps[16]`: each `recipes` row → `upgradeLegacyRecipeJson`; each `syncRecords` row with
  `target == "recipes"` and a string `baseline` → decode, upgrade, re-encode. Fixture `test/fixtures/export/v16.json`
  (a recipe with bloom + 2 pours, one with pours only, one without plan, a linked synced recipe with a v16
  baseline).
- Import runs `checkRecipe` (→ `checkRecipePlan`); a malformed step → `invalidData`. Round trip
  (export → import → export byte-identical) must include a guided recipe with every step kind.
- **CSV: no change.** Recipes are not in the CSV; a guided brew's row is an ordinary brew row.

### 2.7 Sync target `recipes` → record schema **3**
`fields`: replace `bloomPourGrams`, `pourGrams` with `steps`. New optional hook on `SyncTarget`:
`Map<String, Object?> Function(Map<String, Object?> record, int schemaVersion)? upgrade`, applied to each record
before field validation; `recipes` sets it to "`schemaVersion ≤ 2` → `upgradeLegacyRecipeJson`". The legacy
keys are refused at schema 3 (unknown field). `checkRecipeFits` checks the steps against the method (built-in
defaults or a method of the same run, as today). Equality: `SyncContentEquality` compares decoded JSON; the
canonical `toJson` (null keys left out, fixed key order) keeps baselines and fresh rows equal.

## 3. Recipe form (Sergio S2; kit and strings Dario D1)

### 3.1 Layout (owner mockup)
Method → Name → the method's values → **Guided recipe** switch → plan section → Notes; floating floppy Save
(unchanged `FormPage`).
- **Guided recipe** row: `SwitchListTile`-style row, label "Guided recipe" / "Ricetta guidata", a "?"
  (`HelpButton`) at the end of the text opening `recipeGuidedHelp`. Shown for **every** method. Off by default;
  on when the loaded recipe `isGuided`.
- Switch **off**: the existing "Pours" section (`RecipePourPlan`: Blooming water grams, pour grams with `+`,
  remove, drag/Move up/down, planned total) — only for a method with Blooming or Pours, as today.
- Switch **on**: the **Steps** section ("Steps" / "Passi", `TimesBlock` frame like the Pours section): one row
  per step, **sorted by time** (reorder between time slots, R13 §3.x): `icon · time or window · label · grams`, e.g.
  `flower 0:00–0:10 Blooming 45 g`, `swirl 0:10 Swirl`, `drop 0:45–1:05 Pour 1 105 g`, `flag 3:00 Drawdown ends`.
  Pours are numbered by time order. A note row shows its text (one line, ellipsis). Trailing remove icon
  (`remove_circle_outline`, tooltip Delete) as in the Pours rows. Tap a row → the step sheet (§3.3).
  Footer: `+` (icon-only, tooltip "Add step") at the hand side (`HandedAlign`), then the **Planned total**
  ("Totale previsto 250 g", when `total` is known) and **Planned end** ("Fine prevista 3:00") rows.
- Guided on a method without Pours: one inline line under the Steps title (`HelpHint` style):
  "This method has no timed pours: turn on Pours for it in Brew methods to plan them." (`recipeStepsNoPours`).

### 3.2 Controller — `lib/features/equipment/ui/recipe_plan_controller.dart` (new)
`RecipePlanController extends ChangeNotifier` replaces `PourGramsController` **in the recipe form** (the brew
form keeps `PourGramsController`: it holds grams beside the timer, a different job). One list of
`RecipeStepEntry` (kind, `TextEditingController`s for start, end, grams, text; a `Key`), plus `bool guided`.
- `load(RecipePlan)`, `toPlan()` → the plan **of the visible mode**: off → the bloom entry and pour entries
  with grams, no times (empty pour fields left out, as today); on → every entry with its times (blank fields
  → the form's validator refuses, never silently dropped).
- `setGuided(bool)`: only flips the mode; entries (actions, times) stay in memory, so toggling back restores
  them; Save writes the visible mode. Turning on fills **blank** times only: Blooming 0:00–0:10; each pour 20 s
  long, the first 35 s after the previous water end (after a Blooming) or at 0:00 (no Blooming), the next ones
  10 s after the previous pour's end.
- `add(kind)` with defaults: water as above after the last water step; an action at the last step's time (end
  for water); Drawdown ends 60 s after the plan's end; a note at the last step's time.
- `removeAt`, `move` (grams-only mode only). Unguided `RecipePourPlan` is rebased on this controller (no
  behaviour change; its tests keep passing with the new type).

### 3.3 Step sheets
- `+` opens a pick sheet (`showPickSheet`, no OK, tap picks and closes) listing the kinds allowed now, each with
  its icon: Blooming (method has Blooming and none yet), Pour (method has Pours, < 30), the six actions
  (Drawdown ends only when none yet), Note. Then the step sheet opens on the new entry.
- Step sheet (bottom sheet, edits the entry **live**, closes on dismiss, no OK — OWNER_DECISIONS "Menus"):
  - Blooming: start shown as fixed "0:00" (not editable), End (`DurationField`), Water grams (`PourGramsField`,
    "Grammi acqua").
  - Pour: Start, End (`DurationField`), Water grams.
  - Action: Time (`DurationField`).
  - Note: Time, Text (one line, `maxLength` 80, sentence capitalization).
  - Field validation in the sheet: time required and parsable (`parseBrewDuration`), End after Start, grams per
    `checkPourGrams` limits, text required.
- Cross-step rules (§2.2: overlap, after Drawdown ends, Blooming not first) are shown as an error line on the
  offending row (`recipeStepOverlap`, `recipeStepAfterEnd`, …) and block Save via the form validator. Save
  calls the repository, which runs `checkRecipePlan` again (one rule).

### 3.4 Elsewhere
- Recipes list and the brew form's recipe picker: a guided recipe shows a small "Guided" / "Guidata" chip
  (`StatusChip` style) next to the source tag.
- Method change in the recipe form: steps the new method cannot hold are hidden and dropped by the repository on
  Save (`only`), as today.

### 3.5 Acceptance (S2)
- A recipe saved guided reloads with the same steps in time order; switched off and saved, it keeps only the
  water steps with grams and no times; switched off and on again before Save, nothing is lost.
- The `+` sheet never offers a kind the method or the plan cannot take; an invalid plan cannot be saved.
- Every new control is reachable by a screen reader with a label (rows: "Pour 1, 0:45 to 1:05, 105 grams").

### 3.x R13 — reorder guided steps (to validate with the owner)
Each guided row starts with the shared `ReorderHandle` (drag, or Move up / Move down for screen readers), in a
shared `ReorderList` also used by the grams-only pours. `RecipePlanController.moveStep(from, to)` keeps the sorted
start times as slots: a timed step takes the start of the slot it lands in and keeps its own window length (actions
have no end); grams and text move with it. A Blooming always starts at 0, so it is **pinned** (no drag handle, no Move up / down, and no other step moves
above it); a row with a blank time has no moves either. Rule breaks (overlap, after Drawdown ends...) show in the existing row errors and block Save.

## 4. Brew form and guided timer (Sergio S3; kit and strings Dario D1)

### 4.1 Pure guide — `lib/core/brew/guided_plan.dart` (new, pure Dart)
```dart
enum GuideEventKind { bloomPourEnd, pourStart, pourEnd, action, end }
typedef GuideEvent = ({GuideEventKind kind, int atMs, int step}); // planned (unshifted) time; step = index

class GuidedPlan {
  GuidedPlan(RecipePlan plan);           // plan must be guided and checked
  final RecipePlan plan;
  final List<GuideEvent> events;         // sorted by atMs; ties: pourEnd, bloomPourEnd, pourStart, action, end
  bool get startsWithBloom;              // a Blooming step
  bool get startsWithPour;               // a pour at 0:00 (no Blooming): opened by Start
  int get endMs;
}

GuideProgress guideProgress(GuidedPlan g,
    {required int elapsedMs, required int shiftMs, required int fired});  // fired = events done
```
Events: Blooming → `bloomPourEnd` at its end (its start is Start); pour → `pourStart` (except a pour at 0:00,
opened by Start) and `pourEnd`; fixed actions and notes → `action`; Drawdown ends → `end`. Events with the same
`atMs` form a **group** (one cue, one Next).

`GuideProgress` (value type) — what the guide view shows at `elapsedMs`; pending times are `atMs + shiftMs`:
- `phase`: `bloomWater`, `bloomRest`, `pour`, `wait` (gap, or before the first step), `drawdown` (after the last
  water step, before the planned end), `over` (after the last event).
- `step` (current `RecipeStep`), `pourNumber` / `pourCount`, `untilMs` (end of the current phase), `progress`
  0–1 over the phase.
- `stepGrams`, `pouredEstimate` = `stepGrams × (elapsed − start) / (end − start)` clamped to `[0, stepGrams]`
  (water phases only; null without grams); `runningTotal` = grams of the water steps already ended + the
  estimate; `planTotal` = `plan.total` (null → the total line is hidden).
- `action`: the latest action/note fired less than **5 s** ago and still before the next event (shown in the
  card for 5 s, *coordinator decision (to validate)*).
- `next`: the next step that starts after the current one, with its shifted start, kind, pour number and grams;
  `waitsBefore` = it does not start when the current phase ends.
- `overMs`: elapsed − planned end (phase `over`).

### 4.2 `BrewTimer` guided mode (`features/brew/ui/timer/brew_timer.dart`)
One state machine (golden rule 2): the guide drives the **same** transitions the buttons use (`endPour` on the
Blooming water, `_startPour` with its auto-close of the bloom, `_closePour`), at planned instants.
- State added: `GuidedPlan? _guide`, `int _shiftMs` (≤ 0), `int _fired` (events done), `int _soonDone`. The last
  three are in `_Snapshot` (Undo restores them); `_guide` is not (attach/detach are not taps).
- `set guide(RecipePlan? plan)`: idle → attaches a guided plan for the next Start (null or a non-guided plan
  clears); paused → any change **detaches** (closes the open parts at the total, the rest of the run is manual);
  running → `StateError`. `bool get guided`.
- **Start** (guided): opens the Blooming water + Blooming when `startsWithBloom`, else pour 1 at 0 when
  `startsWithPour`, else nothing; the Start icon is the flower when `startsWithBloom`, else play.
- `List<TimerEvent> tick()`: the only place auto events fire. Reads `at = elapsed()` once; fires every pending
  event with `atMs + shift ≤ at`, in order, **recorded at its planned instant** (`atMs + shift`), never at `at`;
  returns `[TimerEvent.stepDue]` if any fired (one cue even for several groups — catch-up after the app was in
  the background or after an Undo), else `[TimerEvent.stepSoon]` when the next group is ≤ 3 s away, its soon
  cue not yet played, and it is ≥ 4 s after the previous group; else `[]`. Notifies when something changed.
  Called by the bar's ticker every frame while running, and at the start of every guided tap with the tap's
  reading. Auto events do not start the 500 ms tap guard and do not push undo snapshots.
- `TimerEvent? skipStep()` (**Next step**): running, guided, a pending group exists, guard ok. `tick()` first,
  then fires the next group **now** (`at`) and sets `shift = at − group.atMs`. Returns `TimerEvent.stepSkipped`.
  `bool get canSkipStep`.
- **Pause** (guided): `tick()` first, then sets the total **without** closing open parts (hold, GR7).
  `marks` / `toTiming()` while paused show open parts closed at the total; a pour whose start equals the total is
  dropped (zero length). **Resume** continues; nothing was closed. Undo of a Pause continues with the paused time
  counted (ADR-0044) and the catch-up of `tick()` records any events of that span at their planned instants.
- `nextAction` while guided and running is always `pause`; `canSkipToPour` is false when guided. Reset clears
  marks, shift and fired, keeps the attachment. `load()` (stored/edited times) is never guided.
- **Invariant (tested):** every `toTiming()` of a guided run passes `checkBrewTiming`.

### 4.3 Brew form (`brew_form.dart`)
- `_syncGuide()`: while the timer is idle, `timer.guide = linked recipe?.plan.only(method.fields)` (guided only).
  Called after a recipe pick, a clear, a method change, a reset and in `didChangeDependencies`.
- Grams: picking the recipe pre-fills the pours' grams by order (ADR-0047 `offerPlan`, now over `RecipePlan`;
  its "untouched" check compares the grams list including nulls). A guided run therefore saves each pour with its
  planned grams, also when Next or Pause cut it short (the user edits them after, GR4; *coordinator decision
  (to validate)*).
- While `timer.guided` and running, the form body is replaced by `GuidedBrewView` (§4.4); paused, the normal
  form is back (pours block with times and grams, Coffee in cup, notes…), Save as today. Back while running =
  the existing discard guard.
- Method field: disabled while running (unchanged). The recipe field stays usable while running (values only,
  the plan is not attached mid-run, GR11).

### 4.4 Guided view and bar
- `BrewTimerBar`: guided + idle → caption "Guided · 6 steps · 3:00" (`guideCaption`) instead of "Tap to enter
  the times"; big Start (flower/play), small Save. Guided + running → **only the control row** (no time or
  timeline row: the view shows them): big **Pause**, small **Next step** (`Icons.skip_next`, when
  `canSkipStep`) and **Undo** (when `canUndo`), handed exactly like the other timer buttons (outer to inner,
  `HandedActionPair.more`). The bar's ticker calls `timer.tick()` and passes the events to `onEvent`.
  Paused/compact rules unchanged.
- `GuidedBrewView` (`features/brew/ui/widgets/guided_brew_view.dart`), top to bottom:
  1. big elapsed time (`FittedBox.scaleDown`); fixed at the top (R14);
  2. the timeline strip (`BrewTimeline`) over the planned timing (recorded marks + pending planned steps,
     shifted) with the now cursor; actions as small ticks if cheap (optional);
  3. one **list of steps** around the now card (`GuideStepCard`; R13 owner 2026-12-03, R14 owner 2026-12-04 "timer
     on top, more cards of steps done and to do, reduced size as now"): above the **now card** every step done
     (`GuideProgress.done`, newest nearest, one faded line each), below it every step to come
     (`GuideProgress.upcoming`: `near` then `far`). The view fills the height between the strip and the controls
     (`FormPage.expand`, no scroll); the now card sits between two `Expanded` halves (2 : 3), so it never moves; each
     half shows only the cards that fit whole, nearest first. The now card: title "Now · pour 1 of 2" /
     "Adesso · versata 1 di 2" (Blooming: "Now · Blooming"; wait: "Now · Wait"; drawdown: "Now · Drawdown") with
     "until 1:05" at the right of the title line; main line "Pour 105 g" / "Wait" / the action label or note text
     (two lines reserved, ellipsis); a progress bar; one line with "≈ 37 g poured" and the small "total ≈ 82 /
     250 g"; phase `over`: main "Pause when it stops dripping" and "+0:12 over the plan" in the estimate place (not
     in the live label). Every line is one line (or the reserved two) and keeps its place when empty, so the card
     has one height in every phase, language and text scale. Past and future cards show "Pour 2 · 100 g", "Swirl",
     a note or "Drawdown ends 3:00"; the wait before a step is its second line, "Wait until 1:15" / "Attendi fino
     a 1:15".
     `waitsBefore` compares a step's start with the end of the step before;
  It redraws with its own ticker only when a shown value changes (seconds, whole grams); it never calls
  `tick()`.

### 4.5 Feedback (`timer_feedback.dart`, ADR-0034 amended)
New `TimerEvent`s: `stepSoon` → `TimerCue.mark` (light), `stepDue` → `TimerCue.edge` (strong), `stepSkipped` →
`TimerCue.mark` (a tap). Keep-awake: unchanged (on at start/resume per setting, off at pause/reset); the new
events do not touch it. Settings read per event (vibration, sound). Known limit: cues need the app in the
foreground (no background timer, B17); after returning, `tick()` records the missed steps at their planned times
with one cue.

### 4.6 Acceptance (S3)
- With the "Classic, 2 pours" recipe and a fake clock run to 3:05 then Pause: the saved brew has Blooming water
  end 0:10, Blooming end 0:45, pours 0:45–1:05 (105 g) and 1:15–1:35 (100 g), Blooming water 45 g, total 3:05;
  no tap except Start and Pause.
- Next during pour 1 at 0:55 ends it at 0:55 and pour 2 starts at 1:05; Undo of that Next restores 1:05/1:15.
- Pause at 0:50, Resume after any real time: pour 1 ends at 1:05 elapsed (not split).
- Cues: one light cue 3 s before and one strong cue at each group; none for a group < 4 s after the previous one's
  start (soon only); one cue after a catch-up.
- Picking a different recipe while paused after a guided run makes Resume manual; the timing stays valid.

## 5. Accessibility
- Controls: icon-only with tooltip = semantics label ("Pause", "Next step", "Undo"), 48 dp minimum, big button as
  today.
- The now card is one `Semantics(liveRegion: true)` node whose label is the step summary ("Now: pour 1 of 2.
  Pour 105 grams until 1:05.") and changes only when the step changes; the moving estimate lines and the big time
  are excluded from the live label (readable on focus).
- Past and future cards are plain readable text (not announced); the timeline strip a summary ("Plan: 6 steps, ends at 3:00").
- Text scales: card lines wrap; the big time scales down. Every cue has a visible counterpart (the card changes),
  so sound/vibration off loses nothing.
- Step rows in the editor: one merged label per row; the remove icon labelled "Delete".

## 6. Strings (Dario D1) — EN / IT
OWNER_DECISIONS words: "Blooming" in both languages; "Percolazione" for drawdown; "Grammi acqua" for the grams
field; numbers with `unitGramsDecimal` and `formatBrewDuration`.

| Key | EN | IT |
|---|---|---|
| `recipeGuided` | Guided recipe | Ricetta guidata |
| `recipeGuidedHelp` | Plan when and how much to pour, and what to do in between. While you brew, the timer tells you each step, estimates how much should be in by now, and records the times by itself. | Pianifica quando e quanto versare e cosa fare nel frattempo. Durante l’estrazione il timer ti indica ogni passo, stima quanto dovresti aver versato e registra i tempi da solo. |
| `recipeGuidedTag` | Guided | Guidata |
| `recipeSteps` | Steps | Passi |
| `recipeAddStep` | Add step | Aggiungi passo |
| `recipeStepKind` (select) | bloom Blooming · pour Pour · swirl Swirl · stir Stir · press Press · invert Flip · steep Steep · drawdownEnd Drawdown ends · note Note | bloom Blooming · pour Versata · swirl Ruota · stir Mescola · press Premi · invert Capovolgi · steep Lascia in infusione · drawdownEnd Fine percolazione · note Nota |
| `recipeStepStart` / `recipeStepEnd` / `recipeStepTime` / `recipeStepText` | Start / End / Time / Text | Inizio / Fine / Tempo / Testo |
| `recipeStepOverlap` | Overlaps the step before | Si sovrappone al passo precedente |
| `recipeStepEndBeforeStart` | Must end after it starts | Deve finire dopo l’inizio |
| `recipeStepAfterEnd` | Comes after Drawdown ends | Viene dopo la fine percolazione |
| `recipeStepTimeRequired` | Enter a time | Inserisci un tempo |
| `recipeStepsNoPours` | This method has no timed pours: turn on Pours for it in Brew methods to plan them. | Questo metodo non ha versate a tempo: attiva Versate nei Metodi di estrazione per pianificarle. |
| `recipePlannedEnd` | Planned end | Fine prevista |
| `timerNextStep` | Next step | Passo successivo |
| `guideCaption` (plural `count`, `time`) | Guided · {count} steps · {time} | Guidata · {count} passi · {time} |
| `guideNow` | Now · {step} | Adesso · {step} |
| `guidePourOf` | pour {n} of {count} | versata {n} di {count} |
| `guidePour` / `guidePourNoGrams` | Pour {grams} / Pour | Versa {grams} / Versa |
| `guideWait` | Wait | Attendi |
| `guideDrawdown` | Drawdown | Percolazione |
| `guideUntil` | until {time} | fino a {time} |
| `guidePoured` | ≈ {grams} poured | ≈ {grams} versati |
| `guideTotal` | total ≈ {poured} / {total} | totale ≈ {poured} / {total} |
| `guideWaitUntil` | Wait until {time} | Attendi fino a {time} |
| `guideDone` | Pause when it stops dripping | Metti in pausa quando smette di gocciolare |
| `guideOver` | +{time} over the plan | +{time} oltre il previsto |
| `guideSummary` (semantics) | Now: {step}. {action} | Adesso: {step}. {action} |

Step labels in the card reuse `recipeStepKind`; pours "pour {n}" (lower case inside sentences, `guidePourOf`) and
"Pour {n}" in rows (existing `pourGramsNumbered`). Grams in the cards append " · {grams}". Lower/upper case per
the mockup.

Icons (Dario picks the exact glyphs, one per kind, `core/ui/recipe_step_icon.dart`): Blooming = the timer's
flower (`Icons.local_florist`), Pour = drop (`Icons.water_drop`), Swirl ≈ `Icons.rotate_right`, Stir ≈
`Icons.blender`/spoon-like, Press ≈ `Icons.compress`, Flip ≈ `Icons.swap_vert`, Steep ≈ `Icons.hourglass_bottom`,
Drawdown ends ≈ `Icons.flag`, Note ≈ `Icons.notes`. Next step = `Icons.skip_next`.

## 7. Sync dataset — `data/recipes.json` (Sergio S1)
Manifest line: `{"id": "recipes", "target": "recipes", "schemaVersion": 3, "version": 1, "path": "recipes.json"}`.
README: the `recipes` row says schema 3 = `steps` (array of `{kind, startMs, endMs, grams, text}`, kinds and
rules as §2.2, ms from the start); schema ≤ 2 records with `bloomPourGrams`/`pourGrams` are still read
(converted). Example line replaced by a guided one.

Parameters (well-known, generic names): V60 classic = bloom 3× dose, two pours to 1:16.7, 3:00 target; 4:6 = 20 g,
300 g at 93 °C, five 60 g pours at 0:00, 0:45, 1:30, 2:15, 2:45, dripper off at 3:30 (Philocoffea, the method's
authors; ~10 s per 60 g pour); Chemex = 30 g / 500 g (1:16.7), bloom 2× dose with a stir, three pours, ≈ 4:30.

```json
{
  "format": "coffee-diary-dataset",
  "target": "recipes",
  "schemaVersion": 3,
  "records": [
    {"id": "v60-classic-2-pours", "methodId": "method:v60", "name": "Classic, 2 pours", "doseGrams": 15, "waterGrams": 250, "waterTempC": 94, "steps": [{"kind": "bloom", "startMs": 0, "endMs": 10000, "grams": 45}, {"kind": "swirl", "startMs": 10000}, {"kind": "pour", "startMs": 45000, "endMs": 65000, "grams": 105}, {"kind": "pour", "startMs": 75000, "endMs": 95000, "grams": 100}, {"kind": "swirl", "startMs": 100000}, {"kind": "drawdownEnd", "startMs": 180000}]},
    {"id": "v60-4-6", "methodId": "method:v60", "name": "4:6", "doseGrams": 20, "waterGrams": 300, "waterTempC": 93, "steps": [{"kind": "bloom", "startMs": 0, "endMs": 10000, "grams": 60}, {"kind": "pour", "startMs": 45000, "endMs": 55000, "grams": 60}, {"kind": "pour", "startMs": 90000, "endMs": 100000, "grams": 60}, {"kind": "pour", "startMs": 135000, "endMs": 145000, "grams": 60}, {"kind": "pour", "startMs": 165000, "endMs": 175000, "grams": 60}, {"kind": "drawdownEnd", "startMs": 210000}]},
    {"id": "chemex-classic-3-pours", "methodId": "method:chemex", "name": "Classic, 3 pours", "doseGrams": 30, "waterGrams": 500, "waterTempC": 94, "steps": [{"kind": "bloom", "startMs": 0, "endMs": 15000, "grams": 60}, {"kind": "stir", "startMs": 15000}, {"kind": "pour", "startMs": 45000, "endMs": 75000, "grams": 140}, {"kind": "pour", "startMs": 90000, "endMs": 120000, "grams": 150}, {"kind": "pour", "startMs": 135000, "endMs": 165000, "grams": 150}, {"kind": "drawdownEnd", "startMs": 270000}]}
  ]
}
```
Water steps add up to the recipe water (250, 300, 500 g). `test/data/data_files_test.dart` validates the file
with the app's parser (no new test needed beyond it picking the file up from the manifest).

## 8. Tests (Tommaso; lean — about 20 tests, delete what they supersede)
Run only the area while working (`flutter test test/core/brew`, …); the full suite once before review.

| # | File | What (one test per line unless noted) |
|---|---|---|
| T1 | `test/core/brew/recipe_plan_test.dart` | the three dataset plans pass `checkRecipePlan` and come back sorted; **one table-driven test** of refusals (mixed times, overlap, bloom not at 0 / not first, pour end ≤ start, action with grams, blank/81-char/multi-line note, Drawdown ends not last, 2 blooms, 31 pours, untimed action, untimed pour without grams); `only` drops water steps by field; JSON round trip + strict `fromJson`; `legacyRecipePlan` + `upgradeLegacyRecipeJson` (incl. both keys → error) |
| T2 | `test/core/brew/guided_plan_test.dart` | event order and groups for "Classic, 2 pours"; `guideProgress` at 0:05, 0:30, 0:55, 1:10, 2:00, 3:10 (phase, until, estimate 0:55 → 52.5 g, total line, previous and upcoming steps with their waits, over 0:10); a pour at 0:00 without bloom |
| T3 | `test/features/brew/brew_timer_guided_test.dart` (fake clock) | full run = §4.6 timing and passes `checkBrewTiming`; Next shifts + Undo restores; pause holds (no split) + Save while paused mid-pour closes at total + zero-length pour dropped; catch-up records planned instants with one `stepDue`; soon cue 3 s before and the 4 s dedupe; detach while paused |
| T4 | `test/drift/app_database/migration_v16_v17_test.dart` | one test: plan → steps (bloom + pours, pours only, none → null), columns gone, indexes kept, `updatedAt` unchanged, a linked recipe's baseline upgraded so `SyncContentEquality(content, baseline)` is true |
| T5 | `test/core/export/export_migrations_test.dart` (+ fixture `v16.json`), round-trip fixture | step 16 on rows and baselines; a guided recipe with every kind round-trips byte-identical |
| T6 | `test/core/sync/sync_engine_test.dart` | a schema-2 recipe record with legacy keys syncs to the same content as the migrated baseline (no release); `checkRecipeFits` refuses a pour step on espresso |
| T7 | `test/features/equipment/recipe_guided_form_test.dart` | toggle on fills times; `+` → Pour → times/grams → Save stores the plan; an overlap blocks Save; toggle off/on keeps actions until Save |
| T8 | `test/features/brew/brew_guided_flow_test.dart` | pick a guided recipe, Start, pump the fake clock: the card shows "Pour 105 g" and "≈ … poured", Next, Pause, the pours block shows planned grams, Save writes the planned timing; `FakeTimerCues` saw edge/mark calls |
| — | `test/features/brew/timer_feedback_test.dart` | extend the existing mapping test with the three new events (no new test) |
Prune: ADR-0047 `PourPlan` tests in `pour_grams_test.dart` and recipe-plan cases in `recipes_repository_test.dart` /
`equipment_flow_test.dart` that T1/T7 now cover. No lang × theme matrix.

## 9. Task split (ordered; files touched)

| Task | Who | After | Files |
|---|---|---|---|
| **S1** Domain + schema v17 + sync + dataset | Sergio | — | `lib/core/brew/recipe_plan.dart` (new), `guided_plan.dart` (new), `pour_grams.dart`, `pour_grams_controller.dart` (RecipePlan in `loadPlan`/`toPlan`), `lib/core/db/recipe_steps_converter.dart` (new), `pour_grams_converter.dart` (delete), `tables/recipes_table.dart`, `app_database.dart`, `drift_schemas/`, `test/drift/…/generated/`, `lib/core/export/export_migrations.dart`, `row_checks.dart`, `lib/core/equipment/recipes_repository.dart`, `brew_values.dart`, `lib/core/sync/sync_targets.dart`, `sync_content.dart`, `sync_fetch.dart`/`sync_content.dart` (upgrade hook), `lib/features/brew/ui/brew_form_grams.dart` + `brew_form.dart` (type rename only), `lib/features/equipment/ui/recipe_form_screen.dart` + `recipe_pour_plan.dart` (type rename only), `data/recipes.json`, `data/manifest.json`, `data/README.md`, `test/fixtures/export/v16.json` |
| **D1** Strings + kit | Dario | S1 merged on the branch (needs `RecipeStepKind`) | `lib/core/l10n/app_en.arb`, `app_it.arb`, `lib/core/ui/recipe_step_icon.dart` (new), `lib/core/ui/guide_cards.dart` (new: `GuideStepCard` with `GuideLevel`, R13), `lib/core/ui/step_row.dart` (new, editor row), `docs/DESIGN.md` |
| **S2** Recipe form | Sergio | S1, D1 | `lib/features/equipment/ui/recipe_plan_controller.dart` (new), `recipe_steps_editor.dart` (new), `recipe_step_sheet.dart` (new), `recipe_pour_plan.dart`, `recipe_form_screen.dart`, `recipes_screen.dart`, `lib/features/brew/ui/widgets/brew_recipe_field.dart` (chip) |
| **S3** Guided timer + brew form | Sergio (second instance) | S1, D1 | `lib/features/brew/ui/timer/brew_timer.dart`, `timer_feedback.dart`, `lib/features/brew/ui/widgets/brew_timer_bar.dart`, `brew_timeline.dart`, `guided_brew_view.dart` (new), `lib/features/brew/ui/brew_form.dart` |
| **T** Tests | Tommaso | each S task | T1, T4–T6 after S1; T7 after S2; T2–T3, T8 after S3 |

S2 and S3 touch disjoint files and run in parallel. D1 can start the ARB strings and `guide_cards.dart` before S1
lands (they do not need the enum); only `recipe_step_icon.dart` waits for it. S1 commits `RecipeStepKind` first
so D1 is not blocked.

## 10. Docs (Arturo, done in this branch)
ADR-0049; ADR-0047 and ADR-0044 status lines ("Amended by ADR-0049"); ADR-0034 amendment line; OWNER_DECISIONS
"Guided recipes (R12, 2026-12-03)"; PRODUCT P9/P9c and F4 B18; ARCHITECTURE (schema v17, recipes row, rules,
export format, persisted enums). Left: DESIGN (Dario D1), TESTING (Tommaso), CHANGELOG/ROADMAP/version (Carlo).

## 11. Known limits
- No background cues or recovery after the OS kills the app (B17); missed steps are recorded at their planned
  instants when the app returns to the foreground.
- The estimate assumes an even pour over the window; it is guidance, never stored.
- Dataset recipe names are English for every language (SY14).

## 12. Owner verification (device)
Guided run on a phone with sound and vibration on: cue timing feels right (3 s lead), card readable at arm's
length, one-hand Pause/Next reachable for each handedness; screen stays on for 4:30 (Chemex).

## 13. Open coordinator decisions (to validate with the owner)
- **Q1 (GR10)** AeroPress: the built-in AeroPress has Blooming but no timed pours, so a guided AeroPress recipe
  cannot say "pour the rest". Not shipped in R12. Option for a later round: add Pours to the AeroPress default
  (an ADR-0011 content-rule migration of untouched AeroPress rows); then ship an AeroPress recipe.
- GR2 action set and IT words (Ruota, Mescola, Premi, Capovolgi, Lascia in infusione, Fine percolazione, Nota).
- GR6 Next = the next planned event now (end of the current pour, or the next start), later steps shift.
- GR7 Pause is a hold (a pour continues after Resume).
- GR8 the timer never stops on its own; "+0:12 over the plan".
- GR9 cue lead 3 s, no lead cue within 4 s of the previous step.
- GR11 the plan is fixed at Start; no per-brew "guide off" switch.
- GR12 dataset names in English, no notes/grind text.
- §4.3 a pour cut short keeps its planned grams; §4.1 an action shows 5 s in the card.
