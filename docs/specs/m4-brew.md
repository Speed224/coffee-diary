# M4 — Brew logging + timer (spec)

Owner: **Arturo** · F4 (F1 timer settings) · Branch `feat/m4-brew` (off `main` after M3 is merged) ·
ADR-0009 (depletion), ADR-0010 (row JSON), ADR-0011 (methods as data), ADR-0012 (entity scaffold),
**ADR-0013** (timer clock, timing on the brew row), **ADR-0014** (keep-awake channel, SDK feedback).

Goal: the user logs a brew on one screen — method, bag, optional recipe, the method's values — and times
it with one big thumb-zone button (start → end bloom → pours → stop). Marks are editable afterwards, and
a brew can be logged without the timer. Saving lowers the bag's stock through `DepletionService.track`.
The Diary tab lists brews; each brew has a detail, edit and delete. Everything is offline and exportable.

> **Update 2026-12-02 (R8, ADR-0044, schema v13).** This spec describes the M4 timer as built. Since R8:
> - Pours are start–end intervals (`brews.pours`, replacing `pourMarksMs`) and the bloom water end is stored
>   (`bloomPourEndMs`); `checkBrewTiming` enforces the interval rules; durations, gaps, bloom and drawdown are derived.
> - Stop is replaced by **Pause** (paused time is not counted; Resume continues from the paused total), plus
>   **Undo last tap** and **Reset timer** (confirm). The big button is icon-only and shows the next action from the
>   method's phases: flower/play → crossed drop (end bloom water) → crossed flower (end bloom) → drop (start pour) →
>   crossed drop (end pour) → …; starting a pour or pausing closes whatever is open at that instant. When paused it is
>   Save. §2.1, §2.3, §3.1, §3.2, §3.4 and §4.3 below are superseded where they differ; see ADR-0044, DESIGN.md
>   (Timer bar) and OWNER_DECISIONS "Brew timer (R8)".
>
> **Update 2026-12-03 (R10, ADR-0047, schema v16).** Each pour carries optional `grams` and the bloom water has
> `bloomPourGrams`, entered after the timer (brew form "Pours" block, edit-times page); recipes plan the bloom water
> and the pours' grams (`recipes.bloomPourGrams`, `pourGrams`) and pre-fill a brew's grams. Every built-in method
> has the yield, now called "Coffee in cup" / "Caffè in tazza". The detail shows the water retained by the grounds.

## 0. Product decisions (owner delegated until the first final version)
Each item is a **Coordinator decision — validate at final test**.

| # | Decision |
|---|---|
| B1 | **One screen, no wizard.** "New brew" opens a form: Method → Coffee (bag) → Recipe → the method's value fields → Notes. The timer bar is pinned at the bottom (thumb zone) for the whole time. |
| B2 | **Defaults:** method = the most recently used method that is not hidden (else the first in list order); bag = the bag of the most recent brew if it is still active (else none). Values start empty unless a recipe is picked. |
| B3 | **The bag is optional** ("No bag" option). The picker lists active bags plus the current one, recently used first, searchable. It shows the grams left after this brew and warns, without blocking, when it goes negative. |
| B4 | **Recipe** is shown when the method has recipes (or the brew already links one). Picking one overwrites every value field, blank recipe values included. Changing the method clears the recipe link (values stay). |
| B5 | **Big pill button** (handed, ≥ 72 dp tall): **Start** → **End bloom** (bloom on) → **Pour N** (pours on, repeats) → **Stop** when nothing else can be marked. While the pill is not Stop, a smaller **Stop** button sits beside it on the inner side. No long-press actions. |
| B6 | **Accident-proof:** every timer control ignores taps within 500 ms of the previous timer action (double taps never skip a phase or stop-then-save). **Stop is reversible:** after Stop the secondary button is **Resume**, which continues from the original start as if Stop never happened. Save is never offered while the timer runs. |
| B7 | **After Stop the pill becomes Save.** Before the timer starts, a smaller **Save** sits beside Start, for brews logged without the timer. |
| B8 | **Times are edited on an "Edit times" page** (tap the time display when the timer is not running): total time, bloom end, pours (add / remove). The same page is the **manual entry** (e.g. cold brew in hours). Input `m:ss` or `h:mm:ss`, or digits only, read like a stopwatch entry (last two digits are seconds, the two before minutes, the rest hours: `316` = 3:16, `10000` = 1:00:00; one or two digits are seconds) because the owner types times, not seconds (rc.13 owner report; before, a plain number meant seconds). `.` and `,` are separators too (`3,16` = 3:16). Stored values are unaffected. Times show as `m:ss` (`h:mm:ss` from 1 h), seconds rounded down. |
| B9 | **`brewedAt`** = when the timer was started, else when the brew is saved. Not editable in M4. |
| B10 | **The method cannot be changed while the timer runs.** After Stop it can; marks for phases the new method lacks are dropped on save. |
| B11 | **Editing never drops stored data:** the edit form shows the method's fields plus every field (and timer phase) the brew already has a value for. |
| B12 | **Feedback:** each accepted timer tap gives a haptic (heavy for start/stop/resume, medium for bloom/pour) and the system click, per settings. The screen is kept awake only while the timer runs (setting on). *(Feedback changed in F1: own cues, ADR-0034.)* |
| B13 | **Diary:** newest first, grouped by day (Today, Yesterday, then the date). A row shows the coffee (or the method when there is no bag) and `method · dose · ratio · time`. Row menu: Delete (confirm). Tap opens the detail. |
| B14 | **Brew detail** shows every stored value, even fields the method no longer lists. Handed FAB: Edit. App-bar menu: Delete. Deleting gives the grams back to the bag; a bag archived by that brew stays archived. |
| B15 | **Limits:** total time ≤ 48 h; at most 30 pour marks. |
| B16 | **Several bags auto-archived by one save → one SnackBar** with the count and one Undo (M2 review L4). |
| B17 | A running timer is **not** recovered if the OS kills the app in the background (deferred, §6). |

