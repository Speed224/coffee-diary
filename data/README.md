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
| `grinders` | **name**, notes, clickMin, clickMax, clickStep, rpmMin, rpmMax |
| `methods` | **name**, **icon** (a method icon library name or `emoji:<one emoji>`; unknown values are kept and shown as the cup, ADR-0048), **fields** (brew field names), **ratioBasis** (`water`, `beverage`) |
| `recipes` | **methodId** (`method:<built-in key>` or a `methods` record id of the same source), **name**, **doseGrams**, waterGrams, beverageGrams, waterTempC, grindSetting, notes; schema 2 adds bloomPourGrams (bloom water, g; method with bloom) and pourGrams (array of grams per pour in order, ≤ 30; method with pours), 0–5000 g with at most 1 decimal (ADR-0047) |
| `catalog.origin`, `catalog.process`, `catalog.roastLevel`, `catalog.variety`, `catalog.flavor` | **label** |

Examples:

```json
{"id": "levissima", "name": "Levissima", "kind": "bottled", "tdsMgL": 88, "calciumMgL": 23.1}
{"id": "comandante-c40", "name": "Comandante C40", "clickMin": 0, "clickMax": 40, "clickStep": 1}
{"id": "kalita-wave", "name": "Kalita Wave", "icon": "pourOver", "fields": ["dose", "water", "temperature"], "ratioBasis": "water"}
{"id": "v60-4-6", "methodId": "method:v60", "name": "4:6", "doseGrams": 20, "waterGrams": 300, "waterTempC": 93}
{"id": "v60-plan", "methodId": "method:v60", "name": "Three pours", "doseGrams": 15, "bloomPourGrams": 40, "pourGrams": [70, 70, 70]}
{"id": "sudan-rume", "label": "Sudan Rume"}
```

## Rules
- Bump the dataset's `version` in `manifest.json` on every change to its file.
- Never reuse or rename a record id: the app keys its rows on it. Remove a record by deleting its line (users keep
  it, marked "no longer at the source").
- 2-space JSON, one record per line.
- CI runs `test/data/data_files_test.dart`: every file here is listed by the manifest and every record builds a
  valid row with the app's own parser.
