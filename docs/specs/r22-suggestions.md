# R22 — Suggestions: the dial-in assistant (spec)

Owner: **Arturo** · Owner round 2026-12-19 (mockups approved: page C + lightbulb in the app bar, quick taste
"Com'era?") · Branch `feat/r22-suggestions` · ADR-**0061** (rules as data, brew style and quick taste, schema and
export v23) · Schema **v22 → v23** (one migration) · No new Dart or native dependency, no permission, no setting.

Owner decisions: `docs/OWNER_DECISIONS.md` → "Suggestions — dial-in assistant (R22, 2026-12-19)" (binding).

Scope:
1. A **pure rules engine** that reads the brews of one coffee (or one blend) on one method and proposes **one**
   change for the next brew, with the reason and a confidence level.
2. A **Suggestions page** per coffee + method, opened from a lightbulb in the app bar (brew detail, coffee detail).
3. **Quick taste** "Com'era?": a five-choice taste stored on the brew (new column, exported).
4. **Brew style** of a method (flow-through / immersion / none): a new method column, so custom and synced methods
   get suggestions too.

How each golden rule applies:
- **Offline:** the engine and its numbers are in the app; nothing is fetched.
- **Reuse:** one engine for every method, grinder and roast; numbers per method and roast are data
  (`dial_in_config.dart`), never `if (method == …)`. "Rifai così" is the existing Brew again start
  (`brewAgainStart`) plus one pure `applySuggestion`. The chart is the stats `BarChart` moved to the kit with a
  `band`; the taste sheet is `showChoiceSheet`; the card actions are `HandedButtonBar`; chips are `StatusChip`; the
  "?" is `HelpButton` + `HelpSheet`; the trial list is `CappedList`. New kit piece: none besides the moved chart.
- **Lightweight:** no package.
- **Exportable:** `brews.quickTaste` and `brewMethods.brewStyle` are in `data.json` v23 and imported in the same
  change; CSV gains "Com'era" / "How was it". Suggestions are derived, never stored.
- **Localized:** EN and IT (§6). Italian UI fully Italian; "Blooming" stays; "Percolazione" keeps its one meaning
  (the drawdown) — the flow-through family is "A caduta" in Italian (DI6).
- **One-hand:** §7. **Metric:** g, °C, s.

Research inputs (local, not in git, never referenced from code): the v2 Python prototype (rules and 15 cases) and
the science check. Studies are cited in the app by author, year and journal only; no video creator, no dataset.

---

## 0. Decisions (DI1–DI32)

"Owner" = binding (2026-12-19). "Proto" = ported from the approved v2 prototype. "CD" = coordinator/architect
decision, to validate (listed again in §11).

### Engine
| # | Decision | Source |
|---|---|---|
| DI1 | Same rules for every user, method, grinder, roast. Two families: **flow-through** (percolation: total time is a result, read with taste) and **immersion** (steep time is a lever). Per-method/per-roast/per-grinder numbers are data. | Owner |
| DI2 | Output = exactly one change (grind, ratio, temperature, steep time, pours, pouring/agitation, or keep) with a reason code and a confidence `low/medium/high`. | Owner |
| DI3 | Never a bean-blaming note: no reason or note says a flavour comes from the coffee's age, storage or origin. | Owner |
| DI4 | Words first, numbers second: headline in words ("Macina un po' più fine · 2 scatti più fine sul Comandante"), dial values on a small second line ("da 26 a 24"). | Owner |
| DI5 | The input is the brews of the **same set of coffees** (`BrewEntry.sameCoffeesAs`, blends included) on the **same method**, oldest first; the suggestion is for the newest of them. | Proto + R20 |
| DI6 | Method family = new nullable `brew_methods.brewStyle` (`percolation` \| `immersion`, text with fallback). Built-ins seeded: v60, chemex, hoop → percolation; aeropress, frenchPress → immersion; espresso, moka, siphon, coldBrew → none. UI names: EN "Flow-through" / "Immersion", IT "A caduta" / "Infusione". | CD |
| DI7 | Per-method numbers: a const table keyed by `BuiltInMethod`; every other method (custom, synced, built-in without an entry) uses the family default. No per-method numbers in the DB or in sync datasets. | CD |
| DI8 | **A cup read as good is never changed** ("keep"): this check runs before the temperature and refractometer rules (prototype ran temperature first). | CD |
| DI9 | Confidence follows the science check, lower than the prototype where no study supports the rule: pours and temperature → low; bitter + slow → medium. | CD |
| DI10 | Taste reading: quick taste wins when set; else the rating (scores + built-in flavour tags); else none. | CD |
| DI11 | Grind step = the smallest change worth tasting, from the grinder's scale: `clickStep × 2` when the scale has ≥ 30 positions, else `clickStep`. No scale or no dial value → words only ("1–2 scatti"). Lower number = finer for every grinder (since R24: unless its reversed dial switch is on, and a known click size sets the step; ADR-0063). | CD (Proto had a per-grinder table) |
| DI12 | Personal targets (Proto): with ≥ 4 rated trials, the best ones (top quarter, at least 2, overall ≥ 7) set the time target (±15 s, same dose ±2 g, ≥ 2 timed) and the strength target (±0.08 TDS, ≥ 2 measured). | Proto |
| DI13 | Personal grind slope (Proto): seconds per click from ≥ 4 trials on the same grinder and dose (±1 g); used only if it agrees with the taste direction; moves 1 or 2 grind steps, never more. Never used without a taste reading: a time-only change (`timeFast`/`timeSlow`) is one grind step (§13). | Proto + CD |
| DI14 | Immersion steep time = the brew's total time. | CD |
| DI15 | Ratio guards (fixing a prototype edge): "more water" only while the ratio is below the method's ratio max + 1, "less water" only while above the ratio min; otherwise the grind moves in the same extraction direction, with a note. Missing water/yield → grind, confidence low. | CD |
| DI16 | At the end of the grinder scale the change stays "grind" with a "già al limite della scala" dial line and confidence low. | CD |
| DI17 | Hard water note (Proto): water bicarbonate > 100 mg/L and the cup read bitter or flat → one extra line. The only note. | Proto |

### Quick taste
| # | Decision | Source |
|---|---|---|
| DI18 | "Com'era?" choices Sour / Bitter / Weak / Flat / Good (IT Aspra / Amara / Vuota / Piatta / Buona), each with a one-line explanation. | Owner |
| DI19 | Stored as `brews.quickTaste` (text with fallback), written only by `BrewsRepository.setQuickTaste` (bumps `updatedAt`); the brew form never writes it, Brew again never copies it. Exported, imported, CSV. | Owner + CD |
| DI20 | The sheet opens by itself once per page visit when the latest trial has no rating and no quick taste; dismiss = nothing saved. A "Com'era?" button in the card reopens it. | CD |
| DI21 | The brew detail shows a "Com'era" tile when a quick taste is set (tap = the same sheet). The rating reminder is unchanged (a quick taste is not a rating). | CD |

### Page and entry points
| # | Decision | Source |
|---|---|---|
| DI22 | Lightbulb icon (`suggestIcon` = `Icons.lightbulb_outline`), a plain app-bar `IconButton`, tooltip "Suggerimenti". Brew detail: in place of the ↻ Brew again icon (Brew again stays in ⋮, already there); shown when the brew has at least one coffee. Coffee detail: after the favourite star, always. | Owner + CD |
| DI23 | Page content (mockup C): suggestion card (headline, dial line, "Perché: …", confidence chip, "Rifai così"), small chart of recent trial times with the target band, trial list with score and ↑ when the score improved; "?" in the app bar. | Owner |
| DI24 | "Rifai così" = Brew again from the latest trial with the one change applied to the values (grind, water/yield, temperature); changes that are not form values (steep, pours, pouring, keep) only show as the form's "Questa volta: …" line. | Owner + CD |
| DI25 | Page from the coffee detail: the set = that coffee alone; method = the one of its latest brew whose method has a style, else its latest brew's method. Method chips when the set has trials on 2+ methods. Blends are reached from a blend brew's detail. | CD |
| DI26 | "Rifai così" sits in the card (a `HandedButtonBar`), not as a FAB: the page has no FAB. | CD |

