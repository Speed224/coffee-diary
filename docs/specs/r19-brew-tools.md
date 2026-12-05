# R19 — Brew tools (spec)

Owner: **Arturo** · Owner round 2026-12-05 (competitor scan, mockups approved "ok a tutto") · Branch
`feat/r19-brew-tools` (off 3f78dec) · ADR-**0056** (voice coach channel), ADR-**0057** (maintenance reminders),
ADR-**0058** (schema and export v21) · Schema **v20 → v21** (one migration) · No new Dart or native dependency.
One manifest entry (`<queries>` for the text-to-speech service), no new permission.

Owner decisions: `docs/OWNER_DECISIONS.md` → "Feature round after the competitor scan (R19, 2026-12-05)" (binding).

Scope (all approved):
1. Brew again ("Rifai questa estrazione").
2. Coffee TDS and the computed extraction yield.
3. Compare two brews.
4. Voice coach for guided recipes (on-device, offline).
5. Maintenance reminders (every N days, or every N kg ground on a grinder).
6. "Il tuo anno" year-in-review card in Stats.
7. Grinder burr type and burr size.
8. Favourite coffee.
- A. Grind hint chips under "Grado di macinatura".
- B. Guided screen pour timeline bar.

Not in R19 (owner): freezer pause of the roast age ("non ancora"), dial-in assistant ("voglio pensarci meglio"),
Bluetooth scale, AI over the journal, gamification, online recipe sharing.

How each golden rule applies:
- **Offline:** everything is local. The voice uses only voices installed on the phone (ADR-0056); notifications are
  local (ADR-0017 channel). Nothing here opens a connection.
- **Reuse:**
  - Brew again is the brew form with a different start (one `BrewForm`, one pure start function).
  - Compare reuses the brew text helpers (`brewFieldValueText`, `grindValueText`, `brewRatioText`,
    `formatBrewDuration`, `waterLine`), `FieldPair`, `showPickSheet`.
  - TDS and the grind hints use ONE new hook on `BrewValuesFields` (`afterOf`); the grind hints are a `ChipsField`.
  - The voice says exactly what the now card says: one instruction function shared by the card and the voice.
  - Maintenance notifications use the existing `coffee_diary/reminders` channel and the reactive-service pattern of
    `RatingReminders`; its screens are `EntityListPage` + `FormPage`.
  - The year card uses the image share machinery (`ImageSharePreview` of R15) and the existing `StatsRepository`
    aggregates.
  - The pour timeline is the existing `BrewTimeline`, parametrized (no second strip widget).
  - Favourite filters extend `StockView` and `StatsFilter`; the burr size sheet is `showChoiceSheet` with `onCreate`.
- **Lightweight:** no package. Text-to-speech is an own ~150-line Kotlin + ~90-line Swift channel instead of
  `flutter_tts` (ADR-0056).
- **Exportable:** every new persisted field is in `data.json` v21 in the same change (§2). Two new settings
  (`guideVoice`, `stockFavoritesOnly`) travel with the settings.
- **Localized:** EN and IT (§5).
- **One-hand:** §6.
- **Metric:** grams, kilograms, millimetres, days, %.

## 0. Decisions (BT1–BT40)

"Owner" = binding owner decision (2026-12-05, incl. the approved mockups). "CD" = **coordinator/architect decision
(to validate)**.

### Brew again (1)
| # | Decision | Source |
|---|---|---|
| BT1 | A ↻ icon (`Icons.refresh`, tooltip "Brew again" / "Rifai questa estrazione") in the brew detail top bar, before Share. "Rifai questa estrazione" is also in the brew menu (diary row and detail ⋮, the same `brewActions`). | Owner |
| BT2 | It opens the **new brew form** prefilled from that brew: method, bag (BT3), recipe link, dose, water grams, Coffee in cup, temperature, grinder, grind setting / clicks / RPM, water. **Not copied:** rating, notes, time (`brewedAt`, every timer mark, and the pour / bloom grams, which ride on the timing), and TDS (BT4). | Owner (+ CD: what "time" covers) |
| BT3 | **Bag:** the same bag while it is active (not archived) with grams left (> 0). Otherwise the **newest** active bag of the same coffee with grams left (roast date newest first, then purchase date, then `createdAt`; nulls last), and one SnackBar says so. With none, the old bag stays selected (the picker already warns "overdrawn"; golden rule "warn, allow negative"). No bag → no bag. | Owner (switch) + CD (newest, none left) |
| BT4 | TDS is **not** copied: it is a measurement of that cup, like the rating. Copying it would show an extraction yield nobody measured. | CD |
| BT5 | A linked recipe still exists → the form links it and offers its plan grams (as picking it would, but the values stay the copied ones). A deleted recipe → no link. Archived method, grinder or water stay selected (pickers show the current one). | CD |
| BT6 | The prefilled form is not dirty: Back leaves without the discard prompt until the user changes something. | CD |

### TDS and extraction yield (2)
| # | Decision | Source |
|---|---|---|
| BT7 | New optional brew value **"TDS"** (%), 0.01–30.00, at most 2 decimals, next to "Caffè in tazza" in the brew form. It is a **brew-level column**, not a `BrewField` (it is a measurement after the brew, never a recipe value; ADR-0058). It shows whenever the brew form shows Coffee in cup (method config = data), or when the brew already has a TDS. | Owner (place) + CD (range, column) |
| BT8 | **Extraction yield** (EY) = TDS % × Coffee in cup g ÷ dose g, derived, never stored, one decimal. Ideal range **18–22 %** as data (`idealExtraction`). Under the TDS field: "Estrazione 20,1 % · ideale 18–22 %" live while typing; with TDS but no Coffee in cup: "Inserisci il caffè in tazza per calcolarla" (missing inputs are explained inline). | Owner |
| BT9 | Brew detail: tiles "TDS 1,38 %" and "Estrazione 20,1 % · ideale 18–22 %" right after the value tiles, before the ratio. Diary row subtitle: "EY 20,1 %" after the ratio, only when EY is computable. Out-of-range values are plain text (no colour, no judgement word). | Owner (tiles, row) + CD (no colour) |
| BT10 | CSV gains "TDS (%)" and "Extraction yield (%)" / "Estrazione (%)" right after "Coffee in cup (g)". Share card unchanged. | CD |

### Compare (3)
| # | Decision | Source |
|---|---|---|
| BT11 | "Confronta con…" / "Compare with…" in the brew menu (diary row and detail). It opens a pick sheet of the other brews, newest first, grouped "Same coffee" first then "Other brews", searchable (coffee, method, date). | Owner (entry) + CD (sheet) |
| BT12 | Compare screen: two columns, the brew you started from on the left (A), the picked one on the right (B). A header per column (date + coffee or method) opens that brew. Rows (label above, A and B side by side) only when at least one side has a value; **differing rows are tinted brown** (`secondary` at `StatusChip.fillAlpha`) and say "different" to screen readers. | Owner (tint) + CD (layout) |
| BT13 | Rows, in order: Coffee, Days from roast (brew day − roast date), Method, Recipe, Dose, Water grams, Coffee in cup, Ratio, TDS, Extraction, Temperature, Grinder, Grind setting, Water, Blooming, Pours (count), Total time, Percolazione (drawdown), Score, the five taste details, Flavours. Notes are not compared. "Different" = the two displayed texts differ. | CD |

### Voice coach (4)
| # | Decision | Source |
|---|---|---|
| BT14 | A speaker toggle in the guided screen's top bar (`volume_up` / `volume_off`, tooltips "Voice coach: on/off"). It is shown whenever the timer has a guided plan (before Start too). The same setting `guideVoice` (default off, exported) is a switch in Settings › Brewing. | Owner (toggle) + CD (setting, before Start) |
| BT15 | Each step is read **3 s before it starts** (`stepLead`), once. Steps already within 3 s when the run starts, resumes or skips are read at once; steps closer than 3 s to the previous one are read together with it in one utterance. Undo never repeats a step; Reset starts over. Pour ends are not read. | Owner (3 s) + CD (rest) |
| BT16 | What is read = the now card's instruction for that step, with grams spoken ("Versa 105 grammi", "Ruota", the note text, "Fine percolazione"). One function builds the card text and the spoken text. | CD |
| BT17 | System text-to-speech, **offline voices only**, in the **app language** (not the system language). Own channel `coffee_diary/speech` (ADR-0056). | Owner (offline) + CD (app language, channel) |
| BT18 | No offline voice for the app language → turning the voice on shows "Nessuna voce italiana offline sul telefono…" with "Impostazioni" (Android: opens the text-to-speech settings) and the switch stays **off**. If the voice disappears later, the guided screen says so once and stays silent. No engine at all → "La sintesi vocale non è disponibile su questo telefono." | CD |
| BT19 | Audio: the voice follows the **media volume** and ducks other audio while speaking; it speaks in silent mode too (the user turned it on explicitly). Timer cues (vibration, sound) are unchanged and still play. Pause stops speech; leaving the screen releases the engine. | CD (to validate on device) |

