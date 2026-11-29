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
| IDs | UUID v4 strings | Merge-safe import/export |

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
    db/                 # drift database, tables, migrations
    export/             # export/import (JSON + ZIP + CSV)
    l10n/               # ARB files, l10n.dart (context.l10n); generated/ is git-ignored
    settings/           # AppSettings model + repository + providers
    ui/                 # SHARED UI KIT (Dario) — buttons, fields, cards, handed layout
    utils/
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

## Data model

All tables have `id TEXT PK (uuid)`, `createdAt`, `updatedAt` (UTC), except `settings`.
DateTimes are stored as ISO-8601 UTC text (ADR-0007).

| Table | Key fields |
|---|---|
| `coffees` | roaster, name, originCountry (ISO 3166-1 alpha-2), region, farm, varieties, process, roastLevel, notes, photoPath |
| `lots` | coffeeId → coffees, weightGrams, roastDate, purchaseDate, price, lowStockThresholdGrams (nullable = use default), archived, notes |
| `grinders` | name, notes, archived |
| `brew_methods` | builtInKey (nullable), name, icon, hasBloom, fields (set of `BrewField`), sortOrder, archived |
| `recipes` | methodId, name, doseGrams, waterGrams, yieldGrams, waterTempC, grinderId, grindSetting, notes |
| `brews` | methodId, lotId (nullable), recipeId (nullable), doseGrams, waterGrams, yieldGrams, grinderId, grindSetting, waterTempC, brewedAt, totalTimeMs, bloomEndMs, notes, photoPath |
| `brew_marks` | brewId, atMs, kind (`bloomEnd` \| `pour`) |
| `ratings` | brewId (1:1), overall, aroma, acidity, body, sweetness, aftertaste (1–10, nullable except overall), notes |
| `flavor_tags` | label, category, builtIn |
| `brew_flavor_tags` | brewId, tagId |
| `coffee_flavor_tags` | coffeeId, tagId (roaster's declared notes) |
| `settings` | key (PK), value (JSON-encoded). One row per `AppSettings` field; see [specs/m1-app-shell.md](specs/m1-app-shell.md) |

### Rules
- **Remaining grams are derived**, never stored: `lot.weightGrams − Σ brews.doseGrams where lotId = lot.id`.
  Negative is allowed; the UI warns.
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
  "schemaVersion": 1,
  "exportedAt": "2026-11-29T20:00:00Z",
  "appVersion": "0.1.0",
  "settings": {},
  "coffees": [], "lots": [], "grinders": [], "brewMethods": [], "recipes": [],
  "brews": [], "brewMarks": [], "ratings": [], "flavorTags": [],
  "brewFlavorTags": [], "coffeeFlavorTags": []
}
```

- Field names: camelCase, same as the drift columns. Dates ISO-8601 UTC. Durations in ms.
- `settings` is `AppSettings.toJson()` (flat; unknown/missing keys fall back to defaults on import).
- `photoPath` in export is relative (`photos/<uuid>.jpg`).
- `schemaVersion` bumps on every DB migration that changes exported data; the importer migrates
  older versions forward.
- Import modes: **replace** (wipe + load) and **merge** (upsert by id, newer `updatedAt` wins).
- CSV export: one flat `brews.csv` (brew + coffee + lot + rating columns) for spreadsheets.
- A round-trip test (export → import → export, identical JSON) is mandatory.

## Offline policy
Nothing requires network. No analytics, no crash reporting SDKs, no remote fonts
(fonts are bundled). The map uses bundled geodata (ADR-0004).