## 1. Dependencies
**None** (ADR-0014). Keep-awake is a ~30-line platform channel; haptics and sound use
`flutter/services`. No new Android/iOS permission.

## 2. Data — schema v4

### 2.1 `brews` — `lib/core/db/tables/brews_table.dart`
| Column | Type | FK / notes |
|---|---|---|
| `id`, `createdAt`, `updatedAt` | `EntityColumns` | |
| `lotId` | text? | → lots **RESTRICT** (unchanged), index `brews_lot` |
| `methodId` | text | → brew_methods **RESTRICT**, index `brews_method` |
| `recipeId` | text? | → recipes **SET NULL**, index `brews_recipe` |
| `doseGrams` | real | unchanged |
| `waterGrams`, `beverageGrams` | real? | names as in `recipes` |
| `waterTempC` | int? | |
| `grinderId` | text? | → grinders **RESTRICT**, index `brews_grinder` |
| `grindSetting` | text? | |
| `totalTimeMs`, `bloomEndMs` | int? | ADR-0013 |
| `pourMarksMs` | text `.map(PourMarksConverter())`, `withDefault(Constant(''))` | `List<int>`, ADR-0013 |
| `notes` | text? | |
| `brewedAt` | dateTime | unchanged |

No `photoPath`: brew photos are deferred until after M7 (one column + one `photoColumns` entry, ADR-0022).
Ratings (M5) reference brews with `ON DELETE CASCADE`.

### 2.2 Converters — `lib/core/db/`
- Extract the comma-list mechanics of M3's `BrewFieldSetConverter` (split/join, drop unknown items, JSON
  list of `Object?`) into one shared helper in `lib/core/db/csv_list_converter.dart`. Both converters
  use it; their SQL and JSON forms are unchanged for `fields` (M3 tests must pass untouched).
- `PourMarksConverter` (`JsonTypeConverter2<List<int>, String, List<Object?>>`): SQL = ascending ints
  joined by `,` (`''` = empty); JSON = list of ints. Reading drops non-int items and sorts.

### 2.3 Timing domain — `lib/core/brew/brew_timing.dart` (pure Dart)
- `const Duration maxBrewTime = Duration(hours: 48);` `const int maxPourMarks = 30;`
- `class TimerPhases { const TimerPhases({bool bloom = false, bool pours = false}); factory TimerPhases.of(BrewMethod m); TimerPhases operator |(TimerPhases o); }`
  (`of` reads `hasBloom`/`hasPours`; `|` is the union used by B11).
- `class BrewTiming` (immutable): `int? totalMs`, `int? bloomEndMs`, `List<int> pourMs` (default `[]`).
  - `bool get isEmpty`; `TimerPhases get present` (bloom if `bloomEndMs != null`, pours if non-empty).
  - `BrewTiming only(TimerPhases p)` nulls/empties the phases not in `p` (total is kept).
- `BrewTiming checkBrewTiming(BrewTiming t)`: sorts pours, then enforces the ADR-0013 invariants.
  Missing total with marks, duplicates, or too many pours → `ArgumentError`; values out of range or
  order → `RangeError.value`. It is the only place these rules exist; forms reuse its constants.
- `extension BrewRow on Brew { BrewValues get values; BrewTiming get timing; }`.
- `BrewValues` (M3, `core/equipment/brew_values.dart`) gains `Set<BrewField> get present` (the fields
  with a non-null value, `dose` included). Do not add a second switch: derive it from `amountOf` for
  numeric fields plus `grinderId`/`grindSetting`.

### 2.4 Repository — `lib/core/brew/brews_repository.dart`
```dart
class BrewDraft {
  const BrewDraft({required this.methodId, this.lotId, this.recipeId,
    required this.values, this.timing = const BrewTiming(), this.notes});
}
class BrewEntry { // one joined row, for the diary and the detail
  final Brew brew; final BrewMethod method; final Lot? lot; final Coffee? coffee;
  final Grinder? grinder; final Recipe? recipe;
}
class BrewsRepository {
  BrewsRepository(AppDatabase db, DepletionService depletion, {DateTime Function()? now});
  Stream<List<BrewEntry>> watchDiary();          // brewedAt desc, then createdAt desc
  Stream<BrewEntry?> watch(String id);
  Stream<Map<String, DateTime>> watchMethodLastUsed(); // methodId → MAX(brewedAt)
  Future<({String id, DepletionResult depletion})> create(BrewDraft d, {DateTime? brewedAt});
  Future<DepletionResult> update(String id, BrewDraft d);
  Future<void> delete(String id);
}
```
- `watchDiary`/`watch` share one private joined query: `brews JOIN brew_methods LEFT JOIN lots LEFT JOIN
  coffees LEFT JOIN grinders LEFT JOIN recipes`.