### Maintenance (5)
| # | Decision | Source |
|---|---|---|
| BT20 | Settings › Equipment › **"Manutenzione"** / "Maintenance": a list of items, `+` to add (handed), tap to edit. | CD (place) |
| BT21 | An item: name (required, ≤ 60 chars, hint "es. Pulizia macine"), **every N days** (1–3650) **or every N kg ground** (0.1–1000 kg, 1 decimal) — exactly one, grinder (required for kg, optional for days), "Ultima volta" (default today, no future days). | Owner (kinds) + CD (limits) |
| BT22 | **Grams ground** = Σ dose of the brews made with that grinder **after** `lastDoneAt` (recipes and removals do not count). Derived, never stored. | Owner (rule) |
| BT23 | **"Fatto oggi"** / "Done today" sets `lastDoneAt` = now. One SnackBar "Pulizia macine: fatto oggi" with Undo (back to the previous value). Due rows show it as a button; every row has it in its menu. | Owner (Fatto oggi) + CD (where, undo) |
| BT24 | **Due:** days → on local day `lastDone day + N`; kg → at the brew that reaches N kg. The **notification** comes at the first **09:00 local** at or after the due moment, once per cycle; tap opens the Maintenance list. In-app the list shows "Da fare" rows first. | Owner (notification) + CD (09:00, once) |
| BT25 | Notifications obey the `notifications` master switch; the permission is asked after the first item is saved (as after the first brew). Deleting an item or "Fatto oggi" cancels its pending and delivered notification. | CD |
| BT26 | A past day picked in "Ultima volta" counts as the **end** of that local day (that day's brews came before the cleaning); today counts as now. | CD |
| BT27 | Deleting a grinder deletes its maintenance items (cascade). No history of past "done" events (only the last). | CD |

### Year in review (6)
| # | Decision | Source |
|---|---|---|
| BT28 | Stats shows an **"Il tuo anno"** card at the top: the current year only in **December**, past years with brews **always**. It shows the latest available year and opens the preview. | Owner |
| BT29 | The card image (share-card size, Carta light/dark, transparent PNG outside the card, theme toggle at the bottom) holds: "Il mio 2026 in caffè", brews, kg of coffee, coffees tried, origin countries, most used method, most brewed coffee, best rated coffee (≥ 2 rated brews), average score, busiest month, a 12-bar month strip, and the year's spend with cost per cup (as in the approved mockup "Spesa: 186 € · 0,45 € a tazza"; only when bag prices exist, same cost-per-cup rule as the Stats card). Values that do not exist are left out. | Owner (card, incl. spend) + CD (rest of content) |
| BT30 | Stats filters and the period do **not** apply: it is the whole calendar year (local). Year chips in the preview when more than one year is available. | CD |

### Grinder burrs (7)
| # | Decision | Source |
|---|---|---|
| BT31 | Grinder form: "Macine" chips **Coniche / Piatte / A lame** (single, can be cleared) and "Diametro macine" from the list **38, 39, 40, 47, 48, 54, 58, 63, 64, 71, 74, 80, 83, 98 mm** or typed (10–150 mm, whole). | Owner |
| BT32 | Blade grinders have no burr size: the field hides and Save stores null. The grinder list subtitle adds "Piatte · 64 mm". | CD |
| BT33 | Stored as text (`conical`, `flat`, `blade`, unknown kept and shown as unset) + integer mm. The `grinders` sync target gains both fields (record schema 2); no grinder dataset is added in R19. | CD (ADR-0058) |

### Favourite coffee (8)
| # | Decision | Source |
|---|---|---|
| BT34 | A **coffee** (never a bag) can be a favourite: star toggle in the coffee detail top bar (`star` / `star_border`, tooltips "Aggiungi ai preferiti" / "Togli dai preferiti"). | Owner |
| BT35 | Star colour **brown** (`secondary`), never amber. A small filled star sits right after the coffee name in the Stock card and in the brew form's bag rows (`LotChoiceRow`, sheet and field). | Owner |
| BT36 | **"Preferiti"** filter: Stock filter sheet (`stockFavoritesOnly`, remembered and exported like the other Stock filters) and Stats filter sheet (in memory, like the other Stats filters). | Owner |
| BT37 | Brew form bag picker: bags of favourite coffees first, then the current order (`sortLotChoices`); "No bag" stays first. | Owner |
| BT38 | Favourite is not in the coffee link / QR (personal, like notes), not in the CSV. | CD |

### A. Grind hints, B. Pour timeline
| # | Decision | Source |
|---|---|---|
| BT39 | **A.** Under "Grado di macinatura": chips "Già usati con questo caffè" with the settings used before with the same **coffee** (any bag) and the same **grinder**, at most **4**, each with the **average** score of its rated brews ("15 · 7,5/10"), best first; unrated ones after, newest first. A tap fills setting, clicks and RPM; the chip matching the current values shows selected. Hidden without a coffee, a grinder or history. The brew being edited is left out. | Owner + CD (4, average) |
| BT40 | **B.** The guided strip under the timer becomes a pour timeline: **done** segments green (`tertiary`), the **current** one lighter (`tertiary` at half), the ones to come faded neutral, a **now line in espresso ink** (`onSurface`, taller than the strip), **target grams above** each pour and the Blooming water. Strip 10 dp. Overlapping labels: the one nearer now wins. | Owner + CD (sizes) |

## 1. Data model — schema v21 (ADR-0058, ADR-0057)

### 1.1 Columns and table

`lib/core/db/tables/brews_table.dart`, after `beverageGrams`:

```dart
/// Total dissolved solids of the cup in percent (0.01-30, <= 2 decimals; v21,
/// ADR-0058). A measurement, never a recipe value; null = not measured.
RealColumn get tdsPercent => real().nullable()();
```

`lib/core/db/tables/coffees_table.dart`, after `labelColor`:

```dart
/// Marked as a favourite by the user (v21, ADR-0058).
BoolColumn get favorite => boolean().withDefault(const Constant(false))();
```

`lib/core/db/tables/grinders_table.dart`, after `rpmMax`:

```dart
/// Burr type: a `BurrType` name (`conical`, `flat`, `blade`); unknown names are
/// kept and shown as unset; null = not set (v21, ADR-0058).
TextColumn get burrType => text().nullable()();

/// Burr diameter in whole millimetres, 10-150; null for blade grinders.
IntColumn get burrSizeMm => integer().nullable()();
```

`lib/core/db/tables/maintenance_items_table.dart` (new):

```dart
/// A maintenance reminder: every N days or every N grams ground (ADR-0057).
@DataClassName('MaintenanceItem')
@TableIndex(name: 'maintenance_items_grinder', columns: {#grinderId})
class MaintenanceItems extends Table with EntityColumns {
  /// What to do, e.g. "Pulizia macine"; trimmed, 1-60 characters.
  TextColumn get name => text()();

  /// The grinder; required with [intervalGrams]. Deleted with the grinder.
  TextColumn get grinderId => text().nullable().references(
    Grinders, #id, onDelete: KeyAction.cascade)();

  /// Every N days (1-3650); exactly one of the two intervals is set.
  IntColumn get intervalDays => integer().nullable()();

  /// Every N grams ground (100-1,000,000, a multiple of 100 = 0.1 kg).
  IntColumn get intervalGrams => integer().nullable()();

  /// When it was last done (UTC instant).
  DateTimeColumn get lastDoneAt => dateTime()();
}
```

`AppDatabase`: add `MaintenanceItems` to `tables` (after `Grinders`), `latestSchemaVersion = 21`, run
`dart run drift_dev make-migrations` (new `drift_schemas/app_database/drift_schema_v21.json`, regenerated
`app_database.steps.dart`), then **one** step:

```dart
from20To21: (m, schema) async {
  // R19 (ADR-0057, ADR-0058): TDS, favourite coffee, grinder burrs,
  // maintenance reminders.
  await m.addColumn(schema.brews, schema.brews.tdsPercent);
  await m.addColumn(schema.coffees, schema.coffees.favorite); // NOT NULL DEFAULT 0
  await m.addColumn(schema.grinders, schema.grinders.burrType);
  await m.addColumn(schema.grinders, schema.grinders.burrSizeMm);
  await m.create(schema.maintenanceItems);
  await m.create(schema.maintenanceItemsGrinder);
},
```

### 1.2 Rules (pure Dart, one place each)

| File | API | Rule |
|---|---|---|
| `lib/core/brew/extraction.dart` (new) | `const double tdsMin = 0.01, tdsMax = 30; const int tdsDecimals = 2;` `const idealExtraction = (min: 18.0, max: 22.0);` `double? checkTds(double? tds)` (throws `ArgumentError`/`RangeError`; uses `checkDecimals` from `core/utils/numbers.dart`); `double? extractionYield({double? tds, double? beverage, double? dose})` = `tds * beverage / dose`, null when any is missing or dose ≤ 0 | The only TDS rule and the only EY formula (form, detail, diary, compare, CSV). |
| `lib/core/equipment/grinder_burrs.dart` (new) | `enum BurrType { conical, flat, blade }`; `BurrType? burrTypeOf(String? stored)` (unknown → null); `const List<int> burrSizesMm = [38, 39, 40, 47, 48, 54, 58, 63, 64, 71, 74, 80, 83, 98];` `const int minBurrSizeMm = 10, maxBurrSizeMm = 150;` `void checkGrinderBurrs(String? type, int? sizeMm)` | Type null or 1–32 chars; size null or 10–150; `blade` + size → `ArgumentError`. Repository, import, sync, form. |
| `lib/core/maintenance/maintenance_rules.dart` (new) | `const maxMaintenanceNameLength = 60;` `({String name, int? days, int? grams}) checkMaintenance({required String name, int? intervalDays, int? intervalGrams, String? grinderId})` | Name trimmed 1–60; exactly one interval; days 1–3650; grams 100–1,000,000 and `% 100 == 0`; grams need a grinder. `ArgumentError`/`RangeError`. |
| `lib/core/maintenance/maintenance_math.dart` (new) | see §3.5.1 | Due, ground grams, notify time. Pure. |

`BrewValues` is **unchanged** (TDS is not a recipe value). `BrewDraft` gains `final double? tdsPercent;`;
`BrewsRepository.create/update` run `checkTds` and write it. Update keeps a stored TDS unless the draft changes it
(the form always sends the field's value, so clearing it stores null). `Brew` row exposes `tdsPercent` (drift).

`CoffeesRepository.setFavorite(String id, bool favorite)`: one column + `updatedAt`; `NotFoundException` when
missing. The coffee form does not touch `favorite` (its update writes the other columns only).

`GrinderDraft` gains `burrType` (`BurrType?`) and `burrSizeMm`; `GrindersRepository.insert/update` run
`checkGrinderBurrs` and store `burrType?.name`. An update keeps an unknown stored type when the form did not
change the chips (`burrTypeOf` null + untouched → keep the stored text).

## 2. Export and import — v21 (golden rule 4, ADR-0058)

| File | Change |
|---|---|
| `lib/core/export/export_tables.dart` | New entry `ExportTable<MaintenanceItem>(key: 'maintenanceItems', …, check: checkMaintenanceItemRow, columnNormalizers: {'name': trim})` **right after `grinders`**; `exportReferences['maintenanceItems'] = {'grinderId': 'grinders'}`. `lastDoneAt` is an instant (not in `dateOnlyColumns`). |
| `lib/core/export/row_checks.dart` | `checkMaintenanceItemRow` = `checkMaintenance(...)`; `checkBrew` adds `checkTds(row.tdsPercent)`; `checkGrinder` adds `checkGrinderBurrs(row.burrType, row.burrSizeMm)`. Failure = `invalidData`. |
| `lib/core/export/export_migrations.dart` | `20: _v20To21, // v21: coffees.favorite (false in v20), brews.tdsPercent, grinders.burrType/burrSizeMm (null), maintenanceItems (none); ADR-0058` — sets `favorite: false` on every coffee row that lacks it; everything else is absent = null / no rows. |
| `lib/core/export/brews_csv.dart` + `csvColumn` | Two columns after the yield: `tdsPercent` ("TDS (%)", 2 decimals) and `extractionYield` ("Extraction yield (%)" / "Estrazione (%)", 1 decimal, derived). |
| `lib/core/sync/sync_targets.dart` | `grinders`: `schemaVersion: 2`, fields + `'burrType', 'burrSizeMm'`. Records of schema 1 read as before (absent = null). |
| `data/README.md` | `grinders` row: "schema 2 adds burrType (`conical`, `flat`, `blade`), burrSizeMm (10–150, none for blade)". |
| `test/fixtures/export/v20.json` | A v20 export (Tommaso): at least 2 coffees, 2 grinders, 3 brews, 1 lot withdrawal. |

- `data.json` array order becomes: `catalogItems, coffees, coffeeCatalogItems, lots, lotWithdrawals, grinders,
  maintenanceItems, waters, brewMethods, recipes, brews, ratings, ratingFlavorTags, syncSources, syncRecords`.
- Key order follows the drift column order: `coffees … labelColor, favorite`; `grinders … rpmMax, burrType,
  burrSizeMm, sortOrder, archived`; `brews … beverageGrams, tdsPercent, waterTempC …`;
  `maintenanceItems: id, createdAt, updatedAt, name, grinderId, intervalDays, intervalGrams, lastDoneAt`.
  The round-trip test pins it.
- **Merge** (generic path, no new code): rows upsert by id, strictly newer `updatedAt` wins, ties keep the device.
  `favorite` rides on the coffee row, `tdsPercent` on the brew row, burrs on the grinder row (toggling the star
  bumps the coffee's `updatedAt`). Maintenance items merge by id; "Fatto oggi" bumps `updatedAt`, so the latest
  "done" wins. No tombstones (a deleted item comes back from an older file, as every entity).
- **Replace / local reset:** `deleteAllRows` covers the new table through the registry; the maintenance service
  cancels its notifications when the list empties (§3.5.3).
- **Settings:** two new keys, no migration: `guideVoice` (bool, default false) and `stockFavoritesOnly` (bool in
  `StockView`, default false). Unknown/missing → default (`fromJson` never throws).
- **Not exported (derived):** extraction yield, grams ground, due state, notification time, grind hints, year card.
- **Coffee link / QR:** unchanged (favourite does not travel). **Found-backup summary:** unchanged.
- `schemaVersion` 21 = DB version. A v21 file is refused by older apps ("update the app"), as every bump.

## 3. Features and UI

Kit widgets named here live in `lib/core/ui/` unless a path is given. "Reuse" = the existing widget, extended
only by the parameter listed.

### 3.1 Brew again — files: `core/brew/brew_defaults.dart`, `features/brew/ui/brew_form_screen.dart`, `brew_form.dart`, `brew_actions.dart`, `brew_detail_screen.dart`, `app/router.dart`

- Route: `AppRoutes.brewAgain(id)` = `/brews/new?from=<id>` on the existing `brewNew` route
  (`state.uri.queryParameters['from']`). The home-screen shortcut keeps `/brews/new`.
- Pure start (next to `chooseBrewDefaults`):

  ```dart
  /// What "Brew again" starts from (BT2-BT5); [bagSwitched] = the newest bag
  /// of the coffee replaced a finished one.
  typedef BrewAgainStart = ({String methodId, String? lotId, String? recipeId,
    BrewValues values, String? waterId, bool bagSwitched});

  BrewAgainStart brewAgainStart(BrewEntry source, List<LotChoice> choices,
      List<Recipe> recipes);
  ```

- `BrewFormScreen({brewId, fromBrewId})`: with `fromBrewId` it waits for that entry (missing → `leaveMissing`), calls
  `brewAgainStart`, and passes `initialRecipeId` + `initialValues` to `BrewForm` (new optional params; the edit path
  keeps reading `entry`). `BrewForm` with `initialRecipeId` links it and calls `_link.offerPlan(recipe.plan)` +
  `_syncGuide()` without `_values.load(recipe.values)`. `bagSwitched` → one SnackBar `brewAgainBagSwitched` after
  the first frame.
- `brewActions` gains, after Edit (and Rate/Share in the diary): `EntityAction(icon: brewAgainIcon, label:
  l10n.brewAgain, …)` and `EntityAction(icon: Icons.compare_arrows, label: l10n.brewCompareWith, …)`. The detail
  top bar adds `IconButton(icon: Icon(brewAgainIcon), tooltip: l10n.brewAgain)` before Share. `brewAgainIcon =
  Icons.refresh` lives next to `rateIcon` (`core/ui/icon_action_button.dart`).

### 3.2 TDS and extraction yield — `core/equipment/brew_values_fields.dart`, `features/brew/ui/brew_form.dart`, `brew_detail_screen.dart`, `core/brew/brew_labels.dart`

- **Kit hook (Dario):** `BrewValuesFields` gains
  `final Widget? Function(BrewField field, BrewValues values)? afterOf;` — a widget placed right after that field's
  control (null = nothing). The recipe form passes none. Used by TDS (after `beverage`) and the grind hints (after
  `grindSetting`, §3.8). No other change to the widget.
- **Form (Sergio):** a form-owned `TextEditingController _tds` (initial = stored TDS formatted with `0.##`). After
  `beverage`: `NumberField(label: l10n.fieldTds, controller: _tds, decimals: tdsDecimals, min: tdsMin, max: tdsMax,
  suffixText: '%', helperText: …)` inside a `ListenableBuilder` on `_tds` so the helper is live. Helper:
  EY computable → `l10n.brewExtractionValue(ey, 18, 22)`; TDS typed but no Coffee in cup →
  `l10n.brewExtractionNeedsCup`; else none. When the form does not show Coffee in cup but the brew has a TDS
  (B11), the same field goes right after `BrewValuesFields`. `BrewDraft.tdsPercent` = parsed `_tds`.
  `FieldPair` is **not** used: Coffee in cup has its own helper (estimate) and a pair would squeeze both at text
  scale 2.
- **Detail:** after the `BrewField` tiles: `_tile(l10n.fieldTds, l10n.unitPercent(tds))` and
  `_tile(l10n.brewExtraction, l10n.brewExtractionValue(ey, 18, 22))`.
- **Diary:** `brewSubtitle` inserts `l10n.brewExtractionShort(ey)` after the ratio.
- Numbers through `formatFieldDecimal` / `NumberFormat('0.0', locale)` (comma in Italian).

### 3.3 Compare — `features/brew/data/brew_compare.dart` (new, pure), `features/brew/ui/brew_compare_screen.dart` (new), `brew_actions.dart`, `app/router.dart`

- Pick: `showPickSheet<BrewEntry>(options: diary minus this brew, labelOf: title + subtitle + date (search text),
  subtitleOf: brewSubtitle + date, groupOf: same coffee ? l10n.brewCompareSameCoffee : l10n.brewCompareOther,
  leadingOf: MethodIconView, searchable: true)`. Same coffee = `lot.coffeeId` equal (no bag → "Other"). No other
  brew → SnackBar `brewCompareNone`, no sheet. Then `push(AppRoutes.brewCompare(a, b))` =
  `/brews/:brewId/compare/:otherId`.
- Pure rows:

  ```dart
  /// One compared line; [differs] = the two texts differ (BT12-BT13).
  typedef CompareRow = ({String label, String? a, String? b, bool differs});

  List<CompareRow> compareBrews(AppLocalizations l10n, String locale,
      BrewEntry a, BrewEntry b, {RatingEntry? ratingA, RatingEntry? ratingB});
  ```

  Built only from existing text helpers (`brewFieldValueText`, `grindValueText`, `brewRatioText`,
  `formatBrewDuration`, `waterLine`, `methodLabel`, `ratingScoreOutOf`, catalog labels) plus `extractionYield`.
  Rows with both sides null are dropped.
- Screen: `Scaffold(AppBar(title: l10n.brewCompareTitle))`, `ListView` (lazy): a header `FieldPair` of two tappable
  column heads (date `yMMMd Hm` + `brewTitle`, `MethodIconView`), then per row: label (`labelMedium`,
  `onSurfaceVariant`) above `FieldPair(Text(a ?? '–'), Text(b ?? '–'))` in a container tinted `secondary` at
  `StatusChip.fillAlpha` with `Radii.field` when `differs`. Each row is one semantics node: "Dose: 15 g, 18 g,
  different" (`brewCompareRowSemantics`). Missing brew (deleted meanwhile) → `leaveMissing`.

### 3.4 Voice coach — ADR-0056

#### 3.4.1 Channel `coffee_diary/speech`
`lib/core/platform/speech.dart` (new):

```dart
/// Whether the phone can speak the app language offline (ADR-0056).
enum SpeechStatus { ready, noVoice, unavailable }

/// On-device text-to-speech, best effort (ADR-0056).
abstract interface class Speech {
  /// Picks an offline voice for [languageCode] ('en', 'it').
  Future<SpeechStatus> prepare(String languageCode);
  /// Speaks [text] now, dropping anything still queued.
  Future<void> speak(String text);
  Future<void> stop();
  Future<void> release();
  /// Opens the system text-to-speech settings; false when the platform has none.
  Future<bool> openSettings();
}
```

`ChannelSpeech` swallows `PlatformException`/`MissingPluginException` (→ `unavailable` / no-op), like `TimerCues`.
`speechProvider` is overridden by `FakeSpeech` in tests (records calls, scripted status).

Native contract (Sergio, ADR-0056 for details):
- **Android** `SpeechChannel.kt` (registered in `MainActivity.configureFlutterEngine`): one `TextToSpeech` created
  on `prepare` (async init → result), audio attributes `USAGE_ASSISTANCE_NAVIGATION_GUIDANCE` +
  `CONTENT_TYPE_SPEECH`, transient focus with ducking while an utterance plays. Voice = a `Voice` of the language
  with `!isNetworkConnectionRequired` and no `KEY_FEATURE_NOT_INSTALLED` (engine default first, then highest
  quality); none → `noVoice`; init error / no engine → `unavailable`. `speak` = `QUEUE_FLUSH`.
  `openSettings` = `com.android.settings.TTS_SETTINGS` (fallback `TextToSpeech.Engine.ACTION_INSTALL_TTS_DATA`).
  Manifest: `<queries><intent><action android:name="android.intent.action.TTS_SERVICE"/></intent></queries>`.
- **iOS** `SpeechChannel.swift`: `AVSpeechSynthesizer`; voice = `AVSpeechSynthesisVoice.speechVoices()` with that
  language prefix (enhanced quality first); none → `noVoice`. `AVAudioSession` `.playback`, mode `.voicePrompt`,
  options `[.duckOthers, .interruptSpokenAudioAndMixWithOthers]`, active while speaking, deactivated with
  `.notifyOthersOnDeactivation` on finish/cancel. `openSettings` → false.

#### 3.4.2 Dart side
- `lib/core/brew/guide_speech.dart` (new, pure):

  ```dart
  /// The steps of [g] to announce at [elapsedMs]: those not yet announced
  /// ([announced] = how many plan steps were) whose planned start (+ [shiftMs])
  /// is at most [lead] away. Returns them and the new count (BT15).
  ({List<RecipeStep> steps, int announced}) guideAnnouncements(GuidedPlan g,
      {required int elapsedMs, required int shiftMs, required int announced,
       Duration lead = stepLead});
  ```
  `stepLead` moves from `features/brew/ui/timer/brew_timer_types.dart` to `core/brew/guided_plan.dart` (one
  constant, imported by both).
- **One instruction function** (`lib/core/brew/guide_text.dart`, moved out of `guided_brew_view.dart`):
  `String guideStepInstruction(AppLocalizations l10n, RecipeStep step, {required String Function(double) grams})`
  — `_mainLine` / `_stepName` of the view call it with `unitGramsDecimal`; the voice with `guideSpokenGrams`
  (whole grams without decimals, else one decimal in the locale). The view's output is unchanged.
- `features/brew/ui/timer/guide_voice.dart` (new): `GuideVoice(speech, settings, l10n)` keeps `announced`;
  `update(BrewTimer t)` is called from `BrewForm._onEvent` for `started, resumed, stepSoon, stepDue, stepSkipped,
  undone, reset` (no own ticker): reset → `announced = 0`; pause → `stop()`; otherwise speaks the joined
  instructions (". ") of `guideAnnouncements`. Off, not guided, or status ≠ ready → nothing.
- Toggle: `FormPage` gains `List<Widget> appBarActions = const []` (kit, Dario). The brew form passes
  `GuideVoiceButton` when `_timer.guided`. Turning it on calls `prepare(locale)`; `noVoice` / `unavailable` →
  SnackBar (§5) with "Impostazioni" when `openSettings` is supported, and the setting is not saved as on.
- Settings › Brewing: `SettingTile<bool>(title: settingsGuideVoice, subtitle: settingsGuideVoiceHint, icon:
  Icons.record_voice_over_outlined)` with the same check.

### 3.5 Maintenance reminders — ADR-0057

#### 3.5.1 Math (`lib/core/maintenance/maintenance_math.dart`, pure)

```dart
/// Hour of the day (local) maintenance notifications come at.
const int maintenanceNotifyHour = 9;

/// The state of one item at [now] (local clock for days, instants for brews).
class MaintenanceStatus {
  final MaintenanceItem item;
  final double groundGrams;      // brews with the grinder after lastDoneAt (0 for days items)
  final DateTime? dueAt;          // instant it is/was due; null = not reached (kg)
  final DateTime? notifyAt;       // first 09:00 local >= dueAt
  final bool due;                 // now >= dueAt
  final double progress;          // 0..1+, days elapsed / N or grams / N
  final int? daysLeft;            // days items: due day - today (negative = overdue)
}

/// [brews] = (brewedAt, doseGrams) of the item's grinder after its lastDoneAt,
/// in time order.
MaintenanceStatus maintenanceStatus(MaintenanceItem item,
    List<({DateTime brewedAt, double doseGrams})> brews, DateTime now);
```

- Days: due day = `calendarDateUtc(lastDoneAt.toLocal())` + N days; `dueAt` = local midnight of that day;
  `notifyAt` = that day at 09:00 local. Day arithmetic on local calendar dates (`DateTime(y, m, d + n)`), never
  `add(Duration)` (DST).
- Kg: walk the brews summing doses; `dueAt` = `brewedAt` of the brew where the sum first reaches N; `notifyAt` =
  the first 09:00 local at or after it (07:30 → 09:00 same day; 10:00 → 09:00 next day).
- "Ultima volta" from the form (BT26): `lastDoneFromDay(DateTime dateOnly, DateTime now)` = now when the day is
  today, else local 23:59:59.999 of that day, as UTC.

#### 3.5.2 Repository (`lib/core/maintenance/maintenance_repository.dart`, new; the only writer)

```dart
Stream<List<MaintenanceStatus>> watchAll(DateTime Function() now);
Future<MaintenanceItem> insert(MaintenanceDraft d);
Future<void> update(String id, MaintenanceDraft d);
Future<void> delete(String id);
/// Sets lastDoneAt = now; returns the previous value (for Undo).
Future<DateTime> markDone(String id);
Future<void> setLastDone(String id, DateTime at);
```

`watchAll`: one `customSelect` of the items plus one query `SELECT grinder_id, brewed_at, dose_grams FROM brews
WHERE grinder_id IN (…kg items' grinders) AND brewed_at > ? ORDER BY brewed_at` (the earliest `lastDoneAt`),
`readsFrom: {maintenanceItems, brews}`; Dart splits per item and builds `MaintenanceStatus` (sorted: due first by
`dueAt`, then by `progress` desc, then name). Uses index `brews_grinder`. `MaintenanceDraft(name, grinderId,
intervalDays, intervalGrams, lastDoneAt)`; insert/update call `checkMaintenance`. Missing row → `NotFoundException`.
Providers in `lib/core/maintenance/maintenance_providers.dart`.

#### 3.5.3 Notifications (`lib/core/maintenance/maintenance_reminders.dart`, new)
Reactive service shaped like `RatingReminders` (injected scheduler, clock, `startTimer`), started where
`RatingReminders` is started:
- For every item with `notifyAt > now`: `scheduler.schedule(id: 'maintenance:<itemId>', at: notifyAt, title:
  maintenanceNotificationTitle, body: name (· grinder name), channelName: l10n.maintenanceChannelName,
  channelId: 'maintenance')` (same id replaces). Items whose `notifyAt` passed are not scheduled (delivered
  already, or shown as due in the list).
- Item gone, done (notifyAt moved), or `notifications` off → `cancel(id)` (pending **and** delivered).
- Re-syncs on the items stream, the settings and a timer at the next `notifyAt` (so a kg item crossing while the
  app is open is scheduled at once).
- `ReminderScheduler.schedule` gains `String channelId = 'rating_reminders'` (ADR-0057). Native: the channel id
  comes from the call (Android creates `maintenance` / "Maintenance" on first use); iOS `willPresent` returns
  `[.banner, .list, .sound]` for ids starting with `maintenance:` (rating ids keep `[]`).
- Tap: one dispatcher `notificationTapRoute(String id)` (`lib/app/router.dart`): `maintenance:` → push
  `AppRoutes.maintenance`; anything else → the rating route as today. `rating_reminder_host.dart` calls it.
- Permission: `scheduler.request()` after an item is saved while the `notifications` master switch is on (whatever
  the rating delay), not awaited (as the brew form does).

#### 3.5.4 Screens (`lib/features/equipment/ui/maintenance_screen.dart`, `maintenance_form_screen.dart`, new)
- Routes `/equipment/maintenance`, `/new`, `/:itemId/edit`; `_equipmentRows` gains `(Icons.build_outlined,
  settingsMaintenance, AppRoutes.maintenance)` after Waters.
- List: `EntityListPage(title, sections: [one section], emptyIcon: Icons.build_outlined, emptyTitle, emptyMessage,
  addLabel: maintenanceAdd, onAdd: push new)`. `EntityRow`: leading `Icon(grinderIcon)` with a grinder else
  `Icons.build_outlined`; title = name; subtitle = `[grinder name, every-label, state-label].join(' · ')` with
  state = `maintenanceDueIn(daysLeft)` / `maintenanceOverdue(-daysLeft)` / `maintenanceGround(ground, total)` (ground
  below 1 kg in grams, `unitGramsDecimal`, else `unitKilogramsDecimal` with 1 decimal; total in kg); trailing
  (due rows only) = `FilledButton.tonal(maintenanceDoneToday)`; actions: "Fatto oggi" (`Icons.check`), Delete
  (confirm). Tap = edit (no Edit in the menu).
- "Fatto oggi": `markDone` → `snack(context, maintenanceDoneSnack(name), action: SnackBarAction(commonUndo → setLastDone(previous)))`, one SnackBar.
- Form: `FormPage(guardDiscard: true)`: name `TextFormField` (hint `maintenanceNameHint`, max 60), "Ogni"
  `ChipsField<MaintenanceKind>` (Giorni / kg macinati, single, no none), `NumberField` (days int 1–3650, suffix
  "giorni"; or kg 0.1–1000, 1 decimal, suffix "kg"), `GrinderField` (required when kg: inline error
  `maintenanceGrinderRequired`), `DateField(label: maintenanceLastDone, value: today for a new item)`. Saving
  converts kg → grams (`(kg * 1000).round()`) and the day with `lastDoneFromDay`; an edit whose day is unchanged
  keeps the stored instant.

### 3.6 Year in review — `features/stats/data/year_review.dart`, `features/share/ui/year_card.dart`, `year_card_screen.dart` (new), `features/stats/ui/stats_screen.dart`

- `StatsRange yearRange(int year)` in `stats_period.dart`: 13 local month edges `DateTime(year, 1..13, 1)`,
  bucket `month`.
- `availableReviewYears(DateTime? firstBrewAt, DateTime now)`: years from the first brew's year to last year, plus
  `now.year` when `now.month == 12` and it has brews; newest first. Empty → no Stats card.
- `YearReview` (pure model) built from **existing** `StatsRepository` streams with `StatsFilter.none` and
  `yearRange(y)`: `watchTotals` (brews, grams, coffees, average), `watchGroups(coffee)` (most brewed, best rated
  with ≥ 2 rated), `watchGroups(method)`, `watchGroups(origin)` (count, custom origins included),
  `watchConsumption` (12 month bars, busiest month). Provider `yearReviewProvider.family<YearReview, int>`. No new
  SQL; if a number cannot come from these, it is left out (record the deviation here).
- Implementation notes (2026-12-05): `YearReview.from` also counts roasters (the card has a roasters tile); the
  most brewed coffee (`yearCardTopCoffee`) is not on Dario's card and is not computed; spend and cost per cup are
  `CupCost.of(totals)` of the year (priced brews only), shown together or not at all. ~~`availableReviewYears` lists
  every year from the first brew to last year without checking each one has brews (no new SQL). The card sits
  inside the Stats list, so it hides with the "no brews in this period/filters" state.~~ Superseded in the review
  round, see §10 R19-D3.
- Stats card (top of the Stats tab, above the summary tiles): `StatsCard` with title `yearCardTileTitle(year)`,
  one line `yearCardTileLine(brews, kg)` and a `TextButton` "Condividi" in `HandedAlign`; tap anywhere opens
  `/stats/year/<year>`.
- Preview: `YearCardScreen(year)` reuses `ImageSharePreview` (capture, Share, Save to Gallery / location), the
  preview frame and the bottom theme toggle of the share card (`card_preview_parts.dart`); year chips
  (`ChipsField(scroll: true)`) on top when > 1 year. `YearCard` (Dario) is drawn at the share card's logical
  size, Carta palette, `CoffeeMark` at the top, month strip with `ChartStyle` colours, `MethodIconView` for the
  top method; no text scaling (ADR-0030). File name `coffee-diary-year-<year>.png` (`export_names.dart`).

### 3.7 Grinder burrs — `features/equipment/ui/grinder_form_screen.dart`, `core/equipment/grinder_labels.dart`

- After the notes/before the click scale: `ChipsField<BurrType>(label: grinderBurrType, allowNone: true,
  labelOf: grinderBurrTypeName)`; then, unless `blade`: `PickerField(label: grinderBurrSize, value: '64 mm')`
  that opens `showChoiceSheet<int>(options: burrSizesMm ∪ {current}, labelOf: unitMillimetres, searchable: true,
  onCreate: parse whole mm 10–150 else the sheet's inline error grinderBurrSizeInvalid)` plus the field's clear
  button. Typed sizes are not added to the list (the list is data).
- `grinderScaleSummary` becomes `grinderSummary`: `[burr type name, "64 mm", click range, rpm range].join(' · ')`
  (one function; grinder list and picker subtitles use it).

### 3.8 Favourite coffee and grind hints

- **Kit (Dario)** `favorite_star.dart`: `FavoriteStar({double? size})` = filled `Icons.star_rounded` in
  `secondary`, size = the line's font size × text scaler, semantics `coffeeFavorite`; `FavoriteToggle(value,
  onChanged)` = app-bar `IconButton(isSelected, icon: star_border, selectedIcon: star (secondary), tooltip add /
  remove)`.
- Coffee detail app bar: `FavoriteToggle` first → `setFavorite`. Stock card name line: `Row([Flexible(name),
  if favourite FavoriteStar()])`. `LotChoiceRow` gains `favorite` (bool): line 1 = `Row([Flexible(MarqueeText),
  FavoriteStar])`; the star never scrolls; `lotChoiceLabel` adds "favourite" after the name.
- `StockView.favoritesOnly` (`stockFavoritesOnly`) + a `SwitchListTile(stockFilterFavorites)` after "low stock
  only" in `stock_view_sheets.dart`; counted by the filter badge; the Stock overview filters coffees with
  `favorite`. `StatsFilter.favoritesOnly` + `withFavorites(bool)` + `count`; `_coffeeWhere` adds `c.favorite = 1`
  (one place: groups, totals, consumption, times, bags bought, origins map). Stats filter sheet: a switch
  `statsFilterFavorites`.
- `sortLotChoices`: `favorite` desc first, then the existing keys.
- **Grind hints (A)** `lib/core/brew/grind_hints.dart` (pure):

  ```dart
  /// A grind used before with a coffee and grinder (BT39).
  typedef GrindHint = ({String? setting, double? clicks, int? rpm,
    double? averageScore, DateTime lastAt});

  List<GrindHint> grindHints(List<BrewEntry> diary, {required String coffeeId,
      required String grinderId, String? excludeBrewId, int max = 4});
  ```
  Groups by the stored triple (setting, clicks, rpm), skips brews with none of them; average of the rated brews'
  `overall`; rated by average desc then newest; unrated by newest.
  Brew form: `afterOf(BrewField.grindSetting)` → when the bag's coffee and the grinder are set and the list is not
  empty: `ChipsField<GrindHint>(label: brewGrindHintsLabel, options, selected: {the hint equal to the current
  values}, labelOf: grindValueText + (score ? " · ${brewGrindHintScore}"), onChanged: fill setting / clicks / rpm
  through `BrewValuesController`)`. No data query: the form already watches `diaryProvider`.

### 3.9 Pour timeline (B) — `features/brew/ui/widgets/brew_timeline.dart`, `guided_brew_view.dart`, `core/brew/guided_plan.dart`

- `BrewTimeline` gains `String? Function(TimingSegment s)? labelOf` (text above that segment, `labelSmall`
  tabular; `onSurface` for the segment holding now, else `onSurfaceVariant`; a label that would overlap the
  previous shown one is dropped unless nearer now, then the previous one is dropped). Height grows by one label
  line only when `labelOf` is set.
- With `nowMs` set (guided) the palette is: segments ending ≤ now `tertiary`; the one holding now `tertiary` α 0.5;
  later ones `outline` α 0.35; gaps and tail `outlineVariant`; cursor `onSurface`, 2 dp wide, extending 3 dp above
  and below the strip. The manual timer (no `nowMs`) is unchanged.
- Guided view: `stripHeight: 10`, `labelOf`: bloom pour → the plan's bloom grams; pour n → the plan's pour n grams
  (`unitGramsDecimal`); else null. Semantics label unchanged (`guideTimelineSummary`).

## 4. Acceptance criteria

### Brew again
1. Detail ↻ and the menu entry (diary and detail) open "New brew" with method, bag, recipe, dose, water grams,
   Coffee in cup, temperature, grinder, grind setting/clicks/RPM and water of the source; notes, TDS, timer marks
   and pour grams empty; rating none. Saving creates a new brew; the source is unchanged.
2. Source bag archived or at ≤ 0 g, and the coffee has another active bag with grams → the newest of those is
   selected and one SnackBar says so. No such bag → the old bag stays selected with its warning.
3. A linked guided recipe → the guided Start works as when the recipe is picked by hand; the values stay the
   copied ones. A deleted recipe → no link, values copied.
4. Back right after opening leaves with no discard prompt; after a change it prompts.

### TDS / EY
5. Methods with Coffee in cup show "TDS (%)" right after it; methods without it do not (unless the brew has a
   TDS). 1,38 → stored 1.38; 1,385 → inline error; 31 → range error.
6. Dose 15, cup 220, TDS 1,38 → helper and detail "Estrazione 20,2 % · ideale 18–22 %"; diary "EY 20,2 %". TDS
   without cup → "Inserisci il caffè in tazza per calcolarla"; no TDS → no EY anywhere.
7. Editing a brew keeps its TDS; clearing the field stores null. CSV has TDS (%) and the EY.

### Compare
8. "Compare with…" lists every other brew, same coffee first, searchable; picking opens the compare screen with
   A left, B right. With no other brew: a SnackBar, no sheet.
9. Rows with different texts are tinted brown and read "different"; equal rows are plain; rows empty on both sides
   are absent. Tapping a column head opens that brew. Deleting a compared brew elsewhere closes the screen.

### Voice coach
10. The speaker toggle shows while a guided recipe is linked; state survives restart and travels in the export.
11. With voice on and an offline voice: each step is spoken 3 s before its start (± one tick), once; a step at
    0:00 is spoken on Start; steps < 3 s apart are spoken in one utterance; Next step speaks what became due within
    3 s; Undo never repeats; Pause stops speech; Reset speaks again from the first step. Grams are spoken in words
    ("105 grammi"), Italian UI → Italian voice even with an English system language.
12. No offline voice for the app language (Android: only network voices, or language data missing) → turning on
    shows the message (+ Impostazioni on Android) and the switch stays off; nothing is spoken. Airplane mode
    changes nothing when a voice is installed.
13. Timer vibration/sound cues still play with the voice on. Leaving the screen releases the engine.

### Maintenance
14. Settings › Equipment › Maintenance: add "Pulizia macine", every 5 kg, Comandante, last done today; after brews
    of 18 g + 20 g with that grinder the row reads "Comandante · ogni 5 kg · 38 g di 5 kg" (from 1 kg: "3,2 kg di
    5 kg"). Brews with another
    grinder, recipes and removals do not count.
15. Days item every 30 days, last done 1 Nov → "tra N giorni" until 1 Dec, "da fare oggi" on 1 Dec, "scaduta da 2
    giorni" on 3 Dec; notification scheduled for 1 Dec 09:00 local (DST-safe).
16. Kg item crossed by a brew at 10:00 → notification next day 09:00; at 07:30 → same day 09:00. Tap opens the
    Maintenance list (cold and warm start). iOS shows it in the foreground too.
17. "Fatto oggi" (row button or menu) resets the counter, cancels the notification, shows one SnackBar; Undo
    restores the previous state and schedule.
18. Notifications switch off → nothing scheduled, pending ones cancelled. Deleting an item cancels its
    notification. Deleting the grinder deletes its items.
19. Form: kg without a grinder → inline error; name > 60 → error; future "Ultima volta" not selectable; a past day
    counts brews after that day only.

### Year card
20. In November 2026 with brews in 2025 and 2026 the Stats card offers 2025; in December it offers 2026 (and 2025
    in the preview chips). No brews in past years and not December → no card.
21. The preview shows the 2026 numbers equal to Stats with period = that year and no filters (brews, coffee used,
    average); light/dark toggle at the bottom; Share and Save produce a PNG with a transparent outside.
22. Values that do not exist are left out (no ratings → no best coffee and no average); nothing shows a price.

### Burrs
23. Grinder form: Coniche/Piatte/A lame chips, clearable; size list 38…98 mm, typed 70 accepted, 9 and 151
    rejected inline; Blade hides the size and saves null. List subtitle "Piatte · 64 mm · 0–40 clic".
24. A v1 synced grinder record still syncs; a schema 2 record with burrs builds a valid row; an edited burr makes
    a synced grinder "Yours".

### Favourites
25. Star in the coffee detail top bar toggles at once (brown); the Stock card and the picker rows show a small brown
    star after the name; bags remain un-starrable.
26. Stock "Preferiti" filter keeps only favourite coffees, counts in the badge, is remembered and exported; Stats
    "Preferiti" narrows every card and the map (in memory).
27. Bag picker: favourite coffees' bags first, then last used; "No bag" first.

### Grind hints / timeline
28. With coffee X and grinder G and past brews at 15 (8, 7), 16 (9), 14 (unrated): chips "16 · 9/10",
    "15 · 7,5/10", "14"; tapping fills the setting (and clicks/RPM); the matching chip shows selected; at most 4;
    other coffee or grinder → other chips; none → no row.
29. Guided screen: done segments green, current lighter, future faded, ink now line, grams above each pour and the
    bloom water, no overlap at 360 dp with 6 pours; manual timer strip unchanged.

### All
30. Migration v20 → v21 keeps every row (`favorite` false, new columns null, new table empty). Export → import
    (replace) → export is byte-identical with every new field set. The v20 fixture imports (favourite false, TDS
    and burrs null, no maintenance). Merge: newer `updatedAt` wins for coffees, brews, grinders, maintenance items.
31. EN and IT everywhere, no hard-coded strings; text scale 2 at 360 × 640: no overflow in the brew form (TDS,
    hints), compare, maintenance list/form, grinder form, year preview. `flutter analyze` clean; area tests pass;
    full suite once before review.

## 5. Strings (`app_en.arb` + `app_it.arb`, with `@` descriptions)

App terms kept: estrazione (brew), Caffè in tazza, Grado di macinatura, macinino, sacchetto, Blooming,
Percolazione. "Resa" is not used (the owner replaced it with "Caffè in tazza").

| Key | EN | IT |
|---|---|---|
| `brewAgain` | Brew again | Rifai questa estrazione |
| `brewAgainBagSwitched` | That bag is finished: using the newest bag of this coffee. | Quel sacchetto è finito: uso il più recente dello stesso caffè. |
| `brewCompareWith` | Compare with… | Confronta con… |
| `brewCompareTitle` | Compare brews | Confronta estrazioni |
| `brewCompareSameCoffee` | Same coffee | Stesso caffè |
| `brewCompareOther` | Other brews | Altre estrazioni |
| `brewCompareNone` | No other brew to compare yet. | Ancora nessun'altra estrazione da confrontare. |
| `brewCompareRowSemantics` (`label`, `a`, `b`, `differs` bool select) | {label}: {a}, {b}{differs, select, true{, different} other{}} | {label}: {a}, {b}{differs, select, true{, diversi} other{}} |
| `brewCompareDaysFromRoast` | Days from roast | Giorni dalla tostatura |
| `brewComparePourCount` | Pours | Versate |
| `fieldTds` | TDS | TDS |
| `unitPercent` (`value` String) | {value} % | {value} % |
| `brewExtraction` | Extraction yield | Estrazione |
| `brewExtractionValue` (`value`, `min`, `max` String) | {value} % · ideal {min}–{max} % | {value} % · ideale {min}–{max} % |
| `brewExtractionNeedsCup` | Enter Coffee in cup to calculate the extraction | Inserisci il caffè in tazza per calcolare l'estrazione |
| `brewExtractionShort` (`value`) | EY {value} % | EY {value} % |
| `csvColumn` + cases `tdsPercent`, `extractionYield` | TDS (%) · Extraction yield (%) | TDS (%) · Estrazione (%) |
| `guideVoiceOn` (tooltip) | Voice coach: on | Coach vocale: attivo |
| `guideVoiceOff` (tooltip) | Voice coach: off | Coach vocale: spento |
| `settingsGuideVoice` | Voice coach | Coach vocale |
| `settingsGuideVoiceHint` | Reads guided recipe steps aloud, 3 s before each one, with the phone's offline voice. | Legge ad alta voce i passi delle ricette guidate, 3 s prima di ciascuno, con la voce offline del telefono. |
| `guideVoiceMissing` (`language` select en/it) | No offline {language, select, it{Italian} other{English}} voice on this phone. Install one in the text-to-speech settings. | Sul telefono non c'è una voce {language, select, it{italiana} other{inglese}} offline. Installala nelle impostazioni della sintesi vocale. |
| `guideVoiceUnavailable` | Text-to-speech is not available on this phone. | La sintesi vocale non è disponibile su questo telefono. |
| `guideVoiceSettings` | Settings | Impostazioni |
| `guideSpokenGrams` (`grams` String) | {grams} grams | {grams} grammi |
| `guideSayPour` (`grams` String, spoken) | Pour {grams} | Versa {grams} |
| `guideSayBloom` (`grams` String, spoken) | Blooming, pour {grams} | Blooming, versa {grams} |
| `settingsMaintenance` | Maintenance | Manutenzione |
| `maintenanceAdd` | Add maintenance | Aggiungi manutenzione |
| `maintenanceNew` / `maintenanceEditTitle` | New maintenance / Edit maintenance | Nuova manutenzione / Modifica manutenzione |
| `maintenanceEmptyTitle` | No maintenance yet | Nessuna manutenzione |
| `maintenanceEmptyMessage` | Add reminders such as cleaning the burrs or descaling. | Aggiungi promemoria come la pulizia delle macine o la decalcificazione. |
| `maintenanceNameHint` | e.g. Clean the burrs | es. Pulizia macine |
| `maintenanceEvery` | Every | Ogni |
| `maintenanceKind` (select `days`, `kg`) | Days · kg ground | Giorni · kg macinati |
| `maintenanceDaysSuffix` | days | giorni |
| `unitKgSuffix` | kg | kg |
| `maintenanceGrinderRequired` | Pick the grinder that grinds them | Scegli il macinino che li macina |
| `maintenanceLastDone` | Last done | Ultima volta |
| `maintenanceDoneToday` | Done today | Fatto oggi |
| `maintenanceDoneSnack` (`name`) | {name}: done today | {name}: fatto oggi |
| `maintenanceEveryDays` (`days` int plural) | =1{every day} other{every {days} days} | =1{ogni giorno} other{ogni {days} giorni} |
| `maintenanceEveryKg` (`kg` String) | every {kg} kg | ogni {kg} kg |
| `maintenanceDueIn` (`days` int plural) | =0{due today} =1{due tomorrow} other{due in {days} days} | =0{da fare oggi} =1{domani} other{tra {days} giorni} |
| `maintenanceOverdue` (`days` int plural) | =1{1 day overdue} other{{days} days overdue} | =1{scaduta da 1 giorno} other{scaduta da {days} giorni} |
| `maintenanceGround` (`ground`, `total` String, units included) | {ground} of {total} | {ground} di {total} |
| `maintenanceNotificationTitle` | Maintenance due | Manutenzione da fare |
| `maintenanceChannelName` | Maintenance | Manutenzione |
| `maintenanceDeleteTitle` | Delete this maintenance? | Eliminare questa manutenzione? |
| `yearCardTileTitle` (`year` String) | Your year {year} | Il tuo anno {year} |
| `yearCardTileLine` (`brews` int, `kg` String) | {brews, plural, =1{1 brew} other{{brews} brews}} · {kg} kg | {brews, plural, =1{1 estrazione} other{{brews} estrazioni}} · {kg} kg |
| `yearCardHeading` (`year` String) | My {year} in coffee | Il mio {year} in caffè |
| `yearCardBrews` (plural) | =1{brew} other{brews} | =1{estrazione} other{estrazioni} |
| `yearCardKg` | kg of coffee | kg di caffè |
| `yearCardCoffees` (plural) | =1{coffee tried} other{coffees tried} | =1{caffè provato} other{caffè provati} |
| `yearCardCountries` (plural) | =1{origin country} other{origin countries} | =1{paese d'origine} other{paesi d'origine} |
| `yearCardTopMethod` | Most used method | Metodo più usato |
| `yearCardTopCoffee` | Most brewed coffee | Caffè più estratto |
| `yearCardBestCoffee` | Best rated | Il più apprezzato |
| `yearCardAverage` (`score` String) | Average score {score} | Voto medio {score} |
| `yearCardSemantics` | (one sentence with every value, like `shareCardSemantics`) | (idem) |
| `grinderBurrType` | Burrs | Macine |
| `grinderBurrTypeName` (select `conical`, `flat`, `blade`) | Conical · Flat · Blade | Coniche · Piatte · A lame |
| `grinderBurrSize` | Burr size | Diametro macine |
| `unitMillimetres` (`value` int) | {value} mm | {value} mm |
| `grinderBurrSizeInvalid` | Enter a size from 10 to 150 mm | Inserisci un diametro da 10 a 150 mm |
| `coffeeFavorite` (semantics) | Favourite | Preferito |
| `coffeeFavoriteAdd` / `coffeeFavoriteRemove` | Add to favourites / Remove from favourites | Aggiungi ai preferiti / Togli dai preferiti |
| `stockFilterFavorites` / `statsFilterFavorites` | Favourites | Preferiti |
| `brewGrindHintsLabel` | Used with this coffee | Già usati con questo caffè |
| `brewGrindHintScore` (`score` String) | {score}/10 | {score}/10 |

Reused: `fieldNotes`, `commonDelete`, `commonUndo`, `commonSaveError`, `catalogSearchOrAddHint`, `unitGramsDecimal`,
`unitKilogramsDecimal`, `ratingScoreOutOf`, `brewRatioLabel`, `brewField`, `recipeStepKind`, `shareCard*` (save
sheet, failures), `guideTimelineSummary`, `settingsSectionEquipment`.

## 6. Handedness, thumb zone, offline, edge cases

- **Handedness:** new primary actions are kit FABs only: Maintenance `+` (`EntityListPage` AddFab) and form Save
  (`FormPage`, floating, hidden with the keyboard). Top-bar icons (↻, star, speaker) are owner-approved secondary
  placements. Inline secondary buttons (year card "Condividi") use `HandedAlign`; "Fatto oggi" is a row trailing
  like the diary's Rate star. Year preview Share/Save use the share card's `HandedActionPair`. Every touch target
  keeps `Spacing.edgeSafe` through the kit; nothing per screen. Search in the compare sheet sits at the bottom
  (`showPickSheet`).
- **Offline:** all features work in airplane mode. The voice never asks for a network voice; Android voices that
  need the network count as missing.
- **Edge cases:**
  - Brew again on a brew whose method was archived/hidden: the method stays (MethodField shows the current one).
  - Brew again while another brew form is open: a normal `push` on top (the guard is the shortcut's only).
  - TDS on espresso (8–12 %) is in range; EY can exceed 30 % with odd inputs — shown as computed.
  - Compare of two brews with different methods: method-specific rows show "–" on one side and are tinted.
  - Voice: the app language changes while the guided screen is open → `prepare` again on the next toggle/open.
    Two guided steps with the same text in a row are both spoken. A note step longer than the engine limit
    (`TextToSpeech.getMaxSpeechInputLength`, ~4000 chars) cannot happen (notes ≤ 80 chars).
  - Maintenance: lastDoneAt in the future from an import (clock skew) → counts as "not due", progress 0. Changing
    the interval recomputes due and reschedules. A days item and its grinder archived: still notifies (CD).
    Reboot: pending alarms are lost until the app opens (ADR-0017); due rows still show.
  - Year card: a year with brews but no ratings, origins or methods data shows the parts it has; brews without a
    bag count in brews and kg but not in coffees/countries.
  - Burrs: stored unknown type from a newer file → chips show none; saving without touching them keeps it.
  - Favourites: filter on with no favourite → Stock's "no coffee matches" empty state with "Clear filters".
  - Grind hints: grinder changed → hints recompute; a hint's clicks outside the current grinder scale widen the
    slider (existing rule).

## 7. Tasks (ordered for incremental commits)

Each step compiles and passes the touched tests on its own; commit after each.

### Step 1 — data and export (one migration)
- **S1 data** (Sergio): the four table changes (§1.1), `app_database.dart` v21 + `from20To21`, make-migrations
  (`drift_schema_v21.json`, steps), `extraction.dart`, `grinder_burrs.dart`, `maintenance_rules.dart`,
  `BrewDraft.tdsPercent`, `CoffeesRepository.setFavorite`, `GrinderDraft` burrs, `MaintenanceRepository` +
  providers, `maintenance_math.dart`.
- **S2 export** (Sergio): §2 table (registry entry, references, row checks, `exportSteps[20]`, CSV columns, sync
  target schema 2, `data/README.md`).
- **T1** (Tommaso): `test/drift/app_database/migration_v20_v21_test.dart`; `test/core/export/` v20 fixture + round
  trip + `exportSteps` keys 1..20 + registry guards; `test/core/brew/extraction_test.dart`;
  `test/core/maintenance/maintenance_math_test.dart` (days incl. DST, kg crossing 07:30/10:00, `lastDoneFromDay`);
  `maintenance_repository_test.dart` (ground grams per grinder, stream re-emits on brews); sync target test for
  grinder schema 2.

### Step 2 — kit and strings
- **D1** (Dario): all ARB keys of §5; `BrewValuesFields.afterOf`; `FormPage.appBarActions`; `favorite_star.dart`;
  `BrewTimeline.labelOf` + guided palette (§3.9); `LotChoiceRow.favorite`; `brewAgainIcon`; `docs/DESIGN.md` kit
  lines. **T2**: `brew_timeline_test` (palette by now, label overlap rule), `favorite_star` contrast light/dark.

### Step 3 — small features (any order, one commit each)
- **S3 favourites** (8): coffee detail toggle, Stock card star, `StockView.favoritesOnly` + sheet, `StatsFilter`
  + sheet, `sortLotChoices`, `lotChoiceLabel`.
- **S4 burrs** (7): grinder form, `grinderSummary`.
- **S5 TDS** (2): form field + helper, detail tiles, diary subtitle.
- **T3**: favourites filter (Stock overview + one Stats query), picker order, grinder form (blade hides size, typed
  size), TDS form/detail (EY text, needs-cup hint).

### Step 4 — brew flows
- **S6 brew again** (1): `brewAgainStart`, route, form params, actions, detail ↻.
- **S7 compare** (3): `brew_compare.dart`, screen, sheet, route.
- **S8 grind hints** (A): `grind_hints.dart`, form wiring.
- **T4**: `brewAgainStart` (bag rules BT3, recipe deleted), brew form opened from a source (values, no TDS/notes/
  marks, not dirty); `compareBrews` (differs, dropped rows); compare screen (tint + semantics); `grindHints`
  (grouping, average, order, max 4, exclude edited) + chip fills the controller.

### Step 5 — guided
- **S9 timeline wiring** (B): guided view `labelOf` + height.
- **S10 voice** (4): `speech.dart`, `SpeechChannel.kt` + manifest `<queries>`, `SpeechChannel.swift`,
  `guide_speech.dart`, `guide_text.dart` (moved), `GuideVoice`, toggle + setting. Measure the arm64 release APK
  delta (expected < 20 KB) and record it in ADR-0056 Notes.
- **T5**: `guideAnnouncements` (lead, catch-up, close steps joined, undo/reset), `GuideVoice` with `FakeSpeech`
  (pause stops, noVoice keeps the switch off), guided view text unchanged (existing tests stay green).

### Step 6 — maintenance and year card
- **S11 maintenance** (5): `MaintenanceReminders`, scheduler `channelId`, native channel id + iOS `willPresent`,
  `notificationTapRoute`, routes, list + form, settings row.
- **S12 year card** (6): `yearRange`, `availableReviewYears`, `YearReview` + provider, Stats card, `YearCard`
  (Dario draws it, D2), `YearCardScreen`, file name.
- **T6**: `MaintenanceReminders` with a fake scheduler (schedule/cancel/master switch/done/delete), tap routing;
  maintenance list (Fatto oggi + Undo) and form (kg needs grinder); `availableReviewYears` (Nov/Dec), `YearReview`
  numbers equal Stats for the same range; year preview smoke (capture called with transparent outside).

### Step 7 — wrap-up
- Full suite once, `flutter analyze`, `flutter build apk` (Android code changed) and `ios --simulator` (Swift
  changed). Rita review (one round). Arturo: ARCHITECTURE doc pass (schema v21 rows, rules, export v21 bullet,
  `coffee_diary/speech` in the stack, offline policy line). Carlo: CHANGELOG, ROADMAP.
- **Tests stay lean** (owner: ~500 max): about 35 new tests in total; no language × theme matrix; the marquee
  rule (`pumpAndSettle` hangs on a scrolling `LotChoiceRow`) still applies.
- Owner device checks (emulator by the coordinator; owner phone for audio): voice with an Italian offline voice,
  missing voice message, ducking music; maintenance notification at 09:00 and its tap; year PNG. iOS:
  compile check, "unverified on a real iPhone".

## 8. Coordinator decisions to validate (summary)
BT3 (newest bag rule, keep the old one when none), BT4 (TDS not copied), BT6, BT7 (TDS range and place), BT9 (no
colour for out-of-range EY), BT10 (CSV), BT11–BT13 (compare sheet and rows), BT14 (Settings switch too), BT15–BT16
(what and when it speaks; pour ends silent), BT18 (switch stays off with no voice), BT19 (media volume, speaks in
silent mode), BT20 (Maintenance under Settings › Equipment), BT21 (limits), BT23 (row button + menu, Undo), BT24
(**09:00** notification, once per cycle), BT26 (past day = end of day), BT27 (cascade, no history), BT29–BT30
(year card content, no filters), BT32–BT33, BT38, BT39 (4 chips, average score), BT40 (sizes).

## 9. Out of scope
A grinder dataset in `data/` (the target is ready; adding real grinders needs checked data), maintenance history
and notification actions ("Done" from the notification), TDS on the share card and in Stats (average EY),
comparing more than two brews, voice for the manual timer, choosing the voice or speech rate, freezer pause,
dial-in assistant.

## 10. Deviations agreed in the review round (2026-12-05, Rita APPROVED 4/5)

| # | Deviation from §0–§6 | Where |
|---|---|---|
| R19-D1 | **Maintenance row has a slim progress bar** above the subtitle, as in the approved mockup (§3.5.4 listed text only). Kit: `EntityRow.progress` / `progressColor` drawn by the new `SlimProgressBar` (`lib/core/ui/slim_progress_bar.dart`, hidden from semantics: the subtitle says the same in words). Value = `MaintenanceStatus.progress`, full when due. | `features/equipment/ui/maintenance_screen.dart`, `core/ui/entity_list_page.dart` |
| R19-D2 | **Bar colours:** not due → primary; due → `AppColors.warning`; **overdue by days** (`daysLeft < 0`) → `colorScheme.error`. Kg items have no "overdue by" count, so a due kg item stays warning. | `_barColor` in `maintenance_screen.dart` |
| R19-D3 | **Year card ignores the Stats filters and period** (BT30, unchanged) **and stays visible** above the "no brews for these filters" message. **Offered years = only years with at least one brew**: `StatsRepository.watchYearsWithBrews(lastReviewYear(now))` (one small `LIMIT 1` query per year; replaces `availableReviewYears`, which offered empty years). The current year is offered only in December. | `features/stats/data/year_review.dart`, `stats_repository.dart`, `ui/stats_providers.dart` (`reviewYearsProvider`), `ui/stats_screen.dart` |
| R19-D4 | **Masses under 1 kg are shown in grams** ("850 g"), from 1 kg in kg with one decimal: one function `formatMass` (`lib/core/utils/mass_format.dart`), used by the maintenance row ("38 g di 5 kg"), the Stats summary, consumption and origins, the year card and its Stats tile. | `core/utils/mass_format.dart` |
| R19-D5 | **Not implemented — pending owner decision:** the approved mockup's descaling hint based on water hardness. No code, no field, no string. If the owner wants it: a derived hint from the derived hardness (ADR-0039, ADR-0040), never stored; if it depends on a chosen water it needs a water link on the item, so a schema change and an ADR. | — |

Also landed during the round (no behaviour change): the brew form was split into
`features/brew/ui/widgets/brew_tds_field.dart`, `brew_grind_hints_field.dart` (+ `grind_hint_chips.dart`),
`brew_copied_line.dart`, `brew_voice.dart` and `features/brew/ui/brew_form_save.dart` (`saveBrew`); the strip
geometry of `BrewTimeline` moved to `widgets/brew_timeline_layout.dart`. `FavoriteName` (`core/ui/favorite_star.dart`)
replaced the hand-built name + star rows of the Stock card and `LotChoiceRow`. `dayTickProvider`
(`core/utils/clock.dart`) refreshes the maintenance statuses on resume and at local midnight.
