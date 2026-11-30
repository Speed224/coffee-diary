# Architecture

Owner: **Arturo**. Decisions with trade-offs go to [adr/](adr/).

## Stack

| Concern | Choice | Notes |
|---|---|---|
| Framework | Flutter 3.50.1 (pinned in `pubspec.yaml`, CI uses the same) | ADR-0001 |
| Language | Dart, sound null safety | |
| Material widgets | `material_ui` | Material library decoupled from the framework since 3.50 |
| State management | Riverpod (no codegen) | Compile-safe DI + state, testable |
| Formatting dates/numbers | `intl` | Locale-aware, used by l10n |
| Navigation | go_router | Declarative, deep-link ready (notification → rating via `push`) |
| Persistence | drift + `drift_flutter` (SQLite) | ADR-0002, ADR-0007. Also stores settings (one storage, one export path) |
| l10n | `flutter_localizations` + `gen-l10n` (ARB) | EN template, IT |
| IDs | UUID v4 strings (`core/utils/ids.dart`, no package); built-in rows use `<kind>:<key>` | Merge-safe import/export (ADR-0008) |

Planned, each introduced with its milestone and justified in the PR:
`image_picker` (photos), `google_mlkit_text_recognition` (OCR, F7), `archive` (ZIP export),
`share_plus` (share card/export), `file_selector` (import, cloud folder backup).
Rating reminder: own local-notification channel `coffee_diary/reminders` (ADR-0017, no
`flutter_local_notifications`).
CSV is written by our own small encoder (no dependency).
Timer keep-awake uses our own small platform channel (`coffee_diary/screen`, ADR-0014, no `wakelock_plus`);
timer haptics and sound come from `flutter/services` (`HapticFeedback`, `SystemSound.click`).

## Source layout (feature-first)

```
lib/
  main.dart
  app/                  # App widget, router, theme wiring
  core/
    db/                 # drift database, tables (tables/), migrations (app_database.steps.dart),
                        # built_ins.dart (built-in ids/timestamp), repository_exceptions.dart
    catalog/            # built-in + custom values: origin, process, roast level, variety, flavor (ADR-0008)
    stock/              # lots, remaining math, depletion check — shared by stock and brew (ADR-0009)
    equipment/          # brew fields, built-in methods, methods/grinders/recipes repos, pickers,
                        # brew value fields — shared by equipment and brew (ADR-0011)
    brew/               # brews repository, timing rules, brew labels — shared by brew, rating,
                        # stats, export, share (ADR-0013)
    rating/             # rating domain, ratings repository, reminder service — shared by brew, rating,
                        # stats, export, share (ADR-0015, ADR-0017)
    platform/           # small platform channels (keep-awake ADR-0014, reminder_scheduler.dart ADR-0017)
    export/             # export/import (JSON + ZIP + CSV); exportSerializer (ADR-0010)
    l10n/               # ARB files, l10n.dart (context.l10n); generated/ is git-ignored
    settings/           # AppSettings model + repository + providers
    ui/                 # SHARED UI KIT (Dario) — buttons, fields, cards, handed layout
    utils/              # ids, calendar dates, decimal parsing
  features/
    stock/              # coffees, lots          (F2)
    equipment/          # methods, grinders, recipes (F3)
    brew/               # diary, brew form, timer (ui/timer/) (F4)
    rating/             # rating screen, reminder host (F5)
    scan/               # OCR                    (F7)
    stats/              # statistics + map       (F8, F10)
    share/              # share card             (F9)
    settings/           # settings screen (F1), custom catalog value screens (ADR-0012)
drift_schemas/          # committed drift schema snapshots (ADR-0007)
```

Each feature: `data/` (repository, queries) and `ui/` (screens, feature widgets, providers).
No feature imports another feature's `ui/`; cross-feature reuse goes through `core/`.
Full-screen pages (detail, forms) are top-level go_router routes outside the tab shell.

## Data model

All tables have `id TEXT PK (uuid)`, `createdAt`, `updatedAt` (UTC) via the `EntityColumns` mixin,
except `settings`, `ratings` (keyed by `brewId`; declares its own `createdAt`/`updatedAt`) and link tables
(`coffee_catalog_items`, `rating_flavor_tags`), which belong to their parent row.
DateTimes are stored as ISO-8601 UTC text (ADR-0007). Schema version: **5** (M5).