- `create`: `depletion.track({d.lotId}.nonNulls, () async { … })`. Inside the change, **before** writing:
  - read the method (missing → `ArgumentError`);
  - `values = checkBrewValues(d.values.only(method.fields))`;
  - `timing = checkBrewTiming(d.timing.only(TimerPhases.of(method)))`;
  - `recipeId`: a missing recipe is stored as null; a recipe of another method → `ArgumentError`;
  - `notes = blankToNull(notes)`; `brewedAt = (brewedAt ?? now).toUtc()`; insert.
- `update`: read the stored brew first (missing → `ArgumentError`). Track `{old.lotId, d.lotId}.nonNulls`.
  Same checks, but with B11 unions: `values.only(method.fields ∪ old.values.present)` and
  `timing.only(TimerPhases.of(method) | old.timing.present)`. `brewedAt` and `createdAt` are kept;
  `updatedAt` is bumped.
- `delete`: plain delete (remaining only grows; no depletion check). Ratings cascade from M5.
- No other code writes `brews`.
- Providers in `lib/core/brew/brew_providers.dart`: `brewsRepositoryProvider` (uses
  `depletionServiceProvider`), `diaryProvider` (`StreamProvider<List<BrewEntry>>`), `brewEntryProvider`
  (`StreamProvider.family<BrewEntry?, String>`), `methodLastUsedProvider`
  (`StreamProvider<Map<String, DateTime>>`).

### 2.5 Usage checks and links (M3 §7, P10, P11)
- `MethodsRepository._inUse(id)` and `GrindersRepository._inUse(id)` add "any brew references it". The M3
  screens already map `InUseException` to `methodInUse`/`grinderInUse`.
- `RecipesRepository.delete(id)`: in one transaction, set `recipeId = null` and bump `updatedAt` on the
  brews that link it, then delete the recipe (P11 stays: always allowed). The FK `SET NULL` is the backstop;
  the explicit update keeps `updatedAt` correct for merge (ADR-0010).
- Lots and coffees: unchanged (`StockInUseException` already covers brews).

### 2.6 Bag choices — `lib/core/stock/`
- `LotStock` gains `final DateTime? lastBrewedAt` (optional ctor parameter; M2 call sites unchanged).
  `LotsRepository.watchAll()` adds `MAX(brews.brewedAt)` to its existing query.
- `class LotChoice { final LotStock stock; final Coffee coffee; }` and
  `Stream<List<LotChoice>> LotsRepository.watchChoices()`: the same query joined with `coffees` (one
  private query builder serves both streams). Provider `lotChoicesProvider`.
- `stock_math.dart`: `double remainingAfterBrew(LotStock s, {required double dose, double counted = 0})`
  = `roundGrams(s.remainingGrams + counted − dose)`; `counted` is the dose this brew already used from the
  same bag (edit).

### 2.7 Database, migration, CI — `lib/core/db/app_database.dart`
- `schemaVersion => 4`. `from3To4: (m, schema) async { … }` using the **v4 `schema` argument** only:
  - `m.alterTable(TableMigration(schema.brews, columnTransformer: {schema.brews.methodId:
    Constant(builtInId('method', 'v60'))}, newColumns: [ …every other new column… ]))` — `methodId` gets its
    value from the transformer and is not listed in `newColumns`. No brew can exist before
    M4 except in tests; the transformer only guarantees the rebuild never fails on a stray row.
    Foreign keys are off during migrations (they are switched on in `beforeOpen`, which also re-seeds
    built-in methods).
  - Create the indexes `brewsMethod`, `brewsRecipe`, `brewsGrinder`.
- Run `dart run drift_dev make-migrations`; commit `drift_schema_v4.json`, the steps file and
  `test/drift/app_database/**`. The CI drift step must pass unchanged.

### 2.8 Export (ADR-0010)
`data.json.schemaVersion` = **4**. The `brews` array (drift `toJson(serializer: exportSerializer)`) has:
`id, lotId, methodId, recipeId, doseGrams, waterGrams, beverageGrams, waterTempC, grinderId, grindSetting,
totalTimeMs, bloomEndMs, pourMarksMs, notes, brewedAt, createdAt, updatedAt`. `pourMarksMs` is a JSON array
of ints. There is **no** `brewMarks` array (ADR-0013).

## 3. Timer and platform

### 3.1 Clock and state machine — `lib/features/brew/ui/timer/` (pure Dart + `ChangeNotifier`)
- `brew_clock.dart`: `abstract interface class BrewClock { DateTime now(); Duration monotonic(); }`,
  `SystemBrewClock` (`DateTime.now()`, one started `Stopwatch`), `brewClockProvider` (overridable).