### Not stored
| # | Decision | Source |
|---|---|---|
| DI27 | Suggestions, targets, slopes and readings are derived on every build, never stored or exported. | Rule 4 |
| DI28 | Studies listed in the help sheet are a const list (author, year, journal), not translated. | CD |

---

## 1. Data model — schema v23 (ADR-0061)

### 1.1 Columns
| Table | Column | Type | Meaning |
|---|---|---|---|
| `brew_methods` | `brewStyle` (after `ratioBasis`) | `TEXT NULL` | `percolation` \| `immersion`; null = no suggestions. Unknown text kept, read as null. 1–32 chars. |
| `brews` | `quickTaste` (after `tdsPercent`) | `TEXT NULL` | `sour` \| `bitter` \| `weak` \| `flat` \| `good`; null = not given. Unknown text kept, read as null. 1–32 chars. |

Both are text enums with a fallback (like `BurrType`, `LabelColor`): a later value needs no schema bump.

### 1.2 Enums — new files
- `lib/core/equipment/brew_style.dart`:
  ```dart
  enum BrewStyle { percolation, immersion }
  BrewStyle? parseBrewStyle(String? stored); // null for null/unknown
  ```
  `BrewMethodConfig` (`brew_method_config.dart`) gains `BrewStyle? get style => parseBrewStyle(brewStyle);`.
- `lib/core/brew/cup_taste.dart`:
  ```dart
  enum CupTaste { sour, bitter, weak, flat, good }
  CupTaste? parseCupTaste(String? stored);
  ```
  `CupTaste` is also the engine's taste reading (one enum, golden rule 2).

### 1.3 Built-in defaults — `lib/core/equipment/built_in_method.dart`
`BuiltInMethod` gains a 4th constructor value `final BrewStyle? style` (DI6). `resetBuiltIn` restores it. The
"untouched built-in" content check for future default changes includes `brewStyle`.
`MethodDraft` gains `BrewStyle? style` (`MethodDraft.of`, `initial` = null); create/update write it for custom and
built-in methods alike.

### 1.4 Repository — `lib/core/brew/brews_repository.dart`
- `Future<void> setQuickTaste(String brewId, CupTaste? taste)`: writes only `quickTaste` (+ `updatedAt` = now).
  Missing brew → `NotFoundException`. `create`/`update` leave the column alone (`BrewDraft` has no quick taste).
- `lib/core/rating/ratings_repository.dart`: `Stream<Map<String, Set<String>>> watchFlavorKeysByBrew()` = for every
  rated brew, the `builtInKey`s of its flavour tags (custom flavours have none and are ignored). One join of
  `rating_flavor_tags` → `catalog_items`.

### 1.5 Migration `from22To23` — `lib/core/db/app_database.dart`
```
addColumn(brewMethods.brewStyle); addColumn(brews.quickTaste);
UPDATE brew_methods SET brew_style = 'percolation' WHERE built_in_key IN ('v60','chemex','hoop');
UPDATE brew_methods SET brew_style = 'immersion'   WHERE built_in_key IN ('aeropress','frenchPress');
```
The two key lists are built from `BuiltInMethod.style` (not hard-coded twice). `updatedAt` unchanged (a new
column the user could not have set). `seedFreshInstall` seeds the style from the enum. Schema snapshot
`drift_schemas/…/drift_schema_v23.json` and the generated test schemas via `make-migrations`.

---

## 2. Export, import, CSV, sync — v23

- `data.json` `schemaVersion` 23. `brewMethods` rows gain `brewStyle` (string or null) after `ratioBasis`; `brews`
  rows gain `quickTaste` (string or null) after `tdsPercent`. No new array.
