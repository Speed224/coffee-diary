# R24 — Ready-made grinders: a taste step that fits, and the number on the dial (spec)

Owner: **Arturo** · Owner decisions 2026-12-25 (`docs/OWNER_DECISIONS.md` → "Ready-made grinders", binding) ·
**ADR-0063** · Database and export **v24** · `grinders` sync target schema **3** · No new dependency, no native change.

Goal: a suggestion on a ready-made grinder moves enough clicks to taste, and "88 clicks" also says "0.8.8" when the
grinder's dial is documented. Also: a switch for grinders whose higher numbers are finer (§9). Not in scope: micron fields or texts, notation for grinders the
user adds, converting settings between grinders.

## 1. Decisions (prefix GR)

| # | Decision | Source |
|---|---|---|
| GR1 | Ready-made grinders come from "Sync online" | Owner |
| GR2 | Users see and type clicks only; microns are internal, never shown or asked | Owner |
| GR3 | Dial text only for ready-made grinders with a documented notation; plain clicks elsewhere | CD ("vedi tu") |
| GR4 | Taste step = clicks nearest to 45 µm, at least 1; no microns → today's rule (DI11) | CD |
| GR5 | Editing a grinder keeps the three values; a changed click step or a removed click range clears them. Changing only min, max, name, notes, burrs or RPM keeps them | CD (ADR-0063 §3) |

## 2. Data

`lib/core/db/tables/grinders_table.dart`, after `burrSizeMm`: `RealColumn clickMicrons`, `IntColumn clicksPerNumber`,
`IntColumn clicksPerTurn`, all nullable. `from23To24` = three `addColumn`; `exportSteps[23]` = `_same`.

In `lib/core/equipment/grind_scale.dart` (pure rules; null arguments always pass):

```dart
/// Throws ArgumentError / RangeError. Called by `checkGrinder` (import and sync).
void checkGrinderCalibration({
  double? clickStep, double? clickMicrons, int? clicksPerNumber, int? clicksPerTurn,
});

typedef DialNotation = ({int clicksPerNumber, int? clicksPerTurn});

/// `0.6.0`, `6.5`, or null (no clicks, no notation, or not a whole click).
String? dialText(num? clicks, DialNotation? notation);

// extension GrinderScales on Grinder: DialNotation? get dialNotation
```

Rules:
- any of the three set → `clickStep` set;
- `clickMicrons` finite, 1–200;
- `clicksPerNumber` 2–10 (so the last part is one digit) and `clickStep == 1`;
- `clicksPerTurn` needs `clicksPerNumber`, is a whole multiple of it, at least twice it, at most 999.

`GrindersRepository.update` reads the stored row in the same transaction: `clickStep` equal to the draft's → the three
columns are left out of the companion; different (including null) → written null. The draft gains no field, so the
repository cannot produce an invalid set and does not call the check. `create` leaves them null.

**Sync:** target `grinders`: `schemaVersion: 3`, three more `fields`. Schema 1 and 2 datasets are still read.

**Dataset** (`data/grinders.json` and its manifest line: `schemaVersion` 3, `version` stays 1, never published):

| id | clickMicrons | clicksPerNumber | clicksPerTurn | Taste step today → new |
|---|---|---|---|---|
| `1zpresso-j-ultra` | 8 | 10 | 100 | 2 → **6** (48 µm) |
| `1zpresso-k-ultra` | 20 | 10 | – | 2 → **2** (40 µm) |
| `aeropress-manual-grinder` | – | – | – | 2 → **2** (old rule, 61 positions) |
| `kingrinder-k6` | 16 | – | – | 2 → **3** (48 µm) |
| `millab-m01` | 12.5 | – | – | 2 → **4** (50 µm) |
| `timemore-c3-esp-pro` | 23.3 | 3 | 30 | 2 → **2** (46.6 µm) |
| `timemore-c5-esp-pro` | 15 | 5 | 50 | 2 → **3** (45 µm) |
| `timemore-c5-pro` | 31 | – | – | 2 → **1** (31 µm) |
| `timemore-s5-pro` | 15 | – | – | 2 → **3** (45 µm) |

Leave out null keys. The C3 ESP Pro notation comes from a guide and a test site, not from the manufacturer.

## 3. Suggestions (`lib/core/brew/dial_in.dart`, `dial_in_config.dart`)

- Config: `const double tasteTravelMicrons = 45;`.
- `GrinderScale` gains `double? clickMicrons` and `DialNotation? notation`, filled by `scaleOf`.
- `tasteStep`: with `clickMicrons`, `step × max(1, (tasteTravelMicrons / clickMicrons).round())`; else unchanged.