- `brew_timer.dart`:
  ```dart
  enum TimerStatus { idle, running, stopped }
  enum TimerAction { start, endBloom, pour, stop }            // what the pill does next
  enum TimerEvent { started, bloomEnded, poured, stopped, resumed } // returned for feedback
  class BrewTimer extends ChangeNotifier {
    BrewTimer({required BrewClock clock, required TimerPhases phases, BrewTiming initial = const BrewTiming()});
    static const Duration tapGuard = Duration(milliseconds: 500);
    TimerStatus get status; TimerPhases get phases; set phases(TimerPhases p); // StateError while running
    DateTime? get startedAt;      // UTC wall clock of the current run; null when loaded from storage
    TimerAction? get nextAction;  // null unless idle or running
    bool get showsStop;           // running && nextAction != TimerAction.stop
    bool get canResume;           // stopped after a live run (not after load())
    Duration elapsed();           // idle: 0; running: ADR-0013 max rule, clamped to maxBrewTime; stopped: total
    Duration? get bloomEnd; List<Duration> get pours;
    TimerEvent? primary();        // pill; null when guarded or stopped
    TimerEvent? stop();           // secondary Stop; null when guarded or not running
    TimerEvent? resume();         // null when guarded or !canResume
    bool acceptsTap();            // false inside tapGuard of the last accepted action (pill Save uses it)
    void load(BrewTiming t);      // edited/stored times: stopped (canResume false), or idle when t.totalMs == null
    BrewTiming toTiming();        // ms; idle → empty; running → StateError
  }
  ```
- Transitions (the phase table is data from `TimerPhases`, no method names):

  | Status | `nextAction` | Pill tap | Secondary |
  |---|---|---|---|
  | idle | start | → running; `startedAt`, mono start set; `started` | Save (manual, §3.3) |
  | running, `bloom` on and no bloom end yet | endBloom | sets `bloomEnd = elapsed`; `bloomEnded` | Stop |
  | running, `pours` on (bloom done or off), fewer than `maxPourMarks` pours | pour | appends `elapsed`; `poured` | Stop |
  | running, otherwise | stop | → stopped, `total = elapsed`; `stopped` | — |
  | stopped | — (pill = Save) | Save if `acceptsTap()` | Resume (if `canResume`) |
- `stop()` = the pill's stop transition. `resume()` clears `total` and returns to running with the same
  start pair and marks. Every accepted action (pill, Stop, Resume) records the monotonic time for the
  guard; guarded calls return null and change nothing.
- Clearing times = `load(const BrewTiming())` → idle.
- **Timer rules** (ADR-0013, clarified 2026-11-30 before release):
  1. **`elapsed()` never decreases.** On each reading while running, if wall elapsed > monotonic elapsed,
     move the monotonic start back by the gap (`mono0 -= wallElapsed − monoElapsed`); later readings then
     never drop below an earlier one, even if the wall clock is set back afterwards. Clamp to `maxBrewTime`.
  2. **No marks at the clamp.** Once `elapsed() ≥ maxBrewTime`, `nextAction` is `stop` (total =
     `maxBrewTime`); `primary()` never records a bloom end or pour at or after the clamp.
  3. **Bloom is done once any pour exists.** The "bloom on and no bloom end yet" row applies only when
     `pours` is empty; after a method change while stopped (B10) Resume continues with pour or stop.
  4. **Invariant:** any `toTiming()` result (any sequence of accepted actions, `phases` changes while
     stopped, Resume, wall/monotonic jumps on the fake clock) passes `checkBrewTiming`. Tommaso: cover
     wall set back after a sleep, run past 48 h, and bloom added after pours then Resume.

### 3.2 Feedback and keep-awake
> Changed in F1 (spec f1 §3, ADR-0034): vibration and sound go through `TimerCues` (`coffee_diary/timer_cues`).
- `lib/core/platform/keep_awake.dart` (ADR-0014): `KeepAwake` (`Future<void> set(bool on)`), channel
  `coffee_diary/screen`, method `keepAwake` with a bool argument; swallows `PlatformException` and
  `MissingPluginException`. `keepAwakeProvider`.
- Native (Sergio): `android/app/src/main/kotlin/.../MainActivity.kt` overrides `configureFlutterEngine`
  and toggles `FLAG_KEEP_SCREEN_ON`; `ios/Runner/AppDelegate.swift` registers the channel in
  `didInitializeImplicitFlutterEngine` on `engineBridge.applicationRegistrar.messenger()` and sets
  `UIApplication.shared.isIdleTimerDisabled`. Unknown methods → `notImplemented`.
- `lib/features/brew/ui/timer/timer_feedback.dart`: `TimerFeedback(AppSettings Function() settings, KeepAwake)`
  with `Future<void> on(TimerEvent e)`:
  - haptics on: `started`/`stopped`/`resumed` → `HapticFeedback.heavyImpact()`, `bloomEnded`/`poured` →
    `mediumImpact()`;
  - sound on: `SystemSound.play(SystemSoundType.click)`;
  - keep-awake on: `started`/`resumed` → `set(true)`, `stopped` → `set(false)`.
  - `release()` → `set(false)`; the brew screen calls it on dispose and when times are cleared.
  - Settings are read at each event (a change in Settings applies to the next tap).

### 3.3 Brew form — `lib/features/brew/ui/brew_form_screen.dart`
`BrewFormScreen({String? brewId})`, a `FormPage(guardDiscard: true, actions: …)` (§4.1).
- **Fields (in order):**
  1. `MethodField(selectedId, onChanged, lastUsed: methodLastUsedProvider, enabled: status != running)`.
     Changing it: `timer.phases = TimerPhases.of(m)` (B11 union when editing), clear `recipeId`, `markDirty`.
  2. `LotField(selectedId, onChanged, helperText: …)` (§4.2). The helper uses `remainingAfterBrew` with the
     dose being typed (and `counted` = the stored dose when editing the same bag):
     `brewLotLeftAfter(grams)`, or `brewLotOverdrawn(grams)` when negative.
  3. Recipe `PickerField(label: fieldRecipe, value: recipe name, onTap: showPickSheet<Recipe>(the method's
     recipes, A–Z), onClear: clear link)`, shown per B4. A pick runs `controller.load(recipe.values)`.
  4. `BrewValuesFields(method, controller, extraFields: editing ? old.values.present : {})`.
  5. Notes (`fieldNotes`, multi-line).
