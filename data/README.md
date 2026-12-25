# Coffee Diary datasets

The default "Sync online" source of the app (ADR-0043): the app downloads these files only when the user taps
Sync. The app ships no preset data; this folder is where lists that age (waters, grinders, ...) live.

## Format
- `manifest.json`: `format` = `coffee-diary-sync`, `formatVersion` = 1, `name`, and `datasets`: one line per file
  with `id` (lower-case letters, digits, `-`), `target`, `schemaVersion`, `version` and `path` (relative,
  `[a-z0-9/_.-]+.json`). An app ignores targets it does not know and skips a dataset whose `schemaVersion` is
  newer than it reads.
- A dataset file: `format` = `coffee-diary-dataset`, `target` and `schemaVersion` equal to its manifest line, and
  `records`. Each record has a stable `id` plus the target's fields, named as in the app's backup (`data.json`).
  An unknown field, a missing required field or a value outside the app's limits makes the whole file invalid.

Targets (schema 1 unless noted; required fields in bold):

| target | fields |
|---|---|
| `waters` | **name**, brand, kind (`bottled`, `tap`, `filtered`, `recipe`), tdsMgL, calciumMgL, magnesiumMgL, bicarbonateMgL, ph, conductivityUsCm, sodiumMgL, potassiumMgL, chlorideMgL, sulfateMgL, nitrateMgL, notes |
| `grinders` | **name**, notes, clickMin, clickMax, clickStep, rpmMin, rpmMax; schema 2 adds burrType (`conical`, `flat`, `blade`), burrSizeMm (10–150, none for blade); schema 3 adds clickMicrons (burr travel of one click, 1–200; never shown in the app), clicksPerNumber (2–10, only with clickStep 1), clicksPerTurn (a multiple of clicksPerNumber, at least twice it, at most 999; only for dials read with turns), dialReversed (`true` when a higher number is finer; absent = false, lower number = finer). The first three need a clickStep |
| `methods` | **name**, **icon** (a method icon library name or `emoji:<one emoji>`; unknown values are kept and shown as the cup, ADR-0048), **fields** (brew field names), **ratioBasis** (`water`, `beverage`); schema 2 adds brewStyle (`percolation`, `immersion`) |
| `recipes` | **methodId** (`method:<built-in key>` or a `methods` record id of the same source), **name**, **doseGrams**, waterGrams, beverageGrams, waterTempC, grindSetting, notes; schema 3 adds steps (array of `{kind, startMs, endMs, grams, text}`, ms from the start; kinds `bloom`, `pour`, `swirl`, `stir`, `press`, `invert`, `steep`, `drawdownEnd`, `note`; with times it is a guided recipe, without times only `bloom`/`pour` steps with grams; rules in ADR-0049). Water steps need a method with bloom / pours, grams 0–5000 with at most 1 decimal; ≤ 60 steps, ≤ 30 pours, notes ≤ 80 characters. Schema 2 records with bloomPourGrams and pourGrams are still read (converted to steps) |
| `catalog.origin`, `catalog.process`, `catalog.roastLevel`, `catalog.variety`, `catalog.flavor`, `catalog.species` | **label** |

Examples:

```json
{"id": "levissima", "name": "Levissima", "kind": "bottled", "tdsMgL": 88, "calciumMgL": 23.1}
{"id": "comandante-c40", "name": "Comandante C40", "clickMin": 0, "clickMax": 40, "clickStep": 1}
{"id": "kalita-wave", "name": "Kalita Wave", "icon": "pourOver", "fields": ["dose", "water", "temperature"], "ratioBasis": "water"}
{"id": "v60-4-6", "methodId": "method:v60", "name": "4:6", "doseGrams": 20, "waterGrams": 300, "waterTempC": 93}
{"id": "v60-classic-2-pours", "methodId": "method:v60", "name": "Classic, 2 pours", "doseGrams": 15, "waterGrams": 250, "steps": [{"kind": "bloom", "startMs": 0, "endMs": 10000, "grams": 45}, {"kind": "pour", "startMs": 45000, "endMs": 65000, "grams": 105}, {"kind": "drawdownEnd", "startMs": 180000}]}
{"id": "sudan-rume", "label": "Sudan Rume"}
```

## Rules
- Bump the dataset's `version` in `manifest.json` on every change to its file.
- Never reuse or rename a record id: the app keys its rows on it. Remove a record by deleting its line (users keep
  it, marked "no longer at the source").
- 2-space JSON, one record per line.
- CI runs `test/data/data_files_test.dart`: every file here is listed by the manifest and every record builds a
  valid row with the app's own parser.
