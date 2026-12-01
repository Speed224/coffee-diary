# F1 — Owner feedback round 1 (spec)

Owner: **Arturo** · Branch `feat/f1-owner-feedback` (off `main` **after M7 and M8 are merged**) ·
ADR-0008 (catalog), ADR-0011 (methods as data), ADR-0013 (timing), ADR-0014 (keep-awake; feedback part
superseded), ADR-0019/0021 (files channel, backup), ADR-0020 (import), **ADR-0034** (timer cues channel),
**ADR-0035** (grinder scales, schema **v8**), **ADR-0036** (backup location: Drive option, app folder). Drive option changed in F2 (ADR-0037).

Source: the owner tested M6 on his Android phone (Nothing Phone (2a) "A142", Android 16, system touch sounds
**off**) and asked for items 1–9 below, then item OF13 (backup location). The M5 rating reminder (his item 10)
worked on the phone: **no change**. Those requests are **owner decisions**. The details filled in by the
architect are marked *(architect)* and go on the owner verification list (§10).

Assumes M7 + M8 landed as on `feat/m8` (57eff90): schema **v7**; `exportSteps` keys `1..6`; fixtures
`test/fixtures/export/v1..v6.json`; Stats is the third branch of the shell; `core/ui/choice_sheet.dart`,
`core/equipment/brew_values*.dart`, `features/brew/ui/widgets/brew_timer_bar.dart`,
`features/brew/ui/brew_times_page.dart`, `features/stock/ui/widgets/lot_fields.dart` as on that branch.

## 0. Decisions

| # | Decision |
|---|---|
| OF1 | **Bottom navigation follows handedness** (owner). Right: Settings · Stats · Stock · **Diary** (Diary at the right edge). Left: **Diary** · Stock · Stats · Settings. *(architect)* **Center = left order** (Diary first, as today): with four tabs there is no middle slot, and the left-to-right reading order is the familiar default. Branch indexes, routes and the start tab (Diary) do not change; only the visual order does. Physical order, not mirrored by RTL (like `HandedActionPair`). |
| OF2 | **Grinder click settings** (owner): optional min clicks, max clicks, step. *(architect)* Step is one of **1 · 0.5 · 0.25 · 0.1** (chips; default 1). Fellow-Ode-style thirds: use step 1 and count positions. Limits 0–999, ≤ 2 decimals, max > min, `(max − min)` a whole number of steps, ≤ 2,000 steps. |
| OF3 | **Grinder RPM** (owner): optional min/max for electric grinders. *(architect)* Whole numbers 10–5,000, **multiples of 10**, max > min; the slider moves in steps of 10. |
| OF4 | **Brew form grind controls** (owner): grinder with a click range → clicks slider instead of the free text; RPM range → RPM slider; no range → free text as today. *(architect)* Sliders have − / + buttons for single steps (a 400-click range is < 1 dp per click at 360 dp) and a clear button; no value = "–". Picking another grinder clears clicks and RPM (they mean nothing on another grinder); the text setting stays. A stored value is never hidden or dropped (B11): out-of-range widens the slider, a value whose grinder lost its range shows in a number field. |
| OF5 | *(architect)* **Clicks and RPM are stored as numbers on brews and on recipes** (`grindClicks`, `grindRpm`); recipes prefill them like every other value (B4). They are not validated against the grinder's current range (changing a grinder must not invalidate old brews). |
| OF6 | **Origins ordered by production volume** (owner), built-ins first, custom origins after them A–Z; search unchanged. Order = USDA 2025/26, FAOSTAT 2024 for countries USDA does not list (§2.8). Baked as data, refreshed only by a spec change. |
| OF7 | **Multi-choice sheets apply on dismiss** (owner): tapping outside, swiping down or Back keeps the ticks; **no Done button**; search stays at the bottom (thumb zone). Applies to every multi sheet: varieties, coffee flavor notes, rating flavor tags (M5). *(architect)* No "cancel" path: untick to undo. A drag handle on top shows the sheet can be swiped away. |
| OF8 | **Bag price + price per kg** (owner). *(architect)* **Only the price is stored**; per kg is derived (`price × 1000 ÷ weight`), so the two can never disagree and nothing new is exported. The field typed last is the anchor: typing the price updates per kg; typing per kg updates the price; changing the weight keeps the anchor and recomputes the other. Both 2 decimals, `,` or `.` accepted, shown in the app language. Per kg before the weight is typed is kept and turns into a price once the weight is there. |
| OF9 | **Edit times page** (owner): bloom first (tinted green, bloom icon), then pours, then **Total at the bottom**; every mark shows its split (time since the previous mark, `+0:30`), Total shows `+0:40 after the last mark`. *(architect)* Splits use time order (rows may be typed out of order; they are sorted on save, as today). "Enter the total" is reported once on the Total field, not on every mark. |
| OF10 | **Compact timeline on the brew screen** (owner: "a long list that goes off-screen"). *(architect)* Replace the joined marks caption with a **segmented strip** (bar proportional to time: bloom green, pours alternating brown tones, the running or final tail neutral) and **one line with at most three parts**: the last two marks with their splits and the tail (`Pour 3 +0:25 · Pour 4 +0:30 · +0:12` while running, `… · End +0:40` after Stop). It scales down, never wraps or ellipsizes, never overflows at 360 dp. The compact (keyboard) bar shows only the strip, 3 dp, inside its top padding; its height does not change. |
| OF11 | **Timer vibration and sound work whatever the system touch settings** (owner) — ADR-0034. *(architect)* Sound = the notification stream: **muted when the phone is in silent or vibrate mode** (Android ringer mode, iOS silent switch), loudness = notification/ringer volume. Vibration = alarm usage on Android (ignores touch feedback and silent mode; follows the system "alarm vibration" level), strongest impact on iOS. Two sounds generated by our tool: a rising two-tone for start/stop/resume, a short tick for bloom/pour. The "Timer vibration" and "Timer sound" settings stay and get a subtitle saying what they follow. |
| OF12 | *(architect)* **Not in F1:** per-kg price on the bag tile or in stats; splits on the brew detail page; "remember the last clicks per coffee"; a louder/longer "time's up" alarm; custom click steps. |
| OF13 | **Backup location: explicit Google Drive option + automatic "Coffee Diary" folder** (owner) — ADR-0036. **No Drive REST API, no Google sign-in/OAuth, no `INTERNET` permission, no keys**: everything stays in the system pickers (offline rule, ADR-0033 gate, no secrets). *(architect)* Android: "Backup location" opens a choice — **Google Drive** (only when the Drive app is installed; one backup file, as today; Drive does not let apps create folders, so the sheet says to tap "New folder → Coffee Diary" in the picker) or **Folder on this phone or another app** (folder picker; the app creates/reuses a "Coffee Diary" folder inside and the backup file in it, and re-creates them if deleted). iOS: one folder picker; the app creates/reuses "Coffee Diary" inside the chosen folder (iCloud Drive suggested in the hint). An automatic iCloud app folder needs the paid Apple Developer Program (Q3) — future option. |