- **Bottom:** `BrewTimerBar(timer, save, onEditTimes)` (§4.3). Timer events call `markDirty()` and
  `feedback.on(event)`.
- **New brew defaults:** B2. The form waits for methods, choices and last-used to load (loading =
  `Scaffold(appBar: AppBar())`, as M3 forms).
- **Save** (only through FormPage's `save`): build `BrewDraft(methodId, lotId, recipeId,
  controller.toValues(), timer.toTiming(), notes)`; `create(draft, brewedAt: timer.startedAt)` or
  `update(id, draft)`; then `resolveDepletion(context, ref, result)`; then pop (M2 lot-form order).
  M5 adds only a notification-permission request right here (reminders themselves are scheduled by a
  reactive service, ADR-0017) — keep save in one method.
- **Edit:** loads the brew once (`brewEntryProvider`), `controller.load(brew.values)`,
  `timer.load(brew.timing)` with `phases = TimerPhases.of(method) | brew.timing.present`.

### 3.4 Edit times — `lib/features/brew/ui/brew_times_page.dart`
> Changed in F1 (spec f1 §4.6): bloom first, Total last, splits under each mark.
`Navigator.push<BrewTiming>(MaterialPageRoute(fullscreenDialog: true, …))` from the bar. A `FormPage`
(title `brewTimesTitle`, `guardDiscard`) with:
- `DurationField` total (required when any mark is filled), bloom end (when `phases.bloom`), one
  `DurationField` per pour with a remove `IconButton` (when `phases.pours`), and a `brewAddPour` text
  button (hidden at `maxPourMarks`). A `brewClearTimes` text button pops `const BrewTiming()`.
- Validators mirror `checkBrewTiming` with field-level messages (§5); Save pops
  `checkBrewTiming(…)` (pours sorted). The bar then calls `timer.load(result)`.
- Untouched fields keep their stored milliseconds (`DurationController`, §4.1).

### 3.5 Diary, detail, routes
- `features/brew/ui/diary_screen.dart` → `EntityListPage` (no FAB; the shell FAB is "New brew"):
  - sections per local day of `brewedAt` (`diaryDayLabel`: `diaryToday`, `diaryYesterday`, else
    `DateFormat.yMMMEd(locale)`), rows newest first;
  - row: `methodIconData` icon; title = `brewTitle` (coffee name, or `methodLabel` when there is no bag);
    subtitle = `brewSubtitle` (`methodLabel` when the title is the coffee, `unitGramsDecimal(dose)`,
    `brewRatioValue` when computable with the method's basis, `formatBrewDuration(total)` when set, joined
    with ` · `); tap → detail; action `commonDelete` with confirm `brewDeleteTitle`/`brewDeleteMessage`;
  - `failed` from the provider error; empty → `diaryEmptyTitle|Message`.
  - `lib/core/brew/brew_labels.dart` holds `String diaryDayLabel(AppLocalizations, String locale, DateTime
    local)`, `String brewTitle(AppLocalizations, BrewEntry)` and `String brewSubtitle(AppLocalizations,
    String locale, BrewEntry)`; they only compose existing formatters. They live in `core/brew/` (not in the
    feature) because the M5 rating screen and reminders and the M6 backup status reuse them.
- `features/brew/ui/brew_detail_screen.dart`: app bar = `methodLabel`, menu Delete (destructive confirm,
  then pop); handed FAB `brewEdit` → edit route. Body (`ListView`, bottom padding `Sizes.fabClearance`):
  date-time (`DateFormat.yMMMEd().add_Hm()`, local), coffee row (tap → coffee detail), every non-null
  value with its `brewFieldLabel` (grinder by name, archived included), ratio, recipe name, total time,
  bloom end, pours (`brewPourAt(n, time)`), notes. A missing brew (deleted) pops.
- `AppShell`: the Diary action pushes `AppRoutes.brewNew` (remove `_comingSoon`; keep the ARB key only
  if still used).
- Routes (top level, outside the shell; `/brews/new` before `/brews/:brewId`):

  | Route | Helper | Screen |
  |---|---|---|
  | `/brews/new` | `AppRoutes.brewNew` | `BrewFormScreen()` |
  | `/brews/:brewId` | `brew(id)` | `BrewDetailScreen(brewId:)` |
  | `/brews/:brewId/edit` | `brewEdit(id)` | `BrewFormScreen(brewId:)` |

  M5 adds `/brews/:brewId/rate` (the notification target) after `/brews/:brewId/edit`.

### 3.6 Depletion feedback (L4) — `lib/core/stock/depletion_prompt.dart`
`resolveDepletion` shows **one** SnackBar for `result.archived` (`lotArchivedSnackCount(count)`) whose
single Undo unarchives all of them. Proposals keep one dialog per bag. Remove `lotArchivedSnack` when
unused.

## 4. Shared UI (Dario)

### 4.1 Kit — `lib/core/ui/`
- `form_page.dart`: optional `Widget Function(BuildContext context, VoidCallback? save)? actions`. Null =
  today's handed Save. When set, it replaces the bottom area; `save` is null while saving and runs the
  same validate/saving/error path. No other change.
- `duration_field.dart`: `DurationController extends TextEditingController` (`DurationController({Duration? initial})`,
  `Duration? get duration` — returns `initial` while the text equals its formatted form, else parses);
  `DurationField({required String label, required DurationController controller, bool required = false,
  String? Function(Duration?)? validator, String? helperText})`: `TextInputType.number` (rc.13: the datetime keyboard hid `:` behind a long press) with `DurationInputFormatter` (adds the colons as digits are typed), hint `durationHint` ("316 = 3:16"),
  validates format and `≤ maxBrewTime` before `validator`.
- `lib/core/utils/durations.dart` (Sergio, S1): `String formatBrewDuration(Duration d)` (`m:ss`, `h:mm:ss`
  from 1 h, floor to seconds) and `Duration? parseBrewDuration(String)` (digits only as a stopwatch entry via `formatDurationDigits`, at most 6; `m:ss`, `h:mm:ss`; seconds
  and minutes < 60 after a colon; null on anything else).
- `picker_field.dart`: `bool enabled = true` (disabled look, no tap) for the locked method.
- `handed.dart`: `HandedActionPair({required Widget primary, Widget? secondary})` — inside
  `HandedActionArea`, a row with the secondary on the inner side of the primary (`Spacing.m` apart; left
  of the primary for right/center handedness, right of it for left handedness). The timer bar uses it;
  M9's share preview reuses it (no second row widget).

### 4.2 Pickers
- `core/equipment/method_field.dart`: add `Map<String, DateTime> lastUsed = const {}` and
  `bool enabled = true`. `sortMethods(list, l10n, {lastUsed})` puts used methods first (latest first),
  then today's order — one sort function.
- `core/equipment/brew_values_fields.dart`: add `Set<BrewField> extraFields = const {}`; shown fields =
  `method.valueFields ∪ extraFields`, enum order.
- `core/stock/lot_field.dart`: `LotField({required String? selectedId, required ValueChanged<String?> onChanged, String? helperText})`
  over `lotChoicesProvider`: `showChoiceSheet<LotChoice?>` with `[null (brewNoLot), ...active + current]`,
  ordered by `lastBrewedAt` desc (never used last), then coffee name A–Z, then roast date desc;
  `searchable: true`; label `lotChoiceLabel(l10n, locale, choice)` = coffee name · roaster · roast date
  (`DateFormat.MMMd`) · grams left (`unitGramsDecimal`), skipping missing parts. Field label `brewLotField`.

### 4.3 Timer bar — `lib/features/brew/ui/widgets/brew_timer_bar.dart`
> Changed in F1 (spec f1 §4.7): marks caption replaced by the `BrewTimeline` strip + one split line.
`BrewTimerBar({required BrewTimer timer, required VoidCallback? save, required ValueChanged<TimerEvent> onEvent, required VoidCallback onEditTimes})`.
- Layout (top to bottom, `surfaceContainer`, top hairline): elapsed time (`displayMedium`, tabular figures,
  `formatBrewDuration`), a caption (phase: `timerPhaseBloom` in tertiary, `timerPhaseBrewing`; when not
  running: the marks summary `brewBloomAt` · `brewPourAt`… or `timerTapToEdit`), then
  `HandedActionPair(primary: pill, secondary: secondary button)` (§4.1).
- Pill: `FilledButton` stadium, height `Sizes.timerHeight`, min width `Sizes.timerMinWidth`, icon + label
  (`timerStart`, `timerEndBloom`, `timerPour(n)`, `timerStop`, then `commonSave`). Secondary:
  `FilledButton.tonal`, height `Sizes.minTouch`+, icon + label (`commonSave`, `timerStop`, `timerResume`).
  Both set `enableFeedback: false` (ADR-0014). Labels scale down (`FittedBox`) instead of overflowing.
- The time display and caption are one tappable area (`timerEditTimes` semantics) when not running.
- A `Ticker` redraws only while running and only when the shown second changes.
- Size budget at 360×640: the bar is ≤ 200 dp tall, leaving the form ≥ 340 dp.

## 5. Strings (EN template + IT), Dario
Every key has a description; IT uses "sacchetto" for bag.
- **Form:** `brewEditTitle`, `brewLotField` (Coffee / Caffè), `brewNoLot` (No bag / Nessun sacchetto),
  `brewLotLeftAfter` (`{grams}` double: "{grams} g left after this brew"), `brewLotOverdrawn` (`{grams}`:
  "Uses {grams} g more than what is left"), `fieldRecipe`.
- **Timer:** `timerStart`, `timerEndBloom`, `timerPour` (`{n}` int: "Pour {n}" / "Versata {n}"),
  `timerStop`, `timerResume`, `timerPhaseBloom`, `timerPhaseBrewing`, `timerTapToEdit` ("Tap to enter
  times"), `timerEditTimes`.
- **Times page:** `brewTimesTitle`, `brewTotalTime`, `brewBloomEnd`, `brewPourN` (`{n}`), `brewAddPour`,
  `brewClearTimes`, `brewBloomAt` (`{time}` String), `brewPourAt` (`{n}`, `{time}`),
  `validationDurationFormat` ("Use m:ss or h:mm:ss"), `validationDurationMax` ("At most 48 h"),
  `validationTimeBeforeTotal`, `validationTimeAfterBloom`, `validationTotalNeeded`; duplicates reuse
  `validationDuplicate`.
- **Diary/detail:** `diaryToday`, `diaryYesterday`, `brewEdit`, `brewDeleteTitle`, `brewDeleteMessage`
  ("The grams go back to the bag."), `brewRecipe`, `brewPours`.
- **Stock:** `lotArchivedSnackCount` (plural: "Bag finished and archived" / "{count} bags finished and
  archived").

## 6. Deferred (not M4)
- Recovering a running timer after the OS kills the app (B17); editing `brewedAt` (B9).
- "Brew again" from a brew, "Save as recipe", recipe bloom/pour targets and timer alerts at targets.
- A louder/custom timer sound (needs an audio plugin, ADR-0014).
- Diary search/filters and paging (after M10; M8 ST12); brew photo (after M7; reuses ADR-0022); rating and
  reminder (M5).
- On-device integration test of the full happy path (with export, M6).

## 7. Tasks (order: S1 → D1 → S2; Tommaso starts unit tests after S1)

**S1 — Sergio: data, timer logic, platform.** §2, §3.1, §3.2 (keep-awake + native + `TimerFeedback`),
`core/utils/durations.dart`, `BrewValues.present`. AC:
- `build_runner`, `make-migrations` and the CI drift step are clean; v4 snapshot, steps and migration
  tests committed.
- Every repository validates before writing; `checkBrewTiming`/`checkBrewValues` are the only range rules;
  no switch over `BrewField` added; no method-name branch anywhere.
- `BrewTimer` has no Flutter widget import and no `DateTime.now()`/`Stopwatch` (only `BrewClock`).
- M2/M3 tests pass untouched (converter refactor included).
- Hand-off lists `git diff --stat main...HEAD`; every claim is checked against the diff.

**D1 — Dario: kit, pickers, bar, strings.** §4, §5, §3.6, DESIGN.md (timer bar, DurationField,
FormPage `actions`, LotField, `HandedActionPair`). Sergio writes `core/brew/brew_labels.dart` in S2. AC:
- `core/ui/` knows no entity; the timer bar takes a `BrewTimer` and callbacks, no repository.
- Pill and secondary follow all 3 handedness modes; ≥ 48 dp targets; tokens only; dark mode checked.
- EN + IT complete; the longest IT pill/secondary labels fit at 360 dp without overflow.
- Async callbacks catch `on Exception` with a localized message; no `on Object`.

**S2 — Sergio: screens and routes.** §3.3–§3.5. AC:
- The form is a `FormPage`; the diary is an `EntityListPage`; no own Save button, discard dialog or
  save try/catch in screens.
- Timer events go through `TimerFeedback`; keep-awake is released on dispose (verified by test).
- Forms validate everything the repositories check (ranges, timing order) before writing.
- Smoke-test each form at 360×640 with a real pump before hand-off; never patch kit defects locally.

**T1 — Tommaso: tests.** Reuse `createTestDb`, `Fixtures` (add `brew` with method/lot/values/timing),
`pumpCoffeeDiary`, `usePhoneView`; add `FakeBrewClock` (`advance(Duration, {Duration? wallExtra,
Duration? wallBack})`) and `FakeKeepAwake` (records calls) in `test/helpers/`.
- **Unit:**
  - `brew_timer_test` (fake clock): every phase set — none (start→stop), bloom (start→endBloom→stop),
    pours (start→pour×3; Stop control), both (start→endBloom→pour×2→stop); `nextAction`/`showsStop` per
    state; guard: a second tap at +499 ms ignored, at +500 ms accepted, Stop then Resume at +100 ms
    ignored, pill Stop then Save at +100 ms rejected by `acceptsTap`; resume keeps start and marks;
    elapsed: mono only, wall ahead (sleep) → wall, wall back → mono, clamp at 48 h; after 30 pours the pill is Stop;
    `phases` setter throws while running; `load`/`toTiming` round-trip; `load(empty)` → idle.
  - `brew_timing_test`: every `checkBrewTiming` rule at its boundary; `only` and `|`; converter SQL and
    `jsonEncode`/`jsonDecode` round-trip, unknown/non-int items dropped, sorted.
  - `durations_test`: format (0:00, 0:59, 59:59, 1:00:00) and parse (45, 2:05, 1:02:03, invalid `1:75`,
    `abc`, negative).
  - `brews_repository_test`: create drops fields and phases the method lacks; recipe of another method →
    `ArgumentError`, missing recipe → null; update keeps stored extra fields (B11) and `brewedAt`; moving a
    brew between bags tracks both; depletion: crossing to 0 proposes / auto-archives once; diary order and
    joins (no bag, archived grinder); `watchMethodLastUsed`; streams emit.
  - In-use: method and grinder with brews → `InUseException`; recipe delete nulls `recipeId` and bumps
    the brew's `updatedAt`; lot with brews still blocked.
  - `lots_repository_test` (extend): `lastBrewedAt`, `watchChoices`, `remainingAfterBrew`.
  - `export_serializer_test` (extend): `brews` key set = §2.8; `pourMarksMs` is a JSON list.
  - `keep_awake_test`: channel calls recorded; missing plugin swallowed. `timer_feedback_test`: haptic
    types and `SystemSound.play` via `SystemChannels.platform` per setting on/off; keep-awake true/false.
  - `app_database_test`: schema version 4. Migration v3 → v4 (and v1, v2 → v4) with `migrateAndValidate`;
    a v3 brew row survives with `methodId = method:v60`, empty marks.
- **Widget:** `handed_action_pair_test` (inner-side placement in the 3 handedness modes, no secondary),
  `brew_labels_test` (Today/Yesterday/date, title with and without bag, subtitle parts), `form_page_test`
  (custom `actions`, `save` null while saving), `duration_field_test`,
  `lot_field_test` (order, "No bag", archived current shown, search), `brew_timer_bar_test` (labels per
  state, Stop beside the pill in 3 handedness modes, ticker updates after advancing the fake clock, edit
  tap disabled while running), `depletion_prompt_test` (2 archived → one SnackBar, Undo unarchives both).
- **Flow** `features/brew/brew_flow_test.dart`: New brew defaults to the last method and bag; V60 with
  timer start → end bloom → 2 pours → Stop → Resume → Stop → Save: diary row and detail show times, the
  bag's remaining drops by the dose; espresso without timer via Edit times `0:28`; recipe prefill; edit
  a brew (change bag) then delete it; method hidden later still shows in detail; discard guard while
  running; delete method/grinder used by a brew shows the in-use message; IT labels.
- **Phone** `features/brew/brew_phone_test.dart` (360×640, EN and IT): the brew form in idle, running
  (bloom, pour) and stopped renders without overflow; the notes field scrolls above the bar; an invalid
  dose scrolled out of view + Save → no write, error shown, Save enabled again; the times page with 5
  pours scrolls and saves; diary and detail render.

## 8. Definition of done
- CI green incl. the drift-schema step; `flutter analyze` 0 issues; `dart format` clean.
- No new dependency; no new permission; the platform channel is tested in Dart and checked by hand.
- EN and IT complete; every form has a phone-size test; no `on Object` in `lib/`.
- The doc updates in §10 are applied on the branch; CHANGELOG has the M4 entry; ROADMAP shows M4 done.
- Hand-offs checked against `git diff`/`git status` by the coordinator; Rita's checklist passes.
- **Device check by the coordinator** before merge (Android emulator + iOS simulator, results in the PR):
  lock the screen for 30 s mid-brew and the time is right; the screen stays on while running (setting on)
  and dims normally after Stop. Haptics and click need a real phone: they are checked at the final test
  (M11 §9 D). B1–B17 are listed in the PR; the **owner validates them at the final test** (M11 §9).

## 9. What M5 (rating + reminder) gets from M4
- `ratings.brewId` → brews **CASCADE**; brew delete needs no change.
- Reminders are derived from unrated brews by a reactive service (ADR-0017); `BrewFormScreen`'s save only
  requests notification permission after `create` (new brews only). The notification opens
  `/brews/:brewId/rate` (M5 route).
- `core/brew/brew_labels.dart` (`brewTitle`, `brewSubtitle`) gives the rating screen and the reminder texts
  the same wording as the diary.
- The brew detail's handed FAB becomes "Rate" in M5; Edit moves to the app-bar menu.

## 10. Doc updates to apply (on the M4 branch)
- **ARCHITECTURE.md**
  - Stack/planned list: remove `wakelock_plus` (ADR-0014). Add: keep-awake via our own platform channel;
    haptics and sound from `flutter/services`.
  - Layout: add `core/brew/  # brews repository, timing rules, brew labels — shared by brew, rating,
    stats, export, share (ADR-0013)` and `core/platform/  # small platform channels (keep-awake, ADR-0014)`;
    `features/brew/` = diary, brew form, timer (`ui/timer/`).
  - Data model: schema version **4**. `brews`: `lotId?` (restrict), `methodId` (restrict), `recipeId?`
    (set null), `grinderId?` (restrict), `doseGrams`, `waterGrams`, `beverageGrams`, `waterTempC`,
    `grindSetting`, `totalTimeMs`, `bloomEndMs`, `pourMarksMs` (list of ms, text), `notes`, `brewedAt`.
    Drop the planned `photoPath` (brew photos deferred, ADR-0022). **Remove the `brew_marks` row.**
  - Rules: add "Brew timing: ms from the start; `checkBrewTiming` invariants; elapsed = max(monotonic,
    wall clock); marks stored on the brew row (ADR-0013)". Add "Editing a brew never drops stored values
    or marks; create drops what the method does not show". Add "`brewedAt` = timer start or save time".
    Extend References: methods and grinders used by brews throw `InUseException`; deleting a recipe
    unlinks its brews and bumps their `updatedAt`.
  - Export: example `schemaVersion: 4`; remove `"brewMarks": []`; arrays (M4): `brews` field list in
    [specs/m4-brew.md](specs/m4-brew.md#28-export-adr-0010).
- **DESIGN.md** (Dario, in D1): timer bar (pill + inner-side secondary, captions, tabular numerals, bloom
  in tertiary), `FormPage.actions`, `DurationField`, `PickerField.enabled`, `LotField`, `HandedActionPair`,
  `sortMethods` recency.
- **TESTING.md** (Tommaso): the timer state machine is tested with a fake `BrewClock`; widget tests stub
  the `coffee_diary/screen` channel.
- **PRODUCT.md** (owner approval): after the final test, record validated B-decisions under F4; F1
  timer "sound" = system click (ADR-0014).
- **ROADMAP.md / CHANGELOG.md** (Carlo): M4 status and entry.