Checked against the rest of the engine:
- **Slope rules: no change.** They count in taste steps, so on a J-Ultra the trials must span 12 clicks and one step
  (6 clicks) must move the time by 5 s. `maxGrindSteps` 2 = at most 12 clicks.
- **`bigStep`: no change** (`k == 2`): "Grind finer · 12 clicks finer on …".
- **"1–2 clicks" is wrong in one case:** scale known, but the newest brew has no dial value. Then set `clicks` to
  `(tasteStep / step).round()` and keep `from`/`to` null, for every grinder with a scale: "6 clicks finer on 1Zpresso
  J-Ultra", no dial line. "1–2 clicks" stays only when the grinder has no click range.
- **Slope note is wrong on fine clicks:** "each click changes the time by about 1 s" is mostly rounding error. Say it
  for the suggested move, from fields that exist: `clicks` and `secondsPerClick × clicks`. No note when `clicks` is
  null or 0. This applies to every grinder.

`suggestNoteSlope` becomes `(int clicks, String seconds)`:
- EN `{clicks, plural, one{From your brews: 1 click changes the time by about {seconds} s.} other{From your brews: {clicks} clicks change the time by about {seconds} s.}}`
- IT `{clicks, plural, one{Dalle tue estrazioni: 1 scatto cambia il tempo di circa {seconds} s.} other{Dalle tue estrazioni: {clicks} scatti cambiano il tempo di circa {seconds} s.}}`

## 4. Dial text

`n` = clicks as a whole number, `N` = clicksPerNumber, `T` = clicksPerTurn:
- with `T`: `turn.number.click` = `n ~/ T` `.` `(n % T) ~/ N` `.` `n % N`;
- without `T`: `number.click` = `n ~/ N` `.` `n % N`.

| Grinder | clicks → text |
|---|---|
| C5 ESP Pro (5, 50) | 30 → `0.6.0` · 27 → `0.5.2` · 49 → `0.9.4` · 50 → `1.0.0` |
| J-Ultra (10, 100) | 88 → `0.8.8` · 430 → `4.3.0` |
| C3 ESP Pro (3, 30) | 41 → `1.3.2` |
| K-Ultra (10, –) | 65 → `6.5` · 123 → `12.3` · 0 → `0.0` |
| any | 24.5 → null · null → null · no notation → null |

**No decimal confusion:** built from integers with a dot in every language, never through `NumberFormat`; always in
parentheses right after the clicks, never alone; never parsed, never written to the free-text setting.

`lib/core/equipment/brew_values_format.dart`: `String withDialText(String text, num clicks, DialNotation? notation)`
returns `text` or `text (0.6.0)`; the only place that adds the parentheses (no ARB string, like the ` · ` joins).
`grindValueText` gains `{Grinder? grinder}`. In `brewValuesSummary`, `brewValuesParts` and `brewFieldValueText` the
parameter `String? grinderLabel` is **replaced** by `Grinder? grinder` (name and notation from one argument).

| Place | Change |
|---|---|
| Clicks slider, brew and recipe form (`grind_setting_fields.dart`) | value "30 scatti (0.6.0)", also read by the screen reader |
| Brew detail, grind tile | pass `e.grinder` |
| Compare two brews | each side its own grinder |
| Suggestions, trial list | pass `e.grinder` |
| Suggestions, dial line | "da 30 (0.6.0) a 27 (0.5.2)", also at the scale end; notation from the `scale` argument, unused today |
| Grind hint chips | grinder of a diary entry with that `grinderId`, passed by `brewGrindHintsField` |
| Recipes list; share card of a brew | pass the grinder |

Plain clicks everywhere else: CSV, grinder range summary ("0–450 clicks"), suggestion headline ("3 clicks" is a
movement, not a position), slope note, number field shown when the grinder has no click range.

## 5. Files (Sergio)

Data: `lib/core/db/tables/grinders_table.dart`, `lib/core/db/app_database.dart` (+ generated `.g.dart`,
`.steps.dart`, `drift_schemas/app_database/drift_schema_v24.json`, `test/drift/app_database/generated/`),
`lib/core/export/export_migrations.dart`, `lib/core/export/row_checks.dart` (`checkGrinder`),
`lib/core/sync/sync_targets.dart`, `lib/core/equipment/grind_scale.dart`, `lib/core/equipment/grinders_repository.dart`,
`data/grinders.json`, `data/manifest.json`, `data/README.md` (schema 3 fields; "lower number = finer").