| Table | Key fields |
|---|---|
| `catalog_items` | kind (`origin` \| `process` \| `roastLevel` \| `variety` \| `flavor`), builtInKey (nullable; origin key = ISO 3166-1 alpha-2), label (custom only). Unique (kind, builtInKey). Flavor built-ins follow the SCA wheel (3 tiers, wheel order) with parents in `CatalogKind.builtInParents`, not in the schema (ADR-0016). ADR-0008 |
| `coffees` | roaster, name, region, farm, notes (photoPath arrives in M7) |
| `coffee_catalog_items` | coffeeId → coffees (cascade), itemId → catalog_items (restrict). Origin, process, roast level, varieties, flavor notes |
| `lots` | coffeeId → coffees (cascade), weightGrams, roastDate, purchaseDate (date-only), price, lowStockThresholdGrams (nullable = use default), archived, notes |
| `grinders` | name, notes, archived |
| `brew_methods` | builtInKey (unique, nullable; built-in id `method:<key>`), name (custom only), icon (`MethodIcon` name, plain text), fields (set of `BrewField`, text via converter), ratioBasis (`water` \| `beverage`), archived (UI: hidden). ADR-0011 |
| `recipes` | methodId → brew_methods (cascade), name, doseGrams, waterGrams, beverageGrams, waterTempC, grinderId → grinders (restrict), grindSetting, notes |
| `brews` | lotId (nullable, → lots restrict), methodId (→ brew_methods restrict), recipeId (nullable, → recipes set null), grinderId (nullable, → grinders restrict), doseGrams, waterGrams, beverageGrams, waterTempC, grindSetting, totalTimeMs, bloomEndMs, pourMarksMs (list of ms, text via converter), notes, brewedAt. No photo column (brew photos deferred, ADR-0022). ADR-0009, ADR-0013 |
| `ratings` | brewId (PK → brews cascade; one rating per brew), overall (1–10), aroma, acidity, body, sweetness, aftertaste (1–10, nullable), notes. ADR-0015 |
| `rating_flavor_tags` | brewId → ratings (cascade), itemId → catalog_items (restrict, kind `flavor`); PK (brewId, itemId). ADR-0015 |
| `settings` | key (PK), value (JSON-encoded). One row per `AppSettings` field; see [specs/m1-app-shell.md](specs/m1-app-shell.md) |

### Rules
- **Remaining grams are derived**, never stored: `lot.weightGrams − Σ brews.doseGrams where lotId = lot.id`,
  rounded to 0.1 g, read only through `LotsRepository`. Negative is allowed; the UI warns.
  Status: `< 0` overdrawn, `= 0` finished, `< threshold` low (threshold = lot override or setting; 0 = off).
- **Depletion** (remaining crossing from > 0 to ≤ 0) is detected only by `DepletionService.track`;
  auto-archive or "Archive this bag?" per setting (ADR-0009). Archived lots are hidden from pickers.
- **Catalog values** (built-in + custom) live in `catalog_items`; built-ins are seeded on open with
  deterministic ids, labelled via one ARB `select` per kind, never renamed or removed (ADR-0008).
- **Date-only fields** (roastDate, purchaseDate) store `DateTime.utc(y, m, d)`; never `toLocal()`.
- **Optional text** is trimmed; blank is stored as `null`. `price` is a plain number (no currency).
- A lot or coffee referenced by brews cannot be deleted (`StockInUseException`); archive instead.
- **Method behaviour is data** (ADR-0011). `BrewField` enum (`dose, water, beverage, temperature,
  grinder, grindSetting, bloom, pours`; `beverage` = UI "Yield") drives which fields the brew form and
  recipe form show and which timer phases exist. `dose` is always on (stock needs it); `bloom` and
  `pours` are timer phases — there is no `hasBloom` column. Ranges and decimals live on the enum and are checked
  by `checkBrewValues` (too many decimals is rejected, never rounded). There are **no** `if (method == espresso)` branches anywhere.
- **Built-in methods** are seeded rows `method:<key>` (fixed timestamps, `name` null, label from l10n
  `brewMethodName`). Users may edit icon/fields/ratio basis, hide and reset them; never rename or delete.
  A later default change migrates only rows whose icon, fields and ratio basis still equal the previous
  release's defaults (content check; `archived` and `updatedAt` ignored, since hide/show and reset bump it).
- Ratio is computed — `water / dose` or `beverage / dose` per the method's `ratioBasis` — not stored.
- **References:** a referenced row cannot be deleted (`InUseException`, base of `StockInUseException`);
  the UI suggests archive/hide. Recipes cascade with their method. Methods and grinders used by brews
  throw `InUseException`. Deleting a recipe unlinks its brews (`recipeId = null`) and bumps their
  `updatedAt` in the same transaction (the FK `SET NULL` is only the backstop). Pickers show active items
  plus the current selection, even if archived or hidden.