## 1. Dependencies, permissions, assets
- **No new package.**
- Android permission **`android.permission.VIBRATE`** (normal, no prompt) in `android/app/src/main/AndroidManifest.xml`;
  add it to the ADR-0033 allowlist `tool/release/android_permissions.txt` with `# F1 timer vibration (ADR-0034)`
  — if M11 has not created the file yet, add `VIBRATE` to the initial list of m11 spec task S4 instead (doc pass §11).
- Android manifest `<queries><provider android:authorities="com.google.android.apps.docs.storage"/></queries>`
  (package visibility for the Drive check, ADR-0036; not a permission).
- Assets: `assets/sounds/timer_edge.wav`, `assets/sounds/timer_mark.wav` (~9 KB), declared in `pubspec.yaml`
  (`flutter: assets: [assets/sounds/]`); `android/app/build.gradle.kts` `androidResources { noCompress += "wav" }`.

## 2. Data (Sergio, S1)

### 2.1 Schema v8 — `lib/core/db/` (ADR-0035)
- `tables/grinders_table.dart`: `RealColumn clickMin`, `clickMax`, `clickStep` (nullable); `IntColumn rpmMin`,
  `rpmMax` (nullable). Doc comments state units and the all-or-none rule.
- `tables/brews_table.dart` and `tables/recipes_table.dart`: `RealColumn grindClicks` (nullable),
  `IntColumn grindRpm` (nullable), declared right after `grindSetting`.
- `app_database.dart`: `latestSchemaVersion = 8`; `from7To8`: `m.addColumn` for the 9 columns. Run
  `make-migrations` → `drift_schemas/app_database/drift_schema_v8.json` + generated test files committed.
- `core/export/export_migrations.dart`: `7: _same, // v8 added grinder scales and brews/recipes grindClicks, grindRpm (null in v7)`.
- Fixture `test/fixtures/export/v7.json` (a v7 export with a grinder, a recipe and a brew with `grindSetting`).

### 2.2 Grind scales — `lib/core/equipment/grind_scale.dart` (new, pure Dart)
```dart
/// Positions min, min + step, …, max of a grinder adjustment (ADR-0035).
class GrindScale {
  const GrindScale({required this.min, required this.max, required this.step});
  final double min, max, step;
  /// Number of steps from min to max.
  int get steps;                    // ((max - min) / step).round()
  /// [value] snapped to the nearest position, clamped to the scale (2 decimals).
  double snap(double value);
  /// This scale widened to contain [value] (stored data outside the range); same step.
  GrindScale including(double? value);
}
/// Click steps offered by the grinder form, largest first.
const List<double> clickSteps = [1, 0.5, 0.25, 0.1];
/// RPM slider step.
const int rpmStep = 10;
/// Limits of stored click values and click scales.
const double minClicks = 0, maxClicks = 999;
/// Limits of stored RPM values and RPM scales.
const int minRpm = 10, maxRpm = 5000;
/// Most steps a click scale can have.
const int maxClickSteps = 2000;

/// The one rule for a grinder's scales (repository, import check, form).
/// Throws [ArgumentError] (partial set, step not in [clickSteps], too many decimals, not whole steps,
/// RPM not a multiple of [rpmStep], > [maxClickSteps]) or [RangeError] (out of limits, max <= min).
void checkGrinderScales({double? clickMin, double? clickMax, double? clickStep, int? rpmMin, int? rpmMax});

extension GrinderScales on Grinder {
  /// The click scale, or null when the grinder has none.
  GrindScale? get clickScale;
  /// The RPM scale (step [rpmStep]), or null.
  GrindScale? get rpmScale;
}
```
"Whole steps": `|(max − min) / step − round(…)| ≤ 1e-6`. Decimals: as `checkBrewValues` (scaled remainder,
no rounding).

### 2.3 Brew values — `lib/core/equipment/brew_values.dart`
- `BrewValues` gains `double? grindClicks`, `int? grindRpm`.
- `only(fields)`: both kept iff `fields.contains(BrewField.grindSetting)` (they belong to the grind setting).
- `present`: `BrewField.grindSetting` when `grindSetting`, `grindClicks` or `grindRpm` is non-null.
- `checkBrewValues`: `grindClicks` finite, `minClicks..maxClicks`, ≤ 2 decimals; `grindRpm` `minRpm..maxRpm`.
  Not checked against any grinder scale (OF5). Error types as today.
- `RecipeValues.values` and `BrewRow.values` (`core/brew/brew_timing.dart`) carry the two columns.
- `grindValueText(AppLocalizations l10n, BrewValues v) → String?` in
  `brew_values_format.dart`: `[unitClicks(clicks), unitRpm(rpm), grindSetting]` non-null parts joined by ` · `
  (e.g. `24 clicks · 1200 rpm`); `brewFieldValueText` uses it for `BrewInput.text`, so the detail, the
  recipe list and `brewValuesSummary` (`… · Comandante 24 clicks`) need no other change.

### 2.4 Repositories
- `GrindersRepository` (`core/equipment/grinders_repository.dart`): `GrinderDraft` gains `clickMin`,
  `clickMax`, `clickStep`, `rpmMin`, `rpmMax` (all nullable, default null); `create`/`update` run
  `checkGrinderScales` and write them. A draft without scales clears them (the form always sends all).
- `RecipesRepository`, `BrewsRepository`: write `grindClicks`/`grindRpm` from `BrewValues` wherever they write
  `grindSetting` today (create/update; update keeps the B11 union rule).

### 2.5 Import, export, CSV
- `core/export/row_checks.dart`: `checkGrinder` = `requireName` + `checkGrinderScales(...)`. `checkRecipe` /
  `checkBrew` already call `checkBrewValues` → new checks apply on import.