Engine and text: `lib/core/brew/dial_in.dart`, `lib/core/brew/dial_in_config.dart`,
`lib/core/equipment/brew_values_format.dart`, `lib/core/equipment/grind_setting_fields.dart`,
`lib/features/brew/ui/suggestions/suggestion_text.dart`, `lib/features/brew/ui/suggestions/trial_list.dart`,
`lib/features/brew/ui/brew_detail_screen.dart`, `lib/features/brew/data/brew_compare.dart`,
`lib/features/brew/ui/widgets/brew_grind_hints_field.dart`, `lib/features/brew/ui/widgets/grind_hint_chips.dart`,
`lib/features/equipment/ui/recipes_screen.dart`, `lib/features/share/data/share_card_mapper.dart`,
`lib/core/l10n/app_en.arb`, `lib/core/l10n/app_it.arb` (+ generated).

Not touched: `grinder_form_screen.dart`, `grinder_labels.dart`, `brews_csv.dart`, `suggestion_card.dart`.

## 6. Tests (Tommaso, lean)

1. `test/core/equipment/grind_scale_test.dart`: `dialText` table of §4; `checkGrinderCalibration`, one accepted full
   set and one rejection per rule.
2. `test/core/brew/dial_in_test.dart`: taste step table of §2, uncalibrated scales unchanged; J-Ultra at 88, sour and
   fast → to 82, 6 clicks; with a personal slope asking for two steps → to 76, 12 clicks, `bigStep`; scale without a dial value → `clicks` 6,
   `from`/`to` null. Existing golden cases stay green unchanged.
3. `test/core/equipment/grinders_repository_test.dart`: update of name and max keeps the three; a changed step, or a
   removed range, clears them.
4. Migration v23 → v24 (existing grinder kept, three nulls), new fixture `test/fixtures/export/v23.json`, round trip
   with the three set in `test/helpers/everything.dart`.
5. `test/core/sync/sync_engine_test.dart`: a schema 3 record is stored; a row synced from schema 2 is not released; an
   invalid calibration makes the dataset invalid. The "newer schema is skipped" test moves from 3 to 4.
6. `test/core/equipment/brew_values_format_test.dart` and the suggestion text: "30 scatti (0.6.0)" and "da 30 (0.6.0)
   a 27 (0.5.2)" in Italian; plain clicks without notation; slope note for 1 and 6 clicks.
7. One widget test: the clicks slider shows the dial text for a grinder with notation.

`test/data/data_files_test.dart` already validates the dataset.

## 7. Acceptance

- No text in the app contains "µm" or "micron"; the grinder form looks the same.
- Every grinder without the three values behaves as in rc.32, except the two text fixes of §3.
- At 360 dp, IT, text scale 1.3: slider value, hint chips and share card show "430 scatti (4.3.0)" without overflow.
- `data/` reaches `main` together with the app change, not before.

## 8. For the owner to know or confirm

1. If he already has a grinder with the same name as a ready-made one, Sync skips it, so that grinder keeps plain
   clicks and today's step.
2. On the device: does "(0.6.0)" match what he reads on a real dial? Only four grinders show it.

## 9. Reversed dial (owner, 2026-12-25: "ok per le ghiere al contrario"; confirmed after learning the AeroPress is not one)

| # | Decision | Source |
|---|---|---|
| GR6 | A switch on the grinder says that higher numbers are finer; off by default | Owner |
| GR7 | It is in the grinder form's Clicks section, after the step; it is part of the draft and an edit never clears it | CD |

- Column `grinders.dialReversed` (`BoolColumn`, default false) after `clicksPerTurn`. `from23To24` adds it;
  `exportSteps[23]` sets `dialReversed: false` on every grinder row (so it is not `_same`). In the `grinders` sync
  target (schema 3, optional, absent = false). A row synced from schema 1 or 2 must not look edited or be released.
- `GrinderDraft.dialReversed` (default false); create and update write it.
- `GrinderScale.reversed`, filled by `scaleOf`. "Finer" lowers the dial value, or raises it when reversed; the clamp
  at the scale end follows the direction. Slope: the personal slope is used only when its direction agrees with finer /
  coarser on that dial. Headline words ("finer", "coarser") never change; only from/to do.
- Strings: `grinderDialReversed` EN "Higher number = finer", IT "Numero più alto = più fine"; `grinderDialReversedHint`
  EN "On most grinders a higher number is coarser. Turn this on only if yours works the other way.", IT "Su quasi
  tutti i macinini un numero più alto è più grosso. Attivalo solo se il tuo funziona al contrario."
- No ready-made grinder sets it.
- Tests: reversed 0–40 step 1, sour and fast at 24 → to 26, still `grindFiner`; the scale end at max; a personal slope with
  the opposite sign is used; repository and export round trip; v23 file → false; one form widget test (switch saved).