- `exportSteps[22]` = `_v22To23` (`lib/core/export/export_migrations.dart`): on every `brewMethods` row with a
  `builtInKey` of a `BuiltInMethod` with a style and no `brewStyle` key, set the default (mirrors the DB step, so a
  merge of an old file never clears a built-in's style); `quickTaste` absent = null. Fixture
  `test/fixtures/export/v22.json` (a v22 export with a built-in V60, one custom method and one brew).
- Import checks (`row_checks.dart`, `invalidData`): `checkBrewMethod` — `brewStyle` null or 1–32 chars;
  `checkBrew` — `quickTaste` null or 1–32 chars. Normalizer: blank → null for both (text columns). Merge: generic
  upsert (quick taste follows the brew row: `setQuickTaste` bumps `updatedAt`).
- CSV (`lib/core/export/brews_csv.dart`): new column `quickTaste` right **before** `overall`; header
  `csvColumn` select key `quickTaste` = "How was it" / "Com'era"; value = the localized choice (Sour / Aspra …), empty
  when null or unknown. No column for the method style.
- Sync: the `methods` target becomes record schema 2 with `brewStyle` (optional; `fields` list gains it). Linked
  schema 1 baselines stay equal (missing key = null), nothing is released. `data/README.md` methods row: "schema 2
  adds brewStyle (`percolation`, `immersion`)". No dataset added.
- Not exported (derived): suggestions, targets, readings, slopes.

---

## 3. Rules engine — `lib/core/brew/dial_in.dart` + `dial_in_config.dart` (new, pure Dart, Sergio)

Since 2026-12-31 the engine is split: rules in `dial_in.dart`, moves in `dial_in_reading.dart`, bands in
`dial_in_targets.dart`, input types in `dial_in_trial.dart`, `Suggestion` and its enums in `suggestion.dart`.

No Flutter, l10n or drift import in `dial_in_config.dart`; `dial_in.dart` imports only `BrewEntry`/`BrewValues`/
`Grinder` types for the mappers. Texts are built elsewhere (§5.6).

### 3.1 Data — `dial_in_config.dart`
```dart
typedef IntBand = ({int min, int max});
typedef NumBand = ({double min, double max});

class MethodTuning {
  const MethodTuning({required this.refDoseG, required this.timeS, this.secondsPerGram = 0,
      required this.ratio, this.pours, this.steepStepS = 30});
  final double refDoseG;      // dose the time band is for
  final IntBand timeS;        // flow-through: total time; immersion: steep time
  final double secondsPerGram;// flow-through: band shift per gram above/below refDoseG
  final NumBand ratio;        // usual water (or yield) per gram
  final IntBand? pours;       // usual pour count, null = no pour rule
  final int steepStepS;       // immersion: one steep change
}
```
| Key | refDoseG | timeS | s/g | ratio | pours | steepStepS |
|---|---|---|---|---|---|---|
| `styleTuning[percolation]` (default) | 15 | 150–210 | 6 | 15–17 | 2–5 | — |
| `styleTuning[immersion]` (default) | 18 | 120–240 | 0 | 15–17 | — | 30 |
| `builtInTuning[v60]` | 15 | 150–210 | 6 | 15–17 | 2–5 | — |
| `builtInTuning[chemex]` | 30 | 240–330 | 4 | 15–17 | 3–6 | — |
| `builtInTuning[aeropress]` | 15 | 60–180 | 0 | 12–17 | — | 30 |
| `builtInTuning[frenchPress]` | 30 | 240–540 | 0 | 14–17 | — | 30 |

`MethodTuning tuningOf(BrewMethod m, BrewStyle style)` = `builtInTuning[builtIn] ?? styleTuning[style]`.

Other data (top-level consts):
| Name | Value | Use |
|---|---|---|
| `maxDoseShiftG` | 10 | the time band shifts at most ±10 g × s/g |
| `roastTempC` | `light` 92–99, `mediumLight` 90–97, `medium` 89–95, `mediumDark` 86–92, `dark` 83–90 | keyed by built-in roast level key |
| `roastTempSlack` | below −2, above +1 | tolerance before the rule fires |
| `strengthTds` | 1.15–1.45 % | generic strength target |
| extraction band | `idealExtraction` (18–22 %, `extraction.dart`) | reused, not copied |
| `lowScore` / `highScore` / `goodScore` / `likedScore` | 3 / 7 / 8 / 7 | attribute and overall thresholds (1–10) |
| `favouriteMin` / `favouritesNeed` | 7 / 4 rated | personal targets |
| `personalTimeSlackS` / `personalTdsSlack` | 15 s / 0.08 | personal bands |
| `slopeMinPoints` / `slopeMinSpreadSteps` / `slopeMinSecondsPerStep` / `maxGrindSteps` | 4 / 2 / 5 / 2 | slope |
| `coarseScalePositions` | 30 | grind step rule DI11 |
| `ratioStep` | 1.0 | one ratio change |
| `hardWaterBicarbonate` | 100 mg/L | DI17 |
| `sourFlavorKeys` | `sour, sourFermented, underRipe, greenVegetative, raw, peapod` | reading |
| `bitterFlavorKeys` | `bitter, ashy, acrid, burnt, rubber, chemical, medicinal` | reading |
| `dialInStudies` | §5.5 list | help sheet |

### 3.2 Types — `dial_in.dart`
```dart
class DialInTrial {            // one brew, engine view
  const DialInTrial({required this.brewId, required this.doseG, this.waterG, this.beverageG,
      this.tempC, this.grinderId, this.grind, this.timeS, this.pours, this.overall,
      this.scores = const {}, this.flavorKeys = const {}, this.quickTaste,
      this.tdsPercent, this.bicarbonateMgL});
  final String brewId; final double doseG; final double? waterG, beverageG; final int? tempC;
  final String? grinderId;
  final double? grind;          // grindClicks, else grindSetting parsed by parseDecimal
  final int? timeS;             // (totalTimeMs / 1000).round()
  final int? pours;             // timing.pours.length; null when 0
  final int? overall; final Map<RatingAttribute, int> scores; final Set<String> flavorKeys;
  final CupTaste? quickTaste; final double? tdsPercent; final double? bicarbonateMgL;
}
DialInTrial trialOf(BrewEntry e, {Set<String> flavorKeys = const {}});

class GrinderScale { const GrinderScale({required this.name, required this.min, required this.max, required this.step});
  final String name; final double min, max, step;
  double get tasteStep;          // DI11
}
GrinderScale? scaleOf(Grinder? g); // null unless clickMin/Max/Step are all set

class DialInContext {
  const DialInContext({required this.style, required this.tuning, this.ratioBasis = RatioBasis.water,
      this.roastKey, this.grinder});
  final BrewStyle style; final MethodTuning tuning; final RatioBasis ratioBasis;
  final String? roastKey;        // built-in roast key shared by every coffee of the set, else null
  final GrinderScale? grinder;   // of the newest trial's grinder
}

enum Speed { fast, onTime, slow }
class TimeTarget { final IntBand band; final bool personal; }
enum Confidence { low, medium, high }
enum SuggestionChange { grindFiner, grindCoarser, stronger, weaker, hotter, cooler,
  steepLonger, steepShorter, fewerPours, pourGently, agitateMore, keep }
enum SuggestionReason { goodCup, temperature, extractionLow, extractionHigh, strength,
  bitterSlowPours, bitterSlow, bitterFast, bitterStrength, sourSlow, sour, weakRatio, weakNormal,
  flatFast, flatNotFast, timeFast, timeSlow, nothingToRead,
  steepLonger, steepFiner, steepShorter, steepWeaker }

class Suggestion {
  final String brewId;              // the trial it reads (the newest)
  final SuggestionChange change; final SuggestionReason reason; final Confidence confidence;
  final num? from, to;              // dial value | water/yield g | °C | steep s | pours
  final int? clicks;                // grind: dial clicks to turn; null = unknown ("1–2")
  final bool bigStep;               // grind moved 2 grind steps ("più fine" vs "un po' più fine")
  final bool scaleEnd;              // DI16
  final CupTaste? taste;            // the reading used
  final int? timeS; final Speed? speed; final TimeTarget? target;
  final double? ratio;              // newest trial's ratio, when known
  final double? extraction, tds; final NumBand? strengthTarget; final bool personalStrength;
  final IntBand? roastBand;
  final double? secondsPerClick;    // slope note (DI13), null when not used
  final double? hardWaterMgL;       // DI17 note
  final bool ratioEdge;             // DI15 note
}

CupTaste? readTaste(DialInTrial t);
TimeTarget? timeTarget(List<DialInTrial> trials, DialInContext ctx);   // at the newest dose
Suggestion? suggestNext(List<DialInTrial> trials, DialInContext ctx);  // null when trials is empty
BrewValues applySuggestion(BrewValues v, Suggestion s, RatioBasis basis);
```

### 3.3 Taste reading `readTaste` (first match wins)
| # | Condition | Reading |
|---|---|---|
| 0 | `quickTaste` set (DI10) | that value |
| 1 | `overall ≥ goodScore` (8) and no bitter tag | good |
| 2 | a bitter tag, or `aftertaste ≤ 3` and `sweetness ≤ 3` (missing sweetness counts 5) | bitter |
| 3 | a sour tag, or `acidity ≥ 7` and `sweetness ≤ 3` | sour |
| 4 | `body ≤ 3` and `sweetness ≤ 3` | weak |
| 5 | `acidity` and `aroma` both set and both ≤ 4 | flat |
| 6 | `overall ≥ likedScore` (7) | good |
| — | otherwise | none |

### 3.4 Time target and speed
- Flow-through: band = personal (DI12) if available, else `tuning.timeS` shifted by
  `clamp(dose − refDoseG, −maxDoseShiftG, +maxDoseShiftG) × secondsPerGram`, rounded.
- Immersion: `tuning.timeS`, never personal.
- `speed` = fast if `timeS < band.min`, slow if `> band.max`, onTime otherwise; null without a time.

### 3.5 Rule order (`suggestNext`, newest trial `t`, reading `r`)
1. **Good** (DI8): `r == good` → keep, `goodCup`, medium.
2. **Temperature** (needs `ctx.roastKey` in `roastTempC` and `t.tempC`): outside `[min−2, max+1]` → hotter to
   `min+2` or cooler to `max−1`, `temperature`, **low**.
3. **Refractometer** (needs `tdsPercent` and `beverageG`; EY via `extractionYield`):
   - EY outside `idealExtraction` → grind finer (EY low) / coarser (EY high), `extractionLow/High`, **high**.
   - else TDS outside the strength target (personal or `strengthTds`) → ratio stronger/weaker (§3.8),
     `strength`, **high**.
4. Immersion → §3.7. Flow-through → §3.6.

### 3.6 Flow-through matrix (after 1–3)
| Reading \ speed | fast | on time | slow | no time |
|---|---|---|---|---|
| **sour** | finer · `sour` · **high** | finer · `sour` · medium | agitateMore · `sourSlow` · low | finer · `sour` · medium |
| **bitter** | pourGently · `bitterFast` · low | weaker · `bitterStrength` · medium | pours > `tuning.pours.max` and the method has pours → fewerPours to max · `bitterSlowPours` · **low**; else coarser · `bitterSlow` · **medium** | weaker · `bitterStrength` · medium |
| **weak** | ratio > `tuning.ratio.max` → stronger · `weakRatio` · medium; else finer · `weakNormal` · medium | same | same | same |
| **flat** | finer · `flatFast` · low | coarser · `flatNotFast` · low | coarser · `flatNotFast` · low | coarser · `flatNotFast` · low |
| **none** | finer · `timeFast` · low | keep · `nothingToRead` · low | coarser · `timeSlow` · low | keep · `nothingToRead` · low |

### 3.7 Immersion (after 1–3; `step` = `tuning.steepStepS`, band = `tuning.timeS`)
| Reading | Condition | Change | Reason | Conf. |
|---|---|---|---|---|
| sour, weak | time known and `< band.max` | steepLonger to `min(max, t + step)` | `steepLonger` | medium |
| sour, weak | otherwise | finer | `steepFiner` | medium |
| bitter, flat | time known and `> band.min` | steepShorter to `max(min, t − step)` | `steepShorter` | medium |
| bitter, flat | otherwise | weaker | `steepWeaker` | medium |
| none | — | keep | `nothingToRead` | low |

### 3.8 Ratio change
`ratio` = `amountOf(basis.field) / dose` (water basis for every filter built-in). Stronger: allowed when
`ratio > tuning.ratio.min`; goal `max(ratio.min, ratio − ratioStep)`. Weaker: allowed when
`ratio < tuning.ratio.max + ratioStep`; goal `min(ratio.max + ratioStep, ratio + ratioStep)`. `to` =
`round(dose × goal)` g, `from` = the stored grams. Not allowed → finer (stronger) / coarser (weaker) with
`ratioEdge = true`, same reason, same confidence. Unknown ratio → finer/coarser, confidence **low** (DI15).

### 3.9 Grind change
- Scale + dial value: `step = scale.tasteStep`; `k = 1`, or by the slope (DI13): trials with the newest trial's
  `grinderId`, `|dose − newest| ≤ 1 g`, both grind and time; ≥ 4 points, spread ≥ 2 steps; least-squares slope
  `s` (seconds per dial unit) with `|s| × step ≥ 5`; `need = (mid(band) − t) / s` dial units; used only when it
  points the same way as the change; `k = clamp(round(|need| / step), 1, 2)` → `bigStep = k == 2`,
  `secondsPerClick = |s| × scale.step`. Flow-through only, and only for a change backed by a taste reading
  (sour, weak, bitter, flat, refractometer EY): the time-only rows (`timeFast`, `timeSlow`, reading none) always
  use `k = 1` ("un po' più fine", e.g. 2 clicks on a Comandante), no slope note (§13).
- `to = clamp(from ∓ k × step, scale.min, scale.max)` (finer = lower), rounded to the scale's decimals;
  `clicks = |to − from| / scale.step`. `to == from` → `scaleEnd`, confidence low (DI16).
- No scale or no dial value: `clicks = null`, `from`/`to` null (words "1–2 scatti").

### 3.10 `applySuggestion`
- grind with `to`: `grindClicks` set → `grindClicks = to`. `grindSetting` parsed as a number follows (= `to`, written
  with the original's decimal separator) when there are no clicks or when it equals `from` (the value the engine
  read), so the text and the clicks always agree (§13); any other `grindSetting` (non-numeric, or a different note
  next to the clicks) stays as typed.
- stronger/weaker with `to`: the basis field's grams = `to`.
- hotter/cooler: `waterTempC = to`.
- Every other change (and grind without `to`): values unchanged.

### 3.11 Prototype cases (golden table for T8; grinder scales: Comandante 0–40/1, Ode 2 1–11/1, ZP6 0–9/0.1)
| # | Method (tuning) · roast · grinder | Newest trial (dose/water, °C, grind, time, taste data) | Expected |
|---|---|---|---|
| 1 | v60 · light · Comandante | 15/250, 96, 26, 130 s, overall 5, acidity 8, sweetness 3, tag sour | grindFiner 26→24, 2 clicks, high |
| 2 | v60 · medium · Ode 2 | 15/250, 93, 4, 250 s, overall 4, tag bitter, 6 pours | fewerPours 6→5, **low** |
| 3 | same, 3 pours | | grindCoarser 4→5, 1 click, **medium** |
| 4 | custom percolation (default) · medium · no scale | 20/300, 93, —, 230 s, overall 5, tag bitter | weaker 300→320 g, medium |
| 5 | custom percolation · light · none | 15/250, 95, —, 120 s, overall 4, tag ashy | pourGently, low |
| 6 | chemex · light · Comandante | 30/540, 96, 30, 290 s, overall 4, body 2, sweetness 3 | stronger 540→510 g, medium |
| 7 | v60 · dark · Comandante | 15/250, 98, 22, 180 s, overall 5 | cooler 98→89, **low** |
| 8 | v60 · light · ZP6 | 15/250, 95, 4.8, 225 s, overall 5, acidity 3, aroma 3, sweetness 5 | grindCoarser 4.8→5.0, low |
| 9 | custom percolation · medium · none | 60/1000, 93, —, 220 s, no rating | **keep**, `nothingToRead`, low (prototype had batch-brew numbers; deviation DI7) |
| 10 | frenchPress · medium · none | 30/500, 94, —, 240 s, overall 5, tag sour | steepLonger 240→270, medium |
| 11 | custom immersion (default) · medium · Comandante | 18/300, 93, 28, 240 s, overall 4, tag bitter | steepShorter 240→210, medium |
| 12 | aeropress · light · none | 15/220, 95, —, 120 s, overall 8 | keep, `goodCup`, medium |
| 13 | v60 · light · Comandante | 15/250, 96, 24, 180 s, overall 6, TDS 1.25, yield 212 g (EY 17.7) | grindFiner 24→22, high |
| 14 | v60 · light · Comandante | 16/240, 96, 24, 180 s, overall 6, TDS 1.55, yield 205 g (EY 19.9) | weaker 240→256 g, high |
| 15 | v60 · medium · Comandante · water HCO₃ 250 | 15/250, 93, 24, 190 s, overall 5, tag bitter | weaker 250→265 g, medium, `hardWaterMgL` 250 |
| 16 | v60 · light · Comandante; history (15/250, 95 °C): (24, 230 s, 8), (24, 240 s, 8), (27, 190 s, 6) | newest (28, 170 s, overall 5, acidity 8, sweetness 3, tag sour) | target 220–250 personal; grindFiner 28→24, 4 clicks, bigStep, high, secondsPerClick ≈ 16 |
| 17 | same history as 16 plus one earlier rated trial (25, 200 s, overall 5), so 4 rated trials remain (DI12) | newest (28, 170 s, **no rating, no quick taste**) | grindFiner 28→26, 2 clicks, `timeFast`, low, no bigStep, `secondsPerClick` null (slope not used without a taste reading, §13) |

---

## 4. Providers — `lib/features/brew/data/suggestions_providers.dart` (new, Sergio)

```dart
typedef SuggestionKey = ({String coffees, String? methodId}); // coffees = sorted ids joined with ','
class SuggestionPage {
  final List<BrewMethod> methods;      // methods with trials for the set, latest use first
  final BrewMethod? method;            // DI25; null = no brews
  final List<BrewEntry> trials;        // oldest first, this set + method
  final DialInContext? context;        // null when the method has no style
  final TimeTarget? target; final Suggestion? suggestion;
}
final flavorKeysByBrewProvider = StreamProvider<Map<String, Set<String>>>(…);
final suggestionPageProvider = Provider.family<AsyncValue<SuggestionPage>, SuggestionKey>(…);
```
Built from `diaryProvider`, `flavorKeysByBrewProvider` and `coffeeViewProvider` (roast: the `roastLevel` item's
`builtInKey`, only when every coffee of the set has the same one). Grinder = the newest trial's `entry.grinder`;
water bicarbonate = `entry.water?.bicarbonateMgL`.

---

## 5. UI

### 5.1 Entry points
- **Brew detail** (`features/brew/ui/brew_detail_screen.dart`): the ↻ `IconButton` becomes
  `IconButton(icon: Icon(suggestIcon), tooltip: l10n.suggestTitle)` → `AppRoutes.suggestions(coffeeIds:
  entry.coffeeIds, methodId: entry.method.id)`; hidden when `entry.parts` is empty. `brewActions` already offers
  Brew again in ⋮ (unchanged). New tile before the rating section when `quickTaste` parses: label
  `quickTasteField`, value `quickTasteLabel`, tap → the quick taste sheet.
- **Coffee detail** (`features/stock/ui/coffee_detail_screen.dart`): lightbulb right after `FavoriteToggle` →
  `AppRoutes.suggestions(coffeeIds: {coffeeId})`.
- **Route** (`app/router.dart`): top-level `/suggestions?coffees=<id,id>&method=<id>`;
  `AppRoutes.suggestions({required Set<String> coffeeIds, String? methodId})` (sorted ids, `Uri` encoding).
  `AppRoutes.brewSuggested(String id)` = `/brews/new?from=<id>&suggest=1`.

### 5.2 Suggestions page — `features/brew/ui/suggestions/suggestions_screen.dart`
App bar: Back · title "Suggerimenti" · actions: `HelpButton(tooltip: suggestHelpTooltip)` → help sheet (§5.5).
No FAB. Body (`ListView`, padding `Spacing.m`):
1. **Header**: the set's title (coffee names joined " + ", as `brewTitle`) and the method (`MethodIconView` + name).
   With 2+ methods (`page.methods`): one row of `ChoiceChip`s instead of the method line (switch = rebuild with
   that `methodId`, in memory).
2. **Suggestion card** (`suggestion_card.dart`), a `Card`:
   - overline `suggestNextBrew` ("Per la prossima estrazione"), `labelMedium`, muted;
   - **headline** (`titleMedium`): change words, plus " · " + the grinder part for grind changes (§5.6);
   - **dial line** (`bodySmall`, `onSurfaceVariant`): "da 26 a 24" / "già a 0, il limite della scala" / other
     values (§5.6); none for keep, pourGently;
   - `suggestSameElse` ("Il resto uguale") appended to the dial line for every change but keep;
   - **why** (`bodyMedium`): `suggestWhy(reasonText)` = "Perché: …";
   - notes (`bodySmall`): slope note, ratio-edge note, hard-water note, each on its own line;
   - `StatusChip` confidence: high = `positive`, medium = `secondary`, low = `neutral`;
   - `HandedButtonBar(primary: FilledButton.icon(brewAgainIcon, "Rifai così") → AppRoutes.brewSuggested(
     suggestion.brewId), secondary: TextButton("Com'era?") → quick taste sheet for the newest trial)`. The
     secondary shows only when the newest trial has no rating.
3. **Times chart** (hidden with < 2 timed trials): `SectionHeader(suggestTimesTitle(style))`, the kit `BarChart`
   over the last 8 timed trials (seconds, oldest left), `band` = `page.target.band`, `formatValue` = m:ss,
   axis labels `DateFormat.Md`, semantics "12/12, 2:45", selected = tapped (default newest); caption under it:
   `suggestBandGeneric(range)` or `suggestBandPersonal(range)`.
4. **Trials** (`trial_list.dart`): `SectionHeader(suggestTrialsTitle)`, `CappedList(cap: 5)`, newest first. Row
   `ListTile`: title = `DateFormat.MMMd().add_Hm()`; subtitle = present parts joined " · " via the existing brew text
   helpers (grind, total time, ratio, temperature); trailing = overall score (`titleMedium`) with a small
   `Icons.arrow_upward` in the positive colour when it beats the previous trial that has a score
   (semantics `suggestScoreUp`), else the quick-taste `StatusChip` (neutral), else nothing. Tap → brew detail.

States:
| State | Shows |
|---|---|
| no brews of the set | `EmptyState(suggestIcon, suggestEmptyTitle, suggestEmptyMessage)` |
| method without style | header + `EmptyState(suggestNoStyleTitle(method), suggestNoStyleMessage(method))` + `HandedAlign(TextButton(suggestOpenMethod))` → `AppRoutes.methodEdit`; trials still listed |
| no time | rules without speed (matrix "no time" column); chart hidden |
| no grinder / no scale | words "1–2 scatti", no dial line |
| blend with mixed roasts | temperature rule skipped (no roast key) |
| newest trial unrated, no quick taste | quick taste sheet opens after the first frame, once per visit (DI20) |

### 5.3 Quick taste sheet — `features/brew/ui/widgets/quick_taste_sheet.dart`
`Future<void> showQuickTasteSheet(BuildContext, WidgetRef, {required String brewId, CupTaste? current})` =
`showChoiceSheet<CupTaste?>` with title `quickTasteTitle`, options `[sour, bitter, weak, flat, good]` (+ `null` first,
labelled `quickTasteNone`, only when `current != null`), `labelOf` = `quickTasteLabel`, `subtitleOf` =
`quickTasteHint`. Result → `BrewsRepository.setQuickTaste`. The page rebuilds from the stream (suggestion at once).

### 5.4 Brew form — "Rifai così"
`BrewFormScreen` gains `bool suggest` (router: `queryParameters['suggest'] == '1'`). With `suggest` and a source:
watch `suggestionPageProvider((coffees: source set, methodId: source.method.id))`; when its `suggestion.brewId ==
source.brew.id`, `again.values = applySuggestion(start.values, s, basis)` and `again.change = suggestionHeadline(…)`.
`BrewAgain` record gains `String? change`; `BrewCopiedLine` gains an optional `change` shown as a second line
`brewAgainChange(change)` ("Questa volta: macina un po' più fine"). Everything else is Brew again (R19).

### 5.5 Help sheet — `features/brew/ui/suggestions/suggestions_help.dart`
`HelpSheet(title: suggestHelpTitle)` with paragraphs `suggestHelpHow`, `suggestHelpStyles`, `suggestHelpPersonal`,
`suggestHelpConfidence`, `suggestHelpLimits`, then `SectionHeader(suggestHelpStudies)` and `dialInStudies`, one
line each, not translated:
- Batali, Ristenpart, Guinard 2020 · Scientific Reports
- Guinard, Frost, Batali et al. 2023 · Journal of Food Science
- Liang, Chan, Ristenpart 2021 · Scientific Reports
- Batali et al. 2022 · Foods
- Lee et al. 2023 · Physics of Fluids
- Moroney et al. 2019 · PLOS ONE
- Santanatoglia et al. 2023 · Journal of Food Composition and Analysis
- Cameron, Hendon et al. 2020 · Matter
- Rune et al. 2026 · Journal of Food Science

### 5.6 Texts — `features/brew/ui/suggestions/suggestion_text.dart` (Sergio, pure over l10n)
`String suggestionHeadline(AppLocalizations, Suggestion, {String? grinderName})`,
`String? suggestionDialLine(AppLocalizations, String locale, Suggestion, {GrinderScale? scale, RatioBasis basis})`,
`String suggestionWhy(AppLocalizations, String locale, Suggestion, {String? roastLabel})`,
`List<String> suggestionNotes(AppLocalizations, String locale, Suggestion)`. Times via `formatBrewDuration`, ratio via
`brewRatioText`, numbers via the locale. Headline for grind = words + (`clicks` and grinder name →
`suggestClicksOn(clicks, direction, grinder)`; no clicks → `suggestClicksAbout(direction)`).

### 5.7 Method form — `features/equipment/ui/method_form_screen.dart`
After the ratio basis: `ChipsField<BrewStyle?>` labelled `methodStyleLabel`, options null/percolation/immersion
(`methodStyleOption`), helper line `methodStyleHelp`. Saved through `MethodDraft.style`.

---

## 6. Strings (`app_en.arb` + `app_it.arb`, `@` descriptions) — Dario

| Key (placeholders) | EN | IT |
|---|---|---|
| `suggestTitle` | Suggestions | Suggerimenti |
| `suggestHelpTooltip` | How suggestions work | Come funzionano i suggerimenti |
| `suggestNextBrew` | For your next brew | Per la prossima estrazione |
| `suggestBrewThisWay` | Brew it like this | Rifai così |
| `suggestWhy(reason)` | Why: {reason} | Perché: {reason} |
| `suggestConfidence(level)` select high/medium/other | Confidence: high / medium / low | Affidabilità: alta / media / bassa |
| `suggestGrindFiner` / `suggestGrindFinerMore` | Grind a little finer / Grind finer | Macina un po' più fine / Macina più fine |
| `suggestGrindCoarser` / `suggestGrindCoarserMore` | Grind a little coarser / Grind coarser | Macina un po' più grosso / Macina più grosso |
| `suggestClicksOn(count, direction, grinder)` plural + select finer/other | {count} click(s) finer/coarser on {grinder} | {count} scatto/scatti più fine/più grosso sul {grinder} |
| `suggestClicksAbout(direction)` | 1–2 clicks finer / coarser | 1–2 scatti più fine / più grosso |
| `suggestStronger(basis)` select beverage/other | Stop with a little less coffee in the cup / Use a little less water | Fermati con un po' meno caffè in tazza / Usa un po' meno acqua |
| `suggestWeaker(basis)` | Let a little more coffee into the cup / Use a little more water | Lascia scendere un po' più caffè in tazza / Usa un po' più acqua |
| `suggestHotter` / `suggestCooler` | Water a little hotter / Water a little cooler | Acqua un po' più calda / Acqua un po' meno calda |
| `suggestSteepLonger(seconds)` / `suggestSteepShorter(seconds)` | Steep {seconds} s longer / Steep {seconds} s less | Lascia in infusione {seconds} s in più / {seconds} s in meno |
| `suggestFewerPours` | Use fewer pours | Fai meno versate |
| `suggestPourGently` | Pour more evenly and gently | Versa in modo più uniforme e delicato |
| `suggestAgitateMore` | Swirl a little more | Muovi un po' di più il caffè |
| `suggestKeep` | Brew it the same way | Rifalla uguale |
| `suggestFromTo(from, to)` | from {from} to {to} | da {from} a {to} |
| `suggestPoursFromTo(from, to)` | from {from} to {to} pours | da {from} a {to} versate |
| `suggestAgitateHow` | One swirl after the Blooming and one at the end | Una rotazione dopo il Blooming e una alla fine |
| `suggestScaleEnd(value)` | already at {value}, the end of the scale | già a {value}, il limite della scala |
| `suggestSameElse` | Everything else the same | Il resto uguale |
| `suggestTarget(range)` / `suggestTargetPersonal(range)` | target {range} / your target {range} | obiettivo {range} / il tuo obiettivo {range} |
| `suggestTimeClause(time, target)` | {time} ({target}) | {time} ({target}) |
| `suggestWhyGoodCup` | You liked this cup: brew it the same way to confirm it before changing anything. | La tazza ti è piaciuta: rifalla uguale per confermarla prima di cambiare qualcosa. |
| `suggestWhyTemperature(temp, roast, range)` | {temp} °C is outside the usual range for this roast ({roast}: {range} °C). Then keep it fixed: temperature changes taste only through extraction, so the rest is tuned from there. | {temp} °C è fuori dalla fascia usuale per questa tostatura ({roast}: {range} °C). Poi tienila fissa: la temperatura cambia il gusto solo attraverso l'estrazione, quindi il resto si regola da lì. |
| `suggestWhyExtraction(low, ey, range)` select | Extraction {ey} %, below/above the usual {range} %: extract more/less. | Estrazione {ey} %, sotto/sopra la fascia usuale {range} %: estrai di più/di meno. |
| `suggestWhyStrength(ey, tds, target)` | Extraction is right ({ey} %) but strength {tds} % is outside {target} %: change the ratio, not the grind. | L'estrazione va bene ({ey} %) ma la forza {tds} % è fuori da {target} %: cambia il rapporto, non la macinatura. |
| `suggestWhyBitterSlowPours(time, pours)` | Bitter and slow, {time}, with {pours} pours: try fewer pours first, same grind. | Amara e lenta, {time}, con {pours} versate: prima prova meno versate, stessa macinatura. |
| `suggestWhyBitterSlow(time)` | Bitter and slow, {time}: too much extraction or a clogged bed. | Amara e lenta, {time}: troppa estrazione o letto intasato. |
| `suggestWhyBitterFast(time)` | Bitter but fast, {time}: the water probably runs through channels and over-extracts only part of the coffee. Same grind. | Amara ma veloce, {time}: l'acqua probabilmente passa in canali ed estrae troppo solo una parte del caffè. Stessa macinatura. |
| `suggestWhyBitterStrength` | Bitter or drying but not slow: studies link it mostly to how strong the cup is. | Amara o astringente ma non lenta: secondo gli studi dipende soprattutto da quanto è forte la tazza. |
| `suggestWhySourSlow(time)` | Sour but slow, {time}: probably uneven extraction. Same grind. | Aspra ma lenta, {time}: probabilmente un'estrazione irregolare. Stessa macinatura. |
| `suggestWhySour(hasTime, time)` select yes/other | Sour, not very sweet, {time}: too little extraction. / Sour, not very sweet: too little extraction. | Aspra, poco dolce, {time}: estrazione scarsa. / Aspra, poco dolce: estrazione scarsa. |
| `suggestWhyWeakRatio(ratio)` | Watery with a ratio of {ratio}, above the usual: make it stronger first. | Vuota e acquosa con rapporto {ratio}, sopra il solito: prima rendila più forte. |
| `suggestWhyWeakNormal` | Watery with a normal ratio: extract more. | Vuota e acquosa con rapporto normale: estrai di più. |
| `suggestWhyFlatFast(time)` | Flat, muted aromas, {time}: a little more extraction. | Piatta, aromi spenti, {time}: un po' più di estrazione. |
| `suggestWhyFlatNotFast(hasTime, time)` | Flat, muted aromas, {time}: often a little too much extraction, try less. / without time | Piatta, aromi spenti, {time}: spesso è un po' troppa estrazione, prova meno. / senza tempo |
| `suggestWhyTime(time)` | No taste noted: only the time is read, {time}. | Nessun giudizio sul gusto: guardo solo il tempo, {time}. |
| `suggestWhyNothing(hasTime)` | Normal time and no fault noted: brew it the same way and say how it was. / Nothing to read yet: brew it the same way and say how it was. | Tempo nella norma e nessun difetto segnato: rifalla uguale e dimmi com'era. / Ancora niente da leggere: rifalla uguale e dimmi com'era. |
| `suggestWhySteepLonger(seconds)` | Sour or watery: in immersion the simplest lever is time. {seconds} s more, same grind. | Aspra o vuota: in infusione la leva più semplice è il tempo. {seconds} s in più, stessa macinatura. |
| `suggestWhySteepFiner` | Sour or watery with a steep that is already long: grind finer. | Aspra o vuota con un'infusione già lunga: macina più fine. |
| `suggestWhySteepShorter(seconds)` | Bitter or flat: steep {seconds} s less before filtering. | Amara o piatta: {seconds} s di infusione in meno prima di filtrare. |
| `suggestWhySteepWeaker` | Bitter with a steep that is already short: it is probably the strength, use more water. | Amara con un'infusione già corta: probabilmente è la forza, metti più acqua. |
| `suggestNoteSlope(seconds)` | From your brews: each click changes the time by about {seconds} s. | Dalle tue estrazioni: ogni scatto cambia il tempo di circa {seconds} s. |
| `suggestNoteRatioEdge(ratio)` | The ratio {ratio} is already at the edge of the usual range, so the grind changes instead. | Il rapporto {ratio} è già al limite della fascia usuale, quindi cambia la macinatura. |
| `suggestNoteHardWater(value)` | Your water has a lot of bicarbonate ({value} mg/L): it dulls acidity and fruit. A softer water can help. | La tua acqua ha molti bicarbonati ({value} mg/L): spengono acidità e frutta. Un'acqua più dolce può aiutare. |
| `suggestTimesTitle(style)` select immersion/other | Steep times / Total times | Tempi di infusione / Tempi totali |
| `suggestBandGeneric(range)` / `suggestBandPersonal(range)` | Target {range} / Your target {range}, from your best cups | Obiettivo {range} / Il tuo obiettivo {range}, dalle tue tazze migliori |
| `suggestTrialsTitle` | Trials | Prove |
| `suggestScoreUp` | better than the previous one | meglio della precedente |
| `suggestEmptyTitle` / `suggestEmptyMessage` | No trials yet / Brew this coffee with a filter method, then come back: you will get one thing to change. | Ancora nessuna prova / Fai un'estrazione di questo caffè con un metodo filtro e torna qui: ti suggerisco una cosa da cambiare. |
| `suggestNoStyleTitle(method)` / `suggestNoStyleMessage(method)` | No suggestions for {method} yet / Suggestions work for filter methods. Choose how {method} brews in its settings. | Ancora nessun suggerimento per {method} / I suggerimenti valgono per i metodi filtro. Scegli come estrae {method} nelle sue impostazioni. |
| `suggestOpenMethod` | Open the method | Apri il metodo |
| `suggestHelpTitle` | How suggestions work | Come funzionano i suggerimenti |
| `suggestHelpHow` | The page reads your latest brew of this coffee with this method: how it tasted (your rating, flavour notes or "How was it?") and how long it took. It proposes one change for the next brew, so you can taste what that change does. | La pagina legge la tua ultima estrazione di questo caffè con questo metodo: com'era il gusto (il voto, le note della ruota o "Com'era?") e quanto è durata. Propone una sola cosa da cambiare alla prossima, così senti cosa fa quel cambiamento. |
| `suggestHelpStyles` | Flow-through methods (V60, Chemex…): the total time is a result; it tells how the water ran through the coffee and is read together with the taste. Immersion methods (French press, AeroPress…): the steep time is a choice, so it is one of the levers. | Metodi a caduta (V60, Chemex…): il tempo totale è un risultato; dice come l'acqua è passata nel caffè e si legge insieme al gusto. Metodi a infusione (French press, AeroPress…): il tempo di infusione è una scelta, quindi è una delle leve. |
| `suggestHelpPersonal` | After a few rated brews, the time and strength of your best cups replace the general ranges. Your brews also tell how much one click changes the time. | Dopo qualche estrazione con il voto, il tempo e la forza delle tue tazze migliori prendono il posto delle fasce generali. Le tue estrazioni dicono anche quanto uno scatto cambia il tempo. |
| `suggestHelpConfidence` | Confidence is high when studies and your numbers agree, medium when studies or common practice support it, low when it comes from barista experience with no study yet. | L'affidabilità è alta quando studi e numeri tuoi sono d'accordo, media quando la sostengono gli studi o la pratica comune, bassa quando viene dall'esperienza dei baristi e non c'è ancora uno studio. |
| `suggestHelpLimits` | The ranges are starting points: your taste decides. | Le fasce sono punti di partenza: decide il tuo gusto. |
| `suggestHelpStudies` | Studies | Studi |
| `quickTasteTitle` | How was it? | Com'era? |
| `quickTasteField` | How was it | Com'era |
| `quickTasteLabel(taste)` select | Sour / Bitter / Weak / Flat / Good | Aspra / Amara / Vuota / Piatta / Buona |
| `quickTasteHint(taste)` select | Stings like an unripe lemon, little sweetness / Bitterness that lingers, dries the mouth / Watery, gone at once / No faults but dull / Balanced, you would brew it again | Punge come limone acerbo, poca dolcezza / Amaro che resta, secca la bocca / Acquosa, sparisce subito / Senza difetti ma spenta / Equilibrata, la rifaresti |
| `quickTasteNone` | Not set | Non indicato |
| `brewAgainChange(change)` | This time: {change} | Questa volta: {change} |
| `methodStyleLabel` | Suggestions: how it brews | Suggerimenti: come estrae |
| `methodStyleOption(style)` select percolation/immersion/other | Flow-through / Immersion / None | A caduta / Infusione / Nessuno |
| `methodStyleHelp` | Flow-through: water runs through the coffee (V60, Chemex). Immersion: the coffee steeps in the water (French press, AeroPress). | A caduta: l'acqua passa nel caffè (V60, Chemex). Infusione: il caffè resta in acqua (French press, AeroPress). |
| `csvColumn` + `quickTaste` | How was it | Com'era |

Copy rules: Italian uses "estrazione" (feminine: "Rifalla"), "Blooming", never "Pre-infusione"; "Percolazione" is
not used for the family. Time placeholders are preformatted strings ("2:10 (obiettivo 2:30–3:30)").

---

## 7. Handedness, thumb zone, offline, edge cases
- Card actions: `HandedButtonBar` (primary at the hand anchor, stacks when narrow). Empty-state button: `HandedAlign`.
  Lightbulb and "?" are app-bar icons (top, like Sync/filter): not handed. Sheet tiles are full width.
- `Spacing.edgeSafe` respected by the kit pieces; nothing new at the edges.
- Offline: everything local; no network file touched (network guard test unchanged).
- Archived/hidden method or grinder: still read; the page works.
- A brew without a bag: no lightbulb on its detail.
- Opening from an older brew's detail: the page reads the newest trial of that set + method (the card says what
  to change next, not what was wrong with the older brew).