- `exportTables`: no change (drift `toJson` carries the new columns; key order = column order).
- `core/export/brews_csv.dart`: columns `grindClicks` (numeric, up to 2 decimals) and `grindRpm` (numeric)
  right after `grindSetting`; ARB `csvColumn` gains `grindClicks{Clicks}` and `grindRpm{RPM}` (IT `Scatti`,
  `Giri/min`).

### 2.6 Price per kg — `lib/core/stock/stock_math.dart` (pure, existing file)
```dart
/// Price per kilogram of a bag, rounded to cents; null without price or weight.
double? pricePerKg(double? price, int? weightGrams);
/// Bag price for [perKg] and [weightGrams], rounded to cents; null without either.
double? priceFromPerKg(double? perKg, int? weightGrams);
```
Rounding = `(x * 100).round() / 100`. Nothing stored, nothing exported (OF8).

### 2.7 Timing segments — `lib/core/brew/brew_timing.dart`
```dart
/// What closes a [TimingSegment].
enum SegmentEnd { bloom, pour, end, now }

/// One interval of a brew's timeline: from the previous mark (or the start) to [endMs].
typedef TimingSegment = ({SegmentEnd kind, int pour, int startMs, int endMs}); // pour: 1-based, 0 otherwise

/// The segments of [t] in time order: bloom end, each pour (sorted, numbered in time order), then the tail to
/// the total (`end`) or, when [nowMs] is given (running timer, no total), to now (`now`). Tolerant: ignores
/// marks <= 0, >= the total (or > nowMs), duplicates and pours not after the bloom; never throws (forms pass
/// half-typed values). No total and no nowMs → no tail.
List<TimingSegment> timingSegments(BrewTiming t, {int? nowMs});
```
Split of a segment = `endMs − startMs`. The same function feeds the edit page (§4.6) and the timeline (§4.7).

### 2.8 Origin order — `lib/core/catalog/catalog_kind.dart` (data only)
`CatalogKind.origin`: `sortByLabel: false` and `builtInKeys` reordered as below (the existing
`sortCatalog` then lists built-ins in this order and custom origins after them A–Z). Ids, keys and ARB
strings do not change.

```dart
'BR', 'VN', 'CO', 'ID', 'ET', 'UG', 'IN', 'HN', 'PE', 'MX', 'GT', 'NI', //
'CN', 'TZ', 'CI', 'CR', 'CD', 'TH', 'KE', 'MG', 'PG', 'SV', 'VE', 'CM',
'LA', 'PH', 'YE', 'DO', 'BO', 'EC', 'RW', 'MW', 'TL', 'MM', 'ZM', 'AO',
'BI', 'JM', 'PA', 'CU', 'HT', 'US', 'TW', 'PR', 'ZW', 'NP', 'AU',
```
Add a comment above the list: `// By production, USDA FAS 2025/26 (July 2026), then FAOSTAT 2024 (spec f1 §2.8).`

**Sources** (retrieved 2026-11-30):
- **U** = USDA FAS, *Coffee: World Markets and Trade*, **July 2026**, table "Coffee Summary — Production",
  column **2025/26** (thousand 60-kg bags). <https://apps.fas.usda.gov/psdonline/circulars/coffee.pdf>.
  Latest complete-year estimate (2026/27 is a forecast). Covers 24 of our 47 origins.