- **Brew timing** (ADR-0013): times are ms from the start, stored on the brew row (`totalTimeMs`,
  `bloomEndMs`, `pourMarksMs`; no marks table). `checkBrewTiming` (`core/brew/brew_timing.dart`) is the
  only place the invariants live (total ≤ 48 h, marks inside the total, pours ascending and distinct,
  ≤ 30, any mark needs a total). A running timer's elapsed time = max(monotonic, wall clock).
- **Editing a brew never drops stored values or marks**: create keeps only what the method shows;
  update keeps the method's fields and phases plus every one the brew already has a value for.
- `brewedAt` = when the timer was started, else when the brew is saved (not editable in M4).
- **Ratings** (ADR-0015): one per brew; `checkRating` (`core/rating/rating.dart`) is the only score rule
  (1–10, overall required, notes trimmed, flavor ids de-duplicated). Only `RatingsRepository` writes
  ratings and their tags — except `CatalogRepository.replace`, which moves/drops `rating_flavor_tags`
  rows and bumps the affected ratings' `updatedAt` (m5 §2.5); the attribute ↔ column mapping lives only
  in `RatingsRepository`. Missing brew or flavor →
  `NotFoundException`; a non-flavor catalog item → `ArgumentError`. Catalog usage, delete and replace count
  coffee **and** rating links (one link-table list in `CatalogRepository`).
- **Reminder** (ADR-0017): derived, never stored — `dueAt = brew.createdAt + ratingReminderMinutes`
  (≤ `maxRatingReminderMinutes` = 240), scheduled by `RatingReminders` from the unrated-brews stream and
  settings; restarts re-sync from the DB.
- **Persisted enums:** adding a value to `BrewField`, `RatioBasis` or `CatalogKind` bumps `schemaVersion`
  (an empty step is fine) so older apps reject the export; `MethodIcon` is plain text with a fallback.

## Export format

ZIP file `coffee-diary-YYYYMMDD-HHmm.zip`:

```
data.json
photos/<uuid>.jpg
```

`data.json`:

```json
{
  "format": "coffee-diary",
  "schemaVersion": 5,
  "exportedAt": "2026-11-29T20:00:00Z",
  "appVersion": "0.1.0",
  "settings": {},
  "catalogItems": [], "coffees": [], "coffeeCatalogItems": [], "lots": [],
  "grinders": [], "brewMethods": [], "recipes": [],
  "brews": [], "ratings": [], "ratingFlavorTags": []
}
```

- Rows are drift's generated `toJson`/`fromJson` with `exportSerializer` (ADR-0010): field names are the
  camelCase column getters, dates ISO-8601 UTC, enums by name. Durations in ms.
- Arrays per table (M2): `catalogItems` (built-ins included), `coffees`, `coffeeCatalogItems`, `lots`,
  `brews`; field lists in [specs/m2-stock.md](specs/m2-stock.md#27-export-implications-adr-0010).
  M3 adds `grinders`, `brewMethods` (built-ins included; `fields` is a JSON array of `BrewField` names in
  enum order) and `recipes`; field lists in [specs/m3-equipment.md](specs/m3-equipment.md#26-export-adr-0010).
  M4 completes `brews` (`pourMarksMs` is a JSON array of ints; no `brewMarks` array, ADR-0013); field list in
  [specs/m4-brew.md](specs/m4-brew.md#28-export-adr-0010).
  M5 adds `ratings` (key `brewId`) and `ratingFlavorTags`, and 68 more flavor built-ins in `catalogItems`;
  reminders are not exported (derived). Field lists in
  [specs/m5-rating.md](specs/m5-rating.md#28-export-adr-0010).
- `settings` is `AppSettings.toJson()` (flat; unknown/missing keys fall back to defaults on import).
- `photoPath` in export is relative (`photos/<uuid>.jpg`).
- `schemaVersion` always equals the DB `schemaVersion` (ADR-0010); the importer migrates older
  versions forward.
- Import modes: **replace** (wipe + load) and **merge** (upsert by id, newer `updatedAt` wins; link rows
  follow their parent: when the parent wins, its links replace the device's).
- CSV export: one flat `brews.csv` (brew + coffee + lot + rating columns) for spreadsheets.
- A round-trip test (export → import → export, identical JSON) is mandatory.

## Offline policy
Nothing requires network. No analytics, no crash reporting SDKs, no remote fonts
(fonts are bundled). The map uses bundled geodata (ADR-0004).
Reminders are local notifications scheduled on the device; no push service.
