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
| Navigation | go_router | Declarative, deep-link ready (notification → rating) |
| Persistence | drift + `drift_flutter` (SQLite) | ADR-0002, ADR-0007. Also stores settings (one storage, one export path) |
| l10n | `flutter_localizations` + `gen-l10n` (ARB) | EN template, IT |
| IDs | UUID v4 strings (`core/utils/ids.dart`, no package); built-in rows use `<kind>:<key>` | Merge-safe import/export (ADR-0008) |

Planned, each introduced with its milestone and justified in the PR:
`image_picker` (photos), `google_mlkit_text_recognition` (OCR, F7), `archive` (ZIP export),
`share_plus` (share card/export), `file_selector` (import, cloud folder backup),
`flutter_local_notifications` (rating reminder), `wakelock_plus` (timer keep-awake).
CSV is written by our own small encoder (no dependency).

## Source layout (feature-first)

```
lib/
  main.dart
  app/                  # App widget, router, theme wiring
  core/
    db/                 # drift database, tables (tables/), migrations (app_database.steps.dart)
    catalog/            # built-in + custom values: origin, process, roast level, variety, flavor (ADR-0008)
    stock/              # lots, remaining math, depletion check — shared by stock and brew (ADR-0009)
    export/             # export/import (JSON + ZIP + CSV); exportSerializer (ADR-0010)
    l10n/               # ARB files, l10n.dart (context.l10n); generated/ is git-ignored
    settings/           # AppSettings model + repository + providers
    ui/                 # SHARED UI KIT (Dario) — buttons, fields, cards, handed layout
    utils/              # ids, calendar dates, decimal parsing
  features/
    stock/              # coffees, lots          (F2)
    equipment/          # methods, grinders, recipes (F3)
    brew/               # brew form, timer       (F4)
    rating/             # rating + reminder      (F5)
    scan/               # OCR                    (F7)
    stats/              # statistics + map       (F8, F10)
    share/              # share card             (F9)
    settings/           # settings screen        (F1)
drift_schemas/          # committed drift schema snapshots (ADR-0007)
```

Each feature: `data/` (repository, queries) and `ui/` (screens, feature widgets, providers).
No feature imports another feature's `ui/`; cross-feature reuse goes through `core/`.
Full-screen pages (detail, forms) are top-level go_router routes outside the tab shell.

## Data model

All tables have `id TEXT PK (uuid)`, `createdAt`, `updatedAt` (UTC) via the `EntityColumns` mixin,
except `settings` and link tables (`coffee_catalog_items`, `brew_flavor_tags`), which belong to their parent row.
DateTimes are stored as ISO-8601 UTC text (ADR-0007). Schema version: **2** (M2).

| Table | Key fields |
|---|---|
| `catalog_items` | kind (`origin` \| `process` \| `roastLevel` \| `variety` \| `flavor`), builtInKey (nullable; origin key = ISO 3166-1 alpha-2), label (custom only). Unique (kind, builtInKey). ADR-0008 |
| `coffees` | roaster, name, region, farm, notes (photoPath arrives in M7) |
| `coffee_catalog_items` | coffeeId → coffees (cascade), itemId → catalog_items (restrict). Origin, process, roast level, varieties, flavor notes |
| `lots` | coffeeId → coffees (cascade), weightGrams, roastDate, purchaseDate (date-only), price, lowStockThresholdGrams (nullable = use default), archived, notes |
| `grinders` | name, notes, archived |
| `brew_methods` | builtInKey (nullable), name, icon, hasBloom, fields (set of `BrewField`), sortOrder, archived |
| `recipes` | methodId, name, doseGrams, waterGrams, yieldGrams, waterTempC, grinderId, grindSetting, notes |
| `brews` | lotId (nullable, → lots restrict), doseGrams, brewedAt *(M2 skeleton, ADR-0009)*; M4 adds methodId, recipeId (nullable), waterGrams, yieldGrams, grinderId, grindSetting, waterTempC, totalTimeMs, bloomEndMs, notes, photoPath |
| `brew_marks` | brewId, atMs, kind (`bloomEnd` \| `pour`) |
| `ratings` | brewId (1:1), overall, aroma, acidity, body, sweetness, aftertaste (1–10, nullable except overall), notes |
| `brew_flavor_tags` | brewId, itemId → catalog_items (kind `flavor`) (M5) |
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
- **Method behaviour is data.** `BrewField` enum (`dose, water, yield, temperature, grinder,
  grindSetting, bloom, pours`) drives which fields the brew form and timer show. Built-in methods
  are seeded rows with a `builtInKey`; their display name comes from l10n via that key.
  There are **no** `if (method == espresso)` branches in UI code.
- Ratio is computed (`water / dose`, or `yield / dose` for espresso-like methods) — not stored.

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
  "schemaVersion": 2,
  "exportedAt": "2026-11-29T20:00:00Z",
  "appVersion": "0.1.0",
  "settings": {},
  "catalogItems": [], "coffees": [], "coffeeCatalogItems": [], "lots": [],
  "grinders": [], "brewMethods": [], "recipes": [],
  "brews": [], "brewMarks": [], "ratings": [], "brewFlavorTags": []
}
```

- Rows are drift's generated `toJson`/`fromJson` with `exportSerializer` (ADR-0010): field names are the
  camelCase column getters, dates ISO-8601 UTC, enums by name. Durations in ms.
- Arrays per table (M2): `catalogItems` (built-ins included), `coffees`, `coffeeCatalogItems`, `lots`,
  `brews`; field lists in [specs/m2-stock.md](specs/m2-stock.md#27-export-implications-adr-0010).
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