- **F** = FAO, FAOSTAT "Production: Crops and livestock products", item 656 *Coffee, green*, **2024**, tonnes,
  via Our World in Data `coffee-bean-production` (updated 2026-11-23,
  <https://ourworldindata.org/grapher/coffee-bean-production>), converted to bags = t ÷ 0.06. Used only for the
  23 origins USDA does not list. Australia has no FAOSTAT figure → last.
- ICO's per-country series was not used: its latest per-country table could not be retrieved, and its country
  list lacks China, the US, Taiwan, Puerto Rico and Australia.

| # | Key | k bags | Src | # | Key | k bags | Src | # | Key | k bags | Src |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | BR | 63,000 | U | 17 | CD | 1,095 | F | 33 | TL | 159 | F |
| 2 | VN | 31,700 | U | 18 | TH | 900 | U | 34 | MM | 148 | F |
| 3 | CO | 12,500 | U | 19 | KE | 850 | U | 35 | ZM | 147 | F |
| 4 | ID | 12,370 | U | 20 | MG | 826 | F | 36 | AO | 126 | F |
| 5 | ET | 11,560 | U | 21 | PG | 800 | U | 37 | BI | 115 | F |
| 6 | UG | 7,095 | U | 22 | SV | 586 | U | 38 | JM | 109 | F |
| 7 | IN | 6,430 | U | 23 | VE | 500 | U | 39 | PA | 105 | F |
| 8 | HN | 5,530 | U | 24 | CM | 496 | F | 40 | CU | 100 | F |
| 9 | PE | 4,764 | U | 25 | LA | 475 | U | 41 | HT | 73 | F |
| 10 | MX | 4,080 | U | 26 | PH | 450 | U | 42 | US | 64 | F |
| 11 | GT | 3,155 | U | 27 | YE | 442 | F | 43 | TW | 16 | F |
| 12 | NI | 2,560 | U | 28 | DO | 414 | F | 44 | PR | 11 | F |
| 13 | CN | 1,900 | U | 29 | BO | 384 | F | 45 | ZW | 10 | F |
| 14 | TZ | 1,450 | U | 30 | EC | 350 | U | 46 | NP | 8 | F |
| 15 | CI | 1,300 | U | 31 | RW | 297 | F | 47 | AU | – | F |
| 16 | CR | 1,160 | U | 32 | MW | 187 | F | | | | |

## 3. Platform — timer cues (Sergio, S3; ADR-0034)
- `lib/core/platform/timer_cues.dart`:
  ```dart
  /// Which timer cue to play: edge = start/stop/resume, mark = end of bloom/pour.
  enum TimerCue { edge, mark }
  /// Timer vibration and sound over `coffee_diary/timer_cues` (ADR-0034); best effort.
  class TimerCues {
    const TimerCues({this.channel = defaultChannel});
    static const MethodChannel defaultChannel = MethodChannel('coffee_diary/timer_cues');
    Future<void> prepare();
    Future<void> play(TimerCue cue, {required bool vibrate, required bool sound}); // no call when both false
    Future<void> release();
  }
  final timerCuesProvider = Provider<TimerCues>((ref) => const TimerCues());
  ```
  `PlatformException` / `MissingPluginException` swallowed (as `KeepAwake`).
- `features/brew/ui/timer/timer_feedback.dart`: constructor takes `TimerCues`; per event: keep-awake first
  (unchanged), then one `play(edge|mark, vibrate: s.timerHaptics, sound: s.timerSound)`. No `HapticFeedback`
  or `SystemSound` import left in the file. `release()` releases keep-awake **and** cues. The brew form calls
  `cues.prepare()` in `initState`.
- Android `android/app/src/main/kotlin/io/github/speed224/coffeediary/TimerCuesChannel.kt`, registered and
  disposed in `MainActivity` like `OcrChannel`. iOS `ios/Runner/TimerCuesChannel.swift`, registered in
  `AppDelegate.didInitializeImplicitFlutterEngine` (add the file to the Runner target). Behaviour exactly as
  ADR-0034 (alarm-usage vibration 60/30 ms, notification-stream `SoundPool` only in `RINGER_MODE_NORMAL`;
  iOS prepared `UIImpactFeedbackGenerator` heavy/medium at intensity 1.0, `AudioServicesPlaySystemSound`).
- `tool/sounds/make_timer_sounds.dart` (pure Dart, `dart run tool/sounds/make_timer_sounds.dart`): writes the two
  WAVs (RIFF PCM 16-bit mono 22,050 Hz). Parameters (Dario approves by ear on the emulator): **edge** 880 Hz
  60 ms, 20 ms silence, 1,320 Hz 60 ms; **mark** 1,320 Hz 50 ms; 5 ms raised-cosine fade in/out; peak −6 dBFS.
  Deterministic (no randomness, integer sample math).
- Manifest `VIBRATE`, gradle `noCompress`, pubspec assets, allowlist line (§1).

## 4. UI

### 4.1 Navigation order — `lib/core/ui/handed.dart`, `lib/app/app_shell.dart` (Sergio, S2)
- `handed.dart`: `extension HandedLayout` gains
  `/// Branch indexes in physical left-to-right order: right-handed puts the first branch at the right edge.`
  `List<int> navOrder(int count)` — right: `count-1 … 0`; left and center: `0 … count-1`.
- `AppShell`: `order = handedness.navOrder(_destinations.length)`; destinations built in `order`;
  `selectedIndex: order.indexOf(shell.currentIndex)`; `onDestinationSelected: (v) => shell.goBranch(order[v],
  initialLocation: order[v] == shell.currentIndex)`. FAB lookup stays by branch index. The `NavigationBar` is
  wrapped in `Directionality(ltr)` with the labels in the ambient direction (physical order, as
  `HandedActionPair`). Router untouched.
- AC: right → visual order Settings, Stats, Stock, Diary; tapping the rightmost opens Diary; changing handedness
  in Settings reorders the bar live and keeps the current tab selected.

### 4.2 Kit changes (Dario, D1) — `lib/core/ui/`
- **`choice_sheet.dart`** (OF7): `showMultiChoiceSheet<T>` returns `Future<List<T>>` (non-null): the ticked
  options in `_items` order when the sheet closes **in any way** (barrier tap, swipe, Back). Implementation:
  the sheet writes its selection into a holder passed by `showMultiChoiceSheet` (no `PopScope` needed). Remove
  the Done `HandedActionArea`; the search field (or the list when not searchable) gets the bottom safe-area
  padding; `showDragHandle: true` for the multi sheet only. A created value is still selected. Single and pick
  sheets unchanged. Doc comment updated. Remove `commonDone` from both ARBs if unused afterwards.
- **`CatalogField`** (`core/catalog/catalog_field.dart`): calls `onChanged` only when the returned id **set**
  differs from `selectedIds` (no dirty flag, no rebuild on an unchanged close).
- **`step_slider_field.dart`** (new): `StepSliderField({required String label, required double? value,
  required GrindScale scale, required String Function(double) format, required ValueChanged<double?> onChanged,
  String? semanticsLabel})`. Layout: label left, value right (`format(value)` or `–`, tabular,
  `titleMedium`), then a row `[−] Slider [+]` (48 dp icon buttons, tooltips `commonDecrease`/`commonIncrease`)
  and a clear icon button next to the value when set (`commonClear`). Slider `divisions = scale.steps`
  (`null` when > 500 — the drag is continuous and snapped by `scale.snap`), every change `snap`ped and
  followed by `HapticFeedback.selectionClick()`. Null value: thumb at the middle in `outlineVariant`; the first
  drag/tap/± sets a value. − / + disabled at the ends. Semantics: slider with the formatted value, increase /
  decrease actions. Not a text field (no keyboard).
  *(It takes a `GrindScale` because that is its only use today; a generic numeric slider would be extracted on
  a second use.)*
- **`choice_sheet.dart`** also: optional `subtitleOf` on the shared private sheet (exposed on `showPickSheet`),
  a wrapping second line per tile; used by the backup-location choice (§4.9).
- **`duration_field.dart`**: `DurationField` gains `IconData? icon` (prefix) and `bool accent = false`: with
  accent the label, prefix icon and outline use `colorScheme.tertiary` / `AppColors.tertiaryOutline` (bloom).
  `helperText` exists already.
- **`name_form_page.dart`**: gains `List<Widget> children = const []` (shown between name and notes) and
  `FormPageController? controller` (passed to `FormPage`, for chip fields that call `markDirty`).

### 4.3 Grinder form and list (Sergio, S2) — `features/equipment/ui/`
- `grinder_form_screen.dart` → `ConsumerStatefulWidget` over `NameFormPage(children: …)`:
  `SectionHeader(grinderClicksTitle)` · `Row(NumberField min clicks, NumberField max clicks)` (decimals 2,
  0–999) · `ChipsField<double>` single choice over `clickSteps` (label `grinderClickStep`, labels via
  `NumberFormat('0.##', locale)`, default 1, `markDirty` on change) · `SectionHeader(grinderRpmTitle)` with
  helper `grinderRpmHint` · `Row(NumberField min RPM, NumberField max RPM)` (whole, 10–5000).
  Field validators map `checkGrinderScales` failures to messages: both-or-neither on the second field
  (`grinderRangeBoth`), max ≤ min (`grinderRangeOrder`), not whole steps (`grinderRangeSteps(step)`),
  > 2,000 steps (`grinderRangeTooMany`), RPM not multiple of 10 (`grinderRpmMultiple`).
- `grinders_screen.dart`: row subtitle = `grinderScaleSummary` (`0–40 clicks · 600–1,200 rpm`) when a scale
  exists, else the first notes line (today's subtitle).
- AC: a grinder with only notes saves as today; partial click input never saves; edit shows stored values;
  360×640 with keyboard open: Save reachable and every field scrollable into view.

### 4.4 Brew and recipe grind controls (Sergio, S2) — `lib/core/equipment/`
- `BrewValuesController` gains `double? grindClicks`, `int? grindRpm` (setters notify), `load`/`toValues`
  include them, and remembers the **loaded** values (constructor `initial` and every `load`). Setting
  `grinderId` to a different id clears `grindClicks`, `grindRpm` and their loaded memory.
- `grind_setting_fields.dart` (new, `ConsumerWidget`): what `BrewValuesFields._field` returns for
  `BrewInput.text` (the one control `switch` stays in `BrewValuesFields`). Resolves the chosen grinder from
  `grindersProvider` and shows, in this order, via the pure
  `({bool text, bool clicks, bool rpm}) grindControls(Grinder? g, BrewValues loaded)`:
  - clicks — `g.clickScale != null || loaded.grindClicks != null`: `StepSliderField` over
    `clickScale.including(value)`; without a scale, a `NumberField` (2 decimals, 0–999);
  - RPM — `g.rpmScale != null || loaded.grindRpm != null`: same pattern (`NumberField` whole, 10–5000);
  - text — `g?.clickScale == null || loaded.grindSetting != null`: today's `TextFormField`.
- Recipe form and brew form get this for free (both use `BrewValuesFields`).
- AC: V60 + grinder 0–40 step 0.5 → clicks slider, no text field; same grinder plus RPM → two sliders; grinder
  without scales → text only; edit of a brew stored with text and later given a click scale → both text and
  slider; recipe with clicks prefills the slider; switching grinder clears clicks; save stores the numbers.

### 4.5 Bag price fields (Sergio, S2) — `features/stock/ui/widgets/lot_fields.dart`
- `LotFieldsController` gains `pricePerKg` (`TextEditingController`) and a private anchor (`price` on load).
  Listeners: a user change of price → anchor price, per-kg text = `pricePerKg(...)`; of per kg → anchor per kg,
  price text = `priceFromPerKg(...)` (blank when no weight); of weight → recompute the non-anchor field.
  Programmatic writes are guarded (no feedback loop) and never rewrite the field being edited. Formatting
  `NumberFormat('0.00', locale)` (the existing `_priceText`). `toDraft()` unchanged (reads price).
- `LotFields`: `Row(Expanded(NumberField price), Expanded(NumberField pricePerKg, label fieldPricePerKg))`,
  both decimals 2, min 0; price keeps max 1,000,000 (an over-limit per kg shows as the price error).
- AC (EN and IT): 250 g + price `7,5` → per kg `30,00`; per kg `40` → price `10,00`; per kg first, weight
  later → price appears; anchor price + weight 250 → 500 halves per kg; anchor per kg + weight change keeps per
  kg; blank price blanks per kg; reopening shows both; nothing new in `data.json`.

### 4.6 Edit times page (Sergio, S2) — `features/brew/ui/brew_times_page.dart`
- Order: bloom (`DurationField(icon: Icons.local_florist_outlined, accent: true)`), pours (with remove), Add pour,
  **Total**, Clear times.
- Splits: a `ListenableBuilder` over the controllers computes `timingSegments(_timing())` (lenient) and sets each
  field's `helperText`: bloom and pour rows `brewSplit(+m:ss)` (row matched by its value), Total
  `brewSplitAfterLast(+m:ss)` when a mark exists. Invalid rows show their error instead.
- `_checkMark` no longer returns `validationTotalNeeded` (Total alone reports it via `_checkTotal`).
- AC: marks 0:35 / 1:05 / 1:40, total 2:20 → helpers `+0:35`, `+0:30`, `+0:35`, Total `+0:40 after the last
  mark`; a pour typed out of order gets its time-order split; save output unchanged (sorted, checked).

### 4.7 Timer bar timeline (Dario layout, Sergio wiring) — `features/brew/ui/widgets/`
- `brew_timeline.dart` (new): `BrewTimeline({required List<TimingSegment> segments, required bool bloomOpen,
  bool captionVisible = true, double stripHeight = 6})`. Strip: a `CustomPaint` row, widths proportional to the
  segment durations, 2 dp gaps, min 3 dp per segment, stadium ends; colors: bloom (and the open segment while
  `bloomOpen`) `tertiary`, pours alternating two brown roles (Dario: e.g. `secondary` / `outline`), tail
  (`end`/`now`) `outlineVariant`. Caption: last two closed segments + the tail, labels `brewBloomAt`,
  `brewPourAt(n, …)`, `brewSplitEnd`, `brewSplitNow` with `+m:ss`, joined ` · `, `bodyMedium` tabular, one line in a
  `FittedBox(scaleDown)`; colors as today's caption. Semantics: one label with every mark and split.
- `brew_timer_bar.dart`: `_caption` keeps "Tap to enter times" (idle, no marks) and the phase label (running, no
  mark yet); otherwise the display column shows `BrewTimeline(segments: …, bloomOpen: running && nextAction ==
  endBloom)`. Segments: stopped → `timingSegments(timer.toTiming())`; running → `timingSegments(BrewTiming(
  bloomEndMs: timer.bloomEnd?.inMilliseconds, pourMs: [for (p in timer.pours) p.inMilliseconds]), nowMs:
  elapsed)` (`toTiming()` throws while running). Recomputed only when the shown second changes (existing ticker). Compact bar: the strip only
  (3 dp, `captionVisible: false`) positioned in the top padding of the frame; height stays 72 dp.
- AC (360×640, EN and IT, 3 handedness, 30 pours, elapsed ≥ 1 h, text scale 1.0 and 1.3): no overflow; full bar
  ≤ 200 dp tall; compact bar 72 dp; the caption never has more than three parts.

### 4.8 Settings subtitles (Sergio wiring, Dario strings)
`SettingTile` subtitles: timer vibration `settingsTimerHapticsHint` ("Works even with touch feedback off"),
timer sound `settingsTimerSoundHint` ("Silent in silent or vibrate mode; uses the notification volume").

### 4.9 Backup location (OF13, ADR-0036) — Sergio S4, strings Dario
Platform (`coffee_diary/files`, ADR-0019 channel extended):
- `lib/core/platform/file_transfer.dart`: `enum BackupTarget { drive, folder }`;
  `Future<Set<BackupTarget>> backupTargets()` (method `backupTargets` → list of names; missing plugin → `{folder}`);
  `chooseBackupLocation({required String fileName, required String folderName, BackupTarget target =
  BackupTarget.folder})` (args `fileName`, `folderName`, `target`). `BackupLocation`, `writeBackup`,
  `releaseBackupLocation` keep their signatures. `lib/core/backup/backup_state.dart` (or `backup_service.dart`):
  `const backupFolderName = 'Coffee Diary';` (brand, not translated). `BackupService.chooseLocation(target)`.
  `FakeFileTransfer`: scripted `targets`, records the `target` and `folderName` passed.
- Android `FilesChannel.kt`:
  - `backupTargets`: `drive` when `resolveContentProvider(DRIVE_AUTHORITY, 0) != null`, always `folder`.
  - `chooseBackupLocation` `target: drive` → today's `ACTION_CREATE_DOCUMENT` plus `EXTRA_INITIAL_URI` = the
    current backup ref when its authority is Drive's; first pick: see spike below.
  - `target: folder` → `ACTION_OPEN_DOCUMENT_TREE` with read/write/persistable flags. On result: take the
    persistable grant; `dir` = the picked document if its display name equals `folderName`, else a child
    directory named `folderName` (query `buildChildDocumentsUriUsingTree`) or a new one
    (`createDocument(…, Document.MIME_TYPE_DIR, folderName)`); then find/create `fileName` (`application/zip`)
    in `dir`. Reply `ref` = the **tree URI**, `label` = `"<provider> · <picked folder> › Coffee Diary"`.
    `createDocument` returning null or throwing → error `notPersistable` (Dart: `BackupLocationRejected`).
  - `writeBackup`: `DocumentsContract.isTreeUri(ref)` → check the persisted tree grant, resolve (or re-create)
    folder and file as above, then `writeTo` the file; grant lost → `unavailable`. Document refs: as today.
  - `release` releases the tree grant for tree refs.
  - **Spike (first step of S4, result recorded in the PR):** on an emulator with Drive signed in, read the Drive
    roots (`adb shell content query --uri content://com.google.android.apps.docs.storage/root`) and check
    whether `ACTION_CREATE_DOCUMENT` with `EXTRA_INITIAL_URI = DocumentsContract.buildRootUri(authority,
    rootId)` opens Drive. If it does and the root id is stable (not per account), use it for the first Drive
    pick; otherwise send no initial URI (the sheet text tells the user to pick Drive). Also confirm Drive is
    still absent from `ACTION_OPEN_DOCUMENT_TREE` on Android 16 (A142 at owner verification).
- iOS `FilesChannel.swift`: `backupTargets` → `["folder"]`. After the folder pick (bookmark on the picked
  folder, as today), and on every `writeBackup`: `dest` = picked folder if `lastPathComponent == folderName`,
  else `picked/folderName` created with `FileManager.createDirectory(withIntermediateDirectories: true)` inside
  the security scope and a coordinated write; then the existing temp + `replaceItemAt` into `dest`. Label
  `"<picked> › Coffee Diary"`.
UI (`features/settings/ui/data_screen.dart`, `_chooseLocation`):
- `targets = await transfer.backupTargets()`. More than one → `showPickSheet<BackupTarget>` titled
  `backupLocationChoose` with `iconOf` (Drive: `Icons.add_to_drive`, folder: `Icons.folder_outlined`) and the new
  optional `subtitleOf` (Dario adds it to the shared private sheet; no other sheet changes): Drive
  `backupTargetDriveHint` ("One backup file. To keep it in a folder, tap New folder, name it Coffee Diary and
  save inside."), folder `backupTargetFolderHint` ("Creates a Coffee Diary folder in the folder you pick, e.g.
  Documents."). One target (iOS) → the picker opens directly; the location row subtitle (before any choice) is
  `backupLocationHintIos` ("Pick a folder, e.g. iCloud Drive. A Coffee Diary folder is created inside.").
- After choosing, the row subtitle is the location label; the rest of the page is unchanged.
AC: Android with Drive → sheet with 2 options, without Drive → folder picker directly (no sheet); folder mode
creates "Coffee Diary" + `coffee-diary-backup.zip` on internal storage; picking a folder already named "Coffee
Diary" does not nest; deleting the backup file then "Back up now" recreates it (tree mode); a pre-F1 Drive
document ref keeps backing up; `aapt2 dump permissions` unchanged (no `INTERNET`, nothing new from `<queries>`).

## 5. Strings (Dario, EN template + IT)
`grinderClicksTitle` (Clicks / Scatti), `grinderClickMin`, `grinderClickMax`, `grinderClickStep` (Step / Passo),
`grinderRpmTitle` (Speed (RPM) / Velocità (giri/min)), `grinderRpmMin`, `grinderRpmMax`, `grinderRpmHint`
(For electric grinders with variable speed), `grinderRangeBoth`, `grinderRangeOrder`, `grinderRangeSteps(step)`,
`grinderRangeTooMany`, `grinderRpmMultiple`, `grinderScaleSummary` (or two parts `grinderClickRange(min,max)` /
`grinderRpmRange(min,max)` joined ` · `), `unitClicks(num)` (plural: 1 click / 24 clicks / 24.5 clicks; IT
1 scatto / 24 scatti / 24,5 scatti), `unitRpm(int)` (1200 rpm / 1200 giri/min), `fieldPricePerKg` (Price per
kg / Prezzo al kg), `brewSplit(time)` (+{time}), `brewSplitAfterLast(time)` (+{time} after the last mark),
`brewSplitEnd(time)` (End +{time} / Fine +{time}), `brewSplitNow(time)` (+{time}), `commonDecrease`,
`commonIncrease`, `commonClear` (if missing), `settingsTimerHapticsHint`, `settingsTimerSoundHint`,
`csvColumn` cases `grindClicks`, `grindRpm`, `backupLocationChoose` (Where should backups go?),
`backupTargetDrive` (Google Drive), `backupTargetFolder` (Folder on this phone or another app),
`backupTargetDriveHint`, `backupTargetFolderHint`, `backupLocationHintIos` (§4.9; IT: "Dove salvare i backup?",
"Google Drive", "Cartella sul telefono o in un’altra app", …; "Coffee Diary" is never translated). Numbers through `intl` in the app language.

## 6. Tasks (order: S1 → D1 ∥ S3 ∥ S4 ∥ T1 → S2 → T2 → Rita, one round)
- **S1 Sergio — data.** §2.1–2.8. AC: T1 green; `make-migrations` clean; `flutter analyze` 0; round trip v8
  byte-identical; no Flutter UI import in the new pure files.
- **D1 Dario — kit + strings + timeline layout.** §4.2, §4.7 `BrewTimeline` visuals, §5, sound parameters
  sign-off (§3). AC: kit tests below green in light and dark; no hex outside `theme.dart`; EN + IT complete.
- **S3 Sergio — timer cues.** §3 + §1 (manifest, gradle, assets, allowlist). AC: `TimerCues` tests green;
  `flutter build apk --debug` and `flutter build ios --simulator --no-codesign` succeed; `aapt2 dump
  permissions` lists `VIBRATE` and no `INTERNET` in release; `unzip -v` shows both WAVs **Stored**; the
  emulator plays both sounds with touch sounds off.
- **S4 Sergio — backup location (OF13).** §4.9: spike first, then Dart API, Android, iOS, data page wiring.
  AC: the §4.9 ACs on the Android emulator (Drive signed in + internal storage) and the iOS simulator (On My
  iPhone); `file_transfer_test` green; native builds succeed.
- **S2 Sergio — screens.** §4.1, §4.3–4.8. AC: the §4 ACs; files ≲ 300 lines (split `lot_fields.dart` if
  needed); no new `switch` on grinders/methods in UI.
- **T1 Tommaso — data/platform tests** (after S1/S3), **T2 — widget tests** (after S2): §7.
- **Rita** — one review round (AGENTS.md): blocking only for severe findings; minor ones are fixed and covered by
  Tommaso's tests without a second round. Focus: B11 no-drop with sliders, multi-sheet dismiss paths, price
  anchor loops, ADR-0034 native lifetimes (release after dispose), handed nav mapping.
- **Carlo** — CHANGELOG `F1` entry, ROADMAP, memory hygiene.

## 7. Tests (Tommaso; run only the touched area while working, the full suite once before review)
Unit (`test/core/…`):
- `equipment/grind_scale_test`: `steps`, `snap` (0.25 grid, clamps), `including`; `checkGrinderScales` every
  error (partial clicks, partial RPM, step 0.3, max == min, 0–40.3 step 0.5, 0.1 over 0–999, RPM 605,
  decimals 0.125), valid sets incl. all-null.
- `equipment/brew_values_test`: `only` keeps/drops clicks+rpm with `grindSetting`; `present`; `checkBrewValues`
  ranges/decimals for clicks and RPM; `grindValueText` EN/IT (`24,5 scatti · 1200 giri/min`).
- `equipment/grind_controls_test`: the truth table of `grindControls` (no grinder, clicks only, RPM only, both,
  loaded text with scale, loaded clicks without scale).
- `stock/stock_math_test`: `pricePerKg`/`priceFromPerKg` (null cases, rounding 33.33 × 300 g → 10.00, 1 g bag).
- `brew/timing_segments_test`: bloom + pours + total; running with `nowMs`; pours unsorted; marks ≥ total,
  duplicates, ≤ 0 ignored; empty timing → `[]`; never throws on random input (property loop).
- `catalog/catalog_labels_test`: origins sort = the §2.8 order, then customs A–Z; `builtInKeys` still 47 unique.
- `db`: generated migration test v1..v7 → v8; data test v7 → v8 keeps rows, new columns null.
- `export`: `exportSteps` keys `1..7`; `v7.json` fixture imports (new fields null); round trip with a grinder
  with scales and a brew/recipe with clicks + RPM byte-identical; import refuses a grinder with
  `clickMin` only, a step 0.3, a brew with `grindClicks: 1000` / `grindRpm: 5` (`invalidData`); CSV columns
  and values.
- `platform/file_transfer_test`: `backupTargets` parsing (unknown names ignored, missing plugin → `{folder}`);
  `chooseBackupLocation` sends `fileName`, `folderName`, `target`; `notPersistable` → `BackupLocationRejected`.
- `backup/backup_service_test`: `chooseLocation(target)` forwards the target and `backupFolderName`; a tree-style
  ref behaves like any ref (opaque).
- `platform/timer_cues_test`: method names/arguments over a mocked channel; missing plugin swallowed.
- `brew/timer/timer_feedback_test` (rewritten): `FakeTimerCues` (in `test/helpers/`, added to `testOverrides`)
  records `(cue, vibrate, sound)`; edge for started/stopped/resumed, mark for bloom/pour; no call with both
  settings off; keep-awake call precedes the cue; `release` releases both.
- `tool/timer_sounds_test`: generator output == committed bytes; RIFF header (PCM, 1 ch, 22,050 Hz, 16 bit);
  durations 140 ms / 50 ms ± 1 sample; peak ≤ −6 dBFS.
Widget (`usePhoneView` 360×640 unless noted; EN and IT where text is checked):
- `app/app_shell_test`: order per handedness (left, center, right) by the x of each destination; tap mapping;
  live reorder on handedness change keeps the selected branch.
- `core/ui/choice_sheet_test`: multi — barrier tap, drag down and Back each return the ticks; no Done; search
  field bottom ≥ list bottom; with a 300 dp keyboard the search field is above it; created value selected
  and returned on dismiss. `CatalogField`: unchanged close → `onChanged` not called. Rating screen: tick a
  flavor, tap outside → chip shown, discard guard active.
- `core/ui/step_slider_field_test`: null shows `–`; first drag sets a snapped value; ± one step and disabled
  at ends; clear → null; semantics value/increase/decrease; light + dark.
- `core/ui/duration_field_test`: `accent` paints label/icon in `tertiary`.
- `features/equipment/grinder_form_test`: validators per error, save with/without scales, edit loads values,
  keyboard open (viewInsets 300) Save reachable; list subtitle summary.
- `features/brew/brew_grind_test`: §4.4 AC list; B11 edit case; recipe prefill; values persisted.
- `features/stock/lot_price_test`: §4.5 AC list (EN `.`, IT `,`), coffee form first-bag fields too.
- `features/brew/brew_times_page_test`: order (bloom, pours, total), helpers, tint, out-of-order pour,
  total-needed only on Total, keyboard open.
- `features/brew/ui/brew_timer_bar_test` + `_compact_test`: the §4.7 AC matrix (no `takeException`, heights,
  ≤ 3 caption parts, strip segment count and bloom color); running caption updates each second.
- `features/settings/data_screen_test` (backup): two targets → sheet with icons, titles and hints, choosing
  each calls the fake with that target; one target → no sheet, iOS hint subtitle; cancel in the sheet → no call;
  EN + IT; 360×640.
- Integration (`integration_test/`, headless): happy path extended — grinder with click range → brew with the
  slider → detail shows `… clicks` → export/import keeps it.

## 8. Phone-size and keyboard-open checks (tests above + coordinator emulator check)
| Screen | 360×640 | Keyboard open (300 dp) |
|---|---|---|
| Grinder form (all fields, errors shown) | no overflow, every field reachable | Save above keyboard, fields scroll into view |
| Brew form with clicks + RPM sliders | sliders full width, ± 48 dp | compact bar 72 dp with strip, Save/timer reachable |
| Recipe form with sliders | as brew form | Save reachable |
| Lot form / coffee form first bag (price row) | both price fields readable in IT | Save reachable |
| Edit times (bloom + 30 pours + total) | no overflow, helpers visible | Total field reachable, Save above keyboard |
| Multi-choice sheet (flavors, searchable) | search at bottom, no Done | search field above the keyboard |
| Timer bar (full / compact) | ≤ 200 dp / 72 dp, 30 pours, h:mm:ss | compact only |
| Shell, right-handed | Diary at the right edge, FAB right | — |
| Backup location sheet (2 targets, IT hints) | hints wrap, no overflow | — |

## 9. Definition of done
- CI green; `flutter analyze` 0; `dart format` clean; drift step passes with v8; no new package.
- Round trip byte-identical (v8); `exportSteps` keys `1..7`; fixture `v7.json`.
- Release APK: `VIBRATE` present, `INTERNET` absent, WAVs stored; size grows < 50 KB.
- §11 doc updates applied on the branch; CHANGELOG/ROADMAP updated.
- **Coordinator device check** before merge (Android emulator + iOS simulator): every §8 row; both sounds play
  with system touch sounds off; sound muted in silent mode; handedness switch reorders the bar.
- **Owner verification** (§10) on his phone before merge (owner rule: the owner tests before merge).

## 10. Owner verification (short list, on the A142)
1. Settings → Right-handed: tabs read Settings · Stats · Stock · Diary; Left/Center: Diary first.
2. Grinder with clicks 0–40 step 0.5 and RPM 600–1,200: the brew form shows two sliders; ± moves one step.
3. A grinder without settings still shows the free-text grind field.
4. Origin picker starts Brazil, Vietnam, Colombia, Indonesia, Ethiopia…; your own origins at the end.
5. Varieties/flavors: tick, tap outside → kept. Same in the rating flavors.
6. Bag 250 g, price 7.50 → 30.00 per kg; type 40 per kg → price 10.00; change weight → the field you typed
   last stays.
7. Edit times: bloom green at the top, splits under each mark, Total at the bottom with "after the last mark".
8. Brew with 6+ pours: the time area shows a bar and one short line, nothing cut off; also with the keyboard
   open.
9. With touch sounds **off**: Start/Stop give a two-tone sound and a strong buzz, bloom/pour a tick and a short
   buzz. In vibrate mode: buzz, no sound. Turn each timer setting off → that cue stops.
10. Settings → Backup & export → Backup location: the sheet offers **Google Drive** and **Folder**. Drive:
    create "Coffee Diary" with New folder in the picker, save; make a change, wait 2 min, check the file in
    Drive. Folder: pick Documents → a "Coffee Diary" folder with the backup appears (Files app); delete the
    file, "Back up now" → it is back. Confirm Drive is not offered inside the Folder picker on Android 16.
11. Decisions OF1–OF13 to confirm or change (center-handed nav order, step set, RPM multiples of 10, sound
    stream = notification, per-kg anchor rule).

## 11. Doc updates to apply (on the F1 branch)
- **ARCHITECTURE.md**: schema **8**; `grinders` row + `clickMin/clickMax/clickStep/rpmMin/rpmMax` (ADR-0035);
  `brews`/`recipes` rows + `grindClicks`, `grindRpm`; rules: "grind clicks/RPM belong to the `grindSetting`
  field; checked with fixed limits, never against the grinder's current scale"; "price per kg is derived, never
  stored"; stack: "Timer vibration and sound: own channel `coffee_diary/timer_cues` + generated WAVs
  (ADR-0034)" replacing the `HapticFeedback`/`SystemSound.click` sentence; layout `core/platform/` gains
  `timer_cues.dart`, `tool/sounds/`, `assets/sounds/`; export example `schemaVersion: 8` and "F1 adds grinder
  scales and brews/recipes `grindClicks`, `grindRpm` (`exportSteps[7]` identity)"; CSV columns.
- **ADR-0019 / ADR-0021**: status lines "Backup location part superseded by ADR-0036 (F1)". **ARCHITECTURE.md**
  also: export-format paragraph "automatic backup … at a user-chosen location" → "in a "Coffee Diary" folder
  (Android folder/iOS) or as one file on Google Drive (ADR-0036)"; offline policy: "no Drive API, no account".
- **ADR-0014**: status line "Haptics and sound superseded by ADR-0034 (F1); keep-awake still accepted".
- **DESIGN.md** (Dario): bottom navigation order by handedness (OF1); multi-choice sheet without Done, dismiss
  applies, drag handle; `StepSliderField`; `DurationField` `icon`/`accent`; timer bar timeline strip + caption
  rules and compact strip; edit-times order and tint; price row; timer cues are not the system click.
- **TESTING.md** (Tommaso): `FakeTimerCues` in `testOverrides`; only `timer_cues_test` talks to the channel;
  generated-asset byte test.
- **PRODUCT.md** E10 (owner approval): "Backup location: Android — Google Drive (one file) or a folder, where a
  'Coffee Diary' folder is created; iOS — a folder, 'Coffee Diary' created inside (OF13)". **m6-export.md** E10 and
  the backup-location section: one-line "changed in F1 (ADR-0036)" notes.
- **PRODUCT.md** (owner approval): F1 settings line "sound = the system click (ADR-0014)" → "own timer sounds,
  silent in silent mode (ADR-0034)"; F2 price per kg; F3 grinder clicks/RPM; F4 sliders and timeline; OF1–OF13.
- **m11-release.md** task S4 / `android_permissions.txt`: add `VIBRATE` (if M11 is not merged yet); §9 checklist:
  the §10 items above.
- **m4-brew.md** B12 and §3.2 (feedback), §3.4 (edit times), §4.3 (timer bar); **m3-equipment.md** grinder
  fields: one-line "changed in F1 (spec f1)" notes.
- **ROADMAP.md / CHANGELOG.md** (Carlo).