- The engine never throws on odd data (dose ≥ 1 by rule; missing values skip their rule). Unknown stored
  `quickTaste` / `brewStyle` text reads as null and is kept.
- Large text: the chart keeps its fixed height; headline and why wrap.

---

## 8. Acceptance criteria
1. Brew detail of a brew with a coffee shows the lightbulb where ↻ was; ⋮ still has "Rifai questa estrazione".
   Coffee detail shows the lightbulb after the star. Both open the page for that set + method.
2. For each row of §3.6/§3.7 and each case of §3.11 the page shows the matching headline, dial line, why, chip.
3. Unrated newest trial: "Com'era?" opens once; tapping "Aspra" saves it, the card updates without leaving.
4. "Rifai così" opens the brew form pre-filled like Brew again, with the change applied (e.g. clicks 24, or water
   265 g, or 89 °C) and the line "Questa volta: …"; saving creates a normal brew.
5. The method form offers the style chips; a custom method set to "A caduta" gets suggestions; "Nessuno" shows the
   no-style state with "Apri il metodo".
6. Export v23 carries `quickTaste` and `brewStyle`; a v22 file imports with built-in styles filled; round trip is
   byte-identical; CSV has "Com'era" before "Voto"/"Overall".
7. `flutter analyze` clean; the tests of §9 pass; no new dependency.

---

## 9. Tests (Tommaso — new files only; lean: ~17 tests, table-driven)

Pure, written first against §3 (they compile once Sergio's types exist):
- `test/core/brew/dial_in_test.dart`
  - T1 `readTaste` table (§3.3 rows 0–6 + none; quick taste beats a rating).
  - T2 flow-through matrix: one table over §3.6 (reading × speed incl. no time) → change, reason, confidence.
  - T3 pre-rules: good beats a temperature out of band; temperature per roast key (`mediumLight` included) and
    slack; mixed-roast blend skips; EY low/high → grind high; strength (generic and personal) → ratio high.
  - T4 immersion table (§3.7) incl. the band clamps.
  - T5 grind: tasteStep (0–40/1 → 2; 0–9/0.1 → 0.2; 1–11/1 → 1); no scale → words; parsed `grindSetting`; scale
    end → `scaleEnd` + low; slope → 2 steps; slope against the taste → ignored; no taste reading (`timeFast`) →
    slope ignored, 1 step; `applySuggestion` writes both `grindClicks` and a `grindSetting` equal to `from`.
  - T6 ratio guards (1:20 "weaker" → coarser + `ratioEdge`; missing water → grind low), pours rule only when the
    tuning has pours, hard-water note only for bitter/flat.
  - T7 targets: < 4 rated → generic; favourites at dose ±2 g → personal band; dose shift clamp ±10 g.
  - T8 the 16 cases of §3.11 (one test, one table).
  - T9 `applySuggestion`: clicks, grindSetting with comma, water vs beverage basis, temperature; others unchanged.
Data (after Sergio's step 1):
- `test/drift/app_database/migration_v22_v23_test.dart`: columns exist; built-in styles set; customs null;
  `updatedAt` unchanged.
- `test/core/export/suggestions_export_test.dart`: v22 fixture → built-in styles filled, `quickTaste` null; round
  trip with both fields (an unknown text value kept); import refuses a 33-char value; CSV header and localized
  value EN/IT, empty for unknown.
- `test/core/brew/quick_taste_test.dart`: `setQuickTaste` bumps `updatedAt`, a brew update keeps it, Brew again
  does not copy it, missing brew → `NotFoundException`.
Widgets (after the UI):
- `test/features/brew/suggestions_screen_test.dart`: (a) brew detail lightbulb + ⋮ Brew again, page card for a
  sour-fast V60 (headline, dial line, chip); (b) auto "Com'era?" → tap Aspra → card changes; (c) "Rifai così" →
  form values + "Questa volta" line; (d) empty states (no brews; method without style → Apri il metodo).
- `test/features/equipment/method_style_test.dart`: the chips save `brewStyle`; reset restores the default.

Existing tests broken by the change (CSV header list, schema version guards, brew detail ↻ finder, chart imports)
are fixed by the agent whose change broke them (Sergio; Dario for the chart move), not by Tommaso.

---

## 10. Task split and file ownership (no file has two owners)

### Dario — kit, strings, design doc (start first; strings unblock Sergio's UI)
| Files | Work |
|---|---|
| `lib/core/l10n/app_en.arb`, `app_it.arb` | every key of §6 with `@` descriptions |
| `lib/core/ui/icon_action_button.dart` | `const IconData suggestIcon = Icons.lightbulb_outline;` |
| `lib/features/stats/ui/charts/{bar_chart,chart_style,range_bar}.dart` → `lib/core/ui/charts/` (git mv) | move; `BarChart` gains `({double min, double max})? band` (drawn behind the bars in `ChartStyle.band`; the axis max covers `band.max`); `ChartStyle.band` colour |
| importers of the moved files: `features/stats/ui/**`, `features/share/ui/year_card.dart`, and test files that import them | import lines only (removes the year-card debt in ARCHITECTURE) |
| `docs/DESIGN.md` | kit entries (`suggestIcon`, chart `band`), the Suggestions page layout, quick taste sheet |

### Sergio — data, engine, export, screens
| Step | Files |
|---|---|
| 1 data | `lib/core/equipment/brew_style.dart` (new), `built_in_method.dart`, `brew_method_config.dart`, `methods_repository.dart`; `lib/core/brew/cup_taste.dart` (new), `brews_repository.dart`; `lib/core/rating/ratings_repository.dart`; `lib/core/db/tables/brews_table.dart`, `brew_methods_table.dart`, `app_database.dart` + generated `app_database.g.dart`, `app_database.steps.dart`, `drift_schemas/`, `test/drift/app_database/generated/` |
| 2 export | `lib/core/export/export_migrations.dart`, `row_checks.dart` (+ normalizer if needed), `brews_csv.dart`; `lib/core/sync/sync_targets.dart`; `data/README.md`; `test/fixtures/export/v22.json` (new fixture) |
| 3 engine | `lib/core/brew/dial_in_config.dart`, `dial_in.dart` (new) |
| 4 UI (after Dario's strings) | `lib/app/router.dart`; `lib/features/brew/data/suggestions_providers.dart` (new); `lib/features/brew/ui/suggestions/{suggestions_screen,suggestion_card,trial_list,suggestion_text,suggestions_help}.dart` (new); `lib/features/brew/ui/widgets/quick_taste_sheet.dart` (new), `widgets/brew_copied_line.dart`; `brew_detail_screen.dart`, `brew_form_screen.dart`, `brew_form.dart`; `lib/features/stock/ui/coffee_detail_screen.dart`; `lib/features/equipment/ui/method_form_screen.dart` |
| fixes | existing tests his change breaks |

### Tommaso — new test files of §9 only
T1–T9 first (from this spec), then data tests after Sergio's step 2, widget tests after step 4. Runs
`flutter test test/core/brew test/core/export test/drift test/features/brew test/features/equipment` while working;
the full suite once before Rita.

### After merge
Arturo: ARCHITECTURE (v23, layout lines for `dial_in*.dart`, `core/ui/charts/`, the moved-chart debt removed) and
PRODUCT. Carlo: CHANGELOG, ROADMAP.

---

## 11. Decisions to validate with the owner (summary)
1. Family names: IT "A caduta" / "Infusione", EN "Flow-through" / "Immersion" (DI6) — "Percolazione" already
   means the drawdown.
2. Built-ins with suggestions: V60, Chemex, Hoop (a caduta), AeroPress, French press (infusione); none for
   espresso, moka, siphon, cold brew (DI6). Custom methods choose in the method form (not in the mockups).
3. A cup read as good is never changed, even with the temperature out of range (DI8).
4. Confidence lowered where no study supports the rule: pours and temperature low, bitter + slow medium (DI9).
5. Quick taste wins over the rating when both exist (DI10).
6. Grind step from the grinder's scale, lower number = finer for every grinder (DI11; R24 adds the reversed dial switch, ADR-0063).
7. Custom methods like Kalita, Origami, Clever, batch brew use the family's general numbers until the user's own
   best cups set the target (DI7; case 9 of §3.11 changes from "finer" to "keep").
8. Steep time of immersion methods = the brew's total time (DI14).
9. "Com'era?" opens by itself once per visit; the explanation of "Buona" ("Equilibrata, la rifaresti") is ours
   (DI18, DI20).
10. "sul {grinder}" keeps the mockup's wording for every grinder name (e.g. "sul ZP6").
11. Lightbulb on the brew detail also for methods without a style (it opens the explanation) (DI22).

## 12. Out of scope
Espresso and cold-brew rules; suggestions in the compare screen, share card or Diary; a stored history of
suggestions; per-grinder "taste step" or direction fields; method numbers as a sync dataset; quick taste in the
rating reminder logic.

## 13. Deviations agreed during implementation
Coordinator decisions after Rita's review (2026-12-20):
1. **Time-only grind change = one step.** With no taste reading, `timeFast`/`timeSlow` move the grind by one
   grinder step (`tasteStep`: 2 clicks on a Comandante, "un po' più fine"), never by the personal slope. DI13 uses
   the slope only when it agrees with a taste direction, and the assistant makes "one small change at a time"; a
   bigger move needs a taste to justify it. Golden case 17 (§3.11); case 16 (sour) keeps 4 clicks.
2. **`applySuggestion` keeps the grind fields in agreement:** when a brew has both `grindClicks` and a numeric
   `grindSetting` equal to the value read (`from`), both get `to` (§3.10), so the form never shows a text and a dial
   that disagree; a text that says something else is left alone.
3. **`MethodDraft.keepBrewStyle`:** editing a method whose stored `brewStyle` is unknown to this app version (a
   later value, read as null) keeps the stored text unless the user touches the style chips; touching them writes
   the chosen style (or null). Same "unknown kept" rule as `burrType` (§1.1).
