# R8 — Online sync of datasets, configurable sources, no preset data (spec)

Owner: **Arturo** · Branch `feat/r8-online-sync`, cut from `main` **after** `feat/search-accents`
(`foldForSearch`), `feat/reset-local-data` (ADR-0041, `seedFreshInstall`, `deleteAllRows`) and
`feat/coffee-altitude` (ADR-0042, schema **v12**) and the brew timer (schema **v13**, `feat/r8-timer`) are merged · **ADR-0043** (schema **v14**) · supersedes the
preset waters of ADR-0040 · builds on ADR-0008, 0010, 0011, 0020, 0037, 0038, 0039, 0041.

Source: owner decisions 2026-12-02 (OWNER_DECISIONS.md "Data", R8). Details filled in by the architect are
marked *(architect)* and go on the owner verification list (§10). Decision prefix **SY**.

`fix/preset-waters-restore` (uncommitted "Add the preset waters" action, pre-v11 replace re-adds presets) is
**obsolete** under SY1 and must not be merged.

## 0. Decisions

| # | Decision |
|---|---|
| SY1 | **The app ships clean** (owner). Built-in data = catalog built-ins (origins, processes, roast levels, varieties, SCA flavours) and the built-in brew methods, unchanged. No preset waters: not on create, not on local reset, not on import. |
| SY2 | **Existing installs** (owner): the v13 → v14 update deletes each preset water that is untouched (content equal to the ADR-0040 data and not archived) **and** used by no brew. Edited, archived or used presets stay as ordinary user waters ("Yours"). Old backups get the same treatment on import. |
| SY3 | **"Sync online"** (owner; IT "Sincronizza online") in Waters, Grinders, Methods, Recipes and each catalog list (Origins, Processes, Roast levels, Varieties, Flavour notes). An icon-only app-bar button with a tooltip. Methods and Recipes sync both together. Built-in methods and built-in catalog values are never synced or changed. |
| SY4 | **One generic engine; datasets and targets are data** (owner, rule 2). A new dataset = a JSON file + a manifest line. A new kind of synced record = one `SyncTarget` entry. |
| SY5 | **Sources** (owner): name + HTTPS base URL; add, edit, enable/disable, remove. Default "Coffee Diary" = `https://raw.githubusercontent.com/Speed224/coffee-diary/main/data/`. *(architect)* The default is seeded once; if removed, a one-tap action adds it back. Removing a source keeps its records as "Yours". |
| SY6 | **Format** *(architect)*: JSON. `manifest.json` per source lists datasets (id, target, schemaVersion, version, path); each dataset file has `target`, `schemaVersion` and `records` with stable ids. Record fields use the backup's field names. |
| SY7 | **Never overwrite** (owner, Q1 answered 2026-12-02): a synced record the user **edited** becomes the user's for good. A record the user only **used** (water in a brew; grinder in a brew or recipe; catalog value on a coffee or rating; method in a brew or in one of the user's recipes; recipe in a brew) stays the source's while upstream does not change it; when a sync would **change** it, it is released at that moment (it becomes "Yours", unchanged) so history never changes. Untouched, unused records are updated; new ones are added. |
| SY8 | **Deleted records stay deleted** (owner): sync does not add them again. The "released" provenance rows are the dismissed list; they are exported. |
| SY9 | **Removed at the source** *(architect)*: kept, still tagged with the source, marked "removed"; updated again if they come back. |
| SY10 | **Same name** *(architect)*: a new synced record is not added when the user already has one with the same name (accent- and case-insensitive; recipes per method; catalog values also against built-in labels). Reported as "skipped". |
| SY11 | **Source tag** (owner): pickers and lists show a small chip on every record that is not a built-in: the source name, or **"Yours"** (IT **"Personale"**, *(architect)*: gender-neutral for every list; "Tuo"/"Interno" need the noun's gender). Edited synced records show "Yours" at once; a used one keeps the source name until a sync releases it. Shown always, in pickers and lists, also for users who never sync (Q4). |
| SY12 | **Offline first** (owner): sync runs only when the user taps a Sync button; progress dialog with Cancel; a result sheet ("3 added · 2 updated · 1 kept: you edited it"); "Up to date" and "No internet connection" as self-dismissing snackbars. No background sync, no global switch. |
| SY13 | **First data** (owner): `data/manifest.json` + `data/waters.json` (the 12 waters of ADR-0040, same values). CI validates every file in `data/` with the app's parser. |
| SY14 | **Not in R8**: roasters (the coffee's roaster is free text, not a list; §10 Q3), per-locale labels for synced catalog values, background or scheduled sync, conditional requests (ETag), a "what changed" diff view, pushing data to a source. |

## 1. Dependencies, permissions, network
- **No new package.** `dart:io` `HttpClient`, `dart:convert`. iOS binary gains the Dart HTTP stack (~190 KB,
  measured in F2 on Android); record the arm64 APK and IPA deltas in the PR.
- **No new permission.** `INTERNET` exists (ADR-0037). Its reason line changes (§5).
- Network only during a user-started sync. Guard test allows `core/backup/drive_backup.dart` and
  `core/sync/https_fetcher.dart` only.

## 2. Data (Sergio, S1)

### 2.1 Tables — `lib/core/db/tables/sync_sources_table.dart`, `sync_records_table.dart`
```dart
/// A place datasets are downloaded from (ADR-0043).
@DataClassName('SyncSource')
class SyncSources extends Table with EntityColumns {
  TextColumn get name => text()();                 // display name, required
  TextColumn get baseUrl => text()();              // normalized https URL ending in '/'
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  DateTimeColumn get lastSyncedAt => dateTime().nullable()(); // last run that read the manifest
}

/// What sync knows about one record of one source (ADR-0043).
enum SyncState { linked, released }

@DataClassName('SyncRecord')
@TableIndex(name: 'sync_records_source', columns: {#sourceId, #target})
class SyncRecords extends Table with EntityColumns {
  // id = '<sourceId>:<target>:<recordId>' = the local row's id while linked
  TextColumn get sourceId =>
      text().references(SyncSources, #id, onDelete: KeyAction.cascade)();
  TextColumn get target => text()();               // a SyncTarget.key
  TextColumn get recordId => text()();             // the id in the dataset
  TextColumn get state => textEnum<SyncState>()();
  TextColumn get baseline => text().nullable()();  // canonical content as last written; null when released
  BoolColumn get goneUpstream => boolean().withDefault(const Constant(false))();
}
```
- Ids: default source **`coffee-diary`**; other sources `newId()`. Record ids match
  `^[a-z0-9][a-z0-9-]{0,62}$`. Target keys match `^[a-z][a-zA-Z.]*$`. So every id is route-safe (no `/`).
- `syncLocalId(sourceId, target, recordId) => '$sourceId:$target:$recordId'` in `core/sync/sync_ids.dart`
  (pure); the only place the shape lives.
- `SyncState` is a persisted enum: a new value bumps `schemaVersion` (ARCHITECTURE rule).

### 2.2 Schema v14 — `app_database.dart`
- `latestSchemaVersion = 14`; `make-migrations` snapshot `drift_schema_v14.json`, generated `schema_v14.dart`.
- `from13To14`: `create(syncSources)`, `create(syncRecords)`, `create(syncRecordsSource)`, then
  `_seedDefaultSource()` and `_dropUntouchedPresets()`. Both raw SQL with fixed column lists (a step must not
  use a later generated table; ADR-0040 precedent).
- `_seedDefaultSource()`: `INSERT ... ON CONFLICT(id) DO NOTHING` of
  `('coffee-diary', builtInTimestamp, builtInTimestamp, 'Coffee Diary', defaultSourceUrl, 1, NULL)`.
  `defaultSourceId`, `defaultSourceName`, `defaultSourceUrl` are constants in `core/sync/sync_ids.dart`.
- `_dropUntouchedPresets()`: for each `LegacyPresetWater`, delete row `water:<key>` when **all** hold: its
  content equals the legacy data (name, brand null, kind bottled, notes null, the eleven value columns as in the
  table, absent = null), `archived = 0`, and no `brews.water_id` points at it. Sort order is ignored.
- `onCreate`: `createAll()` + `_seedDefaultSource()`. **No preset waters.** Remove `_seedPresets`,
  the `seedPresetWaters` constructor flag (and `AppDatabase.inMemory`'s), and the test helper's `presetWaters`
  parameter. Test DBs now start with the default source row (tests that count sources expect 1).
- `seedFreshInstall()` (ADR-0041) = `seedBuiltIns()` + `_seedDefaultSource()`.
- `beforeOpen` unchanged (built-in catalog + methods only). The default source is **never** seeded there.
- `lib/core/equipment/preset_waters.dart` → `lib/core/db/legacy_preset_waters.dart`: enum
  `LegacyPresetWater` (same 12 entries, values, ids `water:<enum name>`), doc "frozen: used only by the
  v13 → v14 step and `exportSteps[13]`; never edit". `isPresetWaterId`, `presetWatersSchemaVersion` go.
  `waterNameKey` is replaced by `syncNameKey` (§4.3). The water form's "check your bottle" hint now shows for
  a water whose tag is a source (§6.5).
- Callers to update: `importer.dart` (delete `_dropUntouchedPresets`, `_isUntouched` and the v11 branch),
  `water_form_screen.dart`, `test/tool/demo_data_*` (create their waters through `WatersRepository`), the
  existing preset tests (`migration_v10_v11_test.dart` keeps testing v10 → v11 with the legacy data).

### 2.3 Export, import — `lib/core/export/` (ADR-0010, ADR-0020)
- Registry (`export_tables.dart`), appended **after** `ratingFlavorTags` (parents first):
  - `ExportTable<SyncSource>(key: 'syncSources', check: checkSyncSource)`;
  - `ExportTable<SyncRecord>(key: 'syncRecords', check: checkSyncRecord)`.
  - `exportReferences['syncRecords'] = {'sourceId': 'syncSources'}`.
- `row_checks.dart`:
  - `checkSyncSource`: `requireName(name)`; `normalizeSourceUrl(baseUrl) == baseUrl` (§4.1; throws otherwise).
  - `checkSyncRecord`: `target` is a `syncTargets` key; `recordId` matches the pattern;
    `id == syncLocalId(sourceId, target, recordId)`; `linked` ⇒ `baseline` is a JSON object string;
    `released` ⇒ `baseline == null`.
  - The local row of a linked record is **not** checked (polymorphic; a missing row means "deleted", ADR-0043).
- `exportSteps[13] = _v13To14` *(mirrors the DB step)*: removes from the file's `waters` each legacy preset row
  that is untouched (same test as §2.2, on the JSON row) and not referenced by any `brews[].waterId` of the
  file. No source and no records are added to the file. Fixture **`test/fixtures/export/v13.json`**: one
  untouched unused preset (dropped), one edited preset, one used preset (both kept), one user water.
- **Replace import of a file older than v14** (`plan.sourceSchemaVersion < 14`): after the rows,
  `_seedDefaultSource()` (a file that predates sources cannot say the user removed it). A v14 file is the truth:
  no source added. **Merge** never adds or removes sources beyond the file's rows.
- `deleteAllRows` (ADR-0041) covers the new tables through the registry (records before sources).
- CSV: unchanged.

## 3. Format and data files (Sergio, S2)

### 3.1 `manifest.json` (at `<baseUrl>manifest.json`)
```json
{
  "format": "coffee-diary-sync",
  "formatVersion": 1,
  "name": "Coffee Diary",
  "datasets": [
    {"id": "waters", "target": "waters", "schemaVersion": 1, "version": 1, "path": "waters.json"}
  ]
}
```
- `format` must equal `coffee-diary-sync`. `formatVersion` > `syncFormatVersion` (1) → the source fails with
  `newerFormat` ("This source needs a newer version of the app").
- `datasets[]`: `id` (record-id pattern, unique), `target` (any string; unknown targets are ignored, so an older
  app skips datasets it cannot use), `schemaVersion` (int ≥ 1), `version` (int ≥ 1, bumped on every content
  change; sent as `?v=<version>` to get past CDN caches; shown nowhere), `path` (relative, `[a-z0-9/_.-]+\.json`,
  no `..`, no leading `/`). Several datasets may share a target (e.g. `waters-it`, `waters-de`).
- `name` is informational (the user names the source). Other keys are ignored. Limits: 64 KB, 100 datasets.

### 3.2 Dataset file
```json
{
  "format": "coffee-diary-dataset",
  "target": "waters",
  "schemaVersion": 1,
  "records": [
    {"id": "levissima", "name": "Levissima", "kind": "bottled", "tdsMgL": 88, "calciumMgL": 23.1,
     "magnesiumMgL": 1.8, "bicarbonateMgL": 58, "sodiumMgL": 2.1, "conductivityUsCm": 135}
  ]
}
```
- `target` and `schemaVersion` must equal the manifest entry. Unknown top-level keys are ignored.
- `records[]`: `id` (pattern, unique **per source and target** across all its datasets) plus the target's
  fields only; an unknown field, a missing required field or a row-check failure makes the **whole dataset**
  invalid (reported with dataset id, record id and field). Limits: 1 MB, 5,000 records.
- A dataset with `schemaVersion` > the target's `schemaVersion` in the app is skipped and reported
  (`needsNewerApp`); its records are left alone (not marked removed).

### 3.3 Targets — `lib/core/sync/sync_targets.dart` (pure data + small functions)
```dart
/// A table that references a synced row (ADR-0043): "used" = any such row.
class SyncUse {
  const SyncUse(this.tableKey, this.column, {this.ignoreLinkedOfSameSource = false});
  final String tableKey;   // ExportTable key, e.g. 'brews'
  final String column;     // JSON key, e.g. 'waterId'
  /// References from rows that are themselves linked to the same source do not count
  /// (a synced method used only by its synced recipes is not "used").
  final bool ignoreLinkedOfSameSource;
}

/// A kind of record sync can write (ADR-0043). Behaviour is data.
class SyncTarget {
  const SyncTarget({
    required this.key, required this.tableKey, required this.schemaVersion,
    required this.fields, required this.required, required this.nameFields,
    required this.uses, this.fixed = const {}, this.refs = const {},
    this.ordered = false,
  });
  final String key;                 // 'waters', 'catalog.variety', ...
  final String tableKey;            // ExportTable key
  final int schemaVersion;          // highest record schema this app reads
  final List<String> fields;        // JSON keys a record may carry besides 'id'
  final Set<String> required;       // must be present
  final List<String> nameFields;    // the "same name" key, e.g. ['methodId', 'name']
  final List<SyncUse> uses;
  final Map<String, Object?> fixed; // values every synced row gets, e.g. {'kind': 'variety', 'builtInKey': null}
  final Map<String, String> refs;   // record field -> target key it may reference (recipes.methodId -> 'methods')
  final bool ordered;               // has sortOrder/archived: new rows go last
}

final List<SyncTarget> syncTargets = [ ... ];   // order = apply order (methods before recipes)
SyncTarget syncTargetOf(String key);
```
Entries (schema 1):

| key | table | fields (required **bold**) | name | uses | fixed / refs |
|---|---|---|---|---|---|
| `waters` | waters | **name**, brand, kind, tdsMgL, calciumMgL, magnesiumMgL, bicarbonateMgL, ph, conductivityUsCm, sodiumMgL, potassiumMgL, chlorideMgL, sulfateMgL, nitrateMgL, notes | name | brews.waterId | ordered |
| `grinders` | grinders | **name**, notes, clickMin, clickMax, clickStep, rpmMin, rpmMax | name | brews.grinderId, recipes.grinderId | ordered |
| `methods` | brewMethods | **name**, **icon**, **fields**, **ratioBasis** | name | brews.methodId, recipes.methodId (ignoreLinkedOfSameSource) | ordered; fixed builtInKey: null |
| `recipes` | recipes | **methodId**, **name**, **doseGrams**, waterGrams, beverageGrams, waterTempC, grindSetting, notes | methodId, name | brews.recipeId | refs methodId → `methods` |
| `catalog.<kind>` × 5 (from `CatalogKind.values`) | catalogItems | **label** | label | coffeeCatalogItems.itemId, ratingFlavorTags.itemId | fixed kind: `<kind>`, builtInKey: null |

- **Recipes' `methodId`**: either a built-in method id `method:<key>` (must be a `BuiltInMethod`) or a
  `methods` record id of the same source, resolved to `syncLocalId(source, 'methods', id)`; the row must exist
  when recipes are applied (else `skippedMissingMethod`). A recipe carries only values its method shows
  (`BrewValues.only(method.fields)` equals its values), else invalid. No grinder fields in records.
- **Methods**: `icon` must be a `MethodIcon` name, `fields` `BrewField` names (the export's `_withAlwaysOn`
  normalizer applies), checked by `checkBrewMethod`.
- **Content** (for baselines and the "edited" test) = the row's export JSON (`ExportTable.rowJson`) **minus**
  `id`, `createdAt`, `updatedAt`, `sortOrder`, `archived`, encoded with keys in column order:
  `syncContent(table, row) → String` (`core/sync/sync_content.dart`). Every column counts, so a grinder the user
  set on a synced recipe is an edit.
- **Row from a record**: `{...defaults, ...fixed, ...record minus id, 'id': localId, 'createdAt'/'updatedAt': now,
  if ordered 'sortOrder': next, 'archived': false}` → `normalizeRow` → `ExportTable.fromJson` →
  `ExportTable.checkRow`. The same path builds the upstream content, so both sides encode alike.

### 3.4 Data files — `data/` (repo root)
- `data/manifest.json` exactly as §3.1. `data/waters.json` with the 12 waters below, in this order, `kind`
  `bottled`, no brand, no notes (values = ADR-0040 / `LegacyPresetWater`):

| id | name | tdsMgL | bicarbonateMgL | calciumMgL | magnesiumMgL | sodiumMgL | conductivityUsCm |
|---|---|---|---|---|---|---|---|
| levissima | Levissima | 88 | 58 | 23.1 | 1.8 | 2.1 | 135 |
| panna | Panna | 143 | 107 | 32.3 | 6.7 | 7 | 225 |
| fiuggi | Fiuggi | 150 | — | 25 | 7.8 | 8.1 | 210 |
| pura-di-roccia | Pura di Roccia | 53 | 32 | 9.3 | 2.4 | 2.6 | 67 |
| san-bernardo | San Bernardo | 36 | 36 | 11.7 | 0.6 | 1 | 58 |
| sant-anna | Sant'Anna | 22 | 12.5 | 3.3 | — | 1.5 | 25 |
| lauretana | Lauretana | 14 | 4.9 | 1 | 0.4 | 0.9 | 15 |
| rocchetta | Rocchetta | 176 | 185 | 55.9 | 4 | 4.2 | 323 |
| san-benedetto | San Benedetto | 273 | 300 | 49.8 | 28.5 | 5.9 | 420 |
| consilia | Consilia | 289 | 230 | 82.7 | 10.7 | 3.2 | 453 |
| boario | Boario | 565 | 300 | 120 | 40 | 4.9 | 745 |
| fonte-essenziale | Fonte Essenziale | 2430 | 259 | 520 | 99 | 15.5 | 2200 |

  "—" = field absent (not determined).
- `data/README.md` (short): the format (§3.1–3.3 summary), one example per target, "bump `version` on every
  change", "never reuse or rename a record id", "CI runs `test/data/data_files_test.dart`".
- Formatting: 2-space JSON, one record per line (reviewable diffs).

## 4. Engine (Sergio, S3) — `lib/core/sync/`

### 4.1 Fetcher — `https_fetcher.dart` (the only network file besides Drive)
```dart
enum FetchFailure { offline, timeout, insecure, notFound, httpStatus, tooLarge, tls }
class FetchException implements Exception { const FetchException(this.failure, {this.status}); ... }

/// Downloads public files over HTTPS (ADR-0043). Tests use a fake.
abstract interface class HttpsFetcher {
  /// GETs [uri]; throws [FetchException]. Never follows a redirect to http.
  Future<Uint8List> get(Uri uri, {required int maxBytes});
  /// Aborts requests in flight (Cancel); later calls throw `FetchException(timeout)`.
  void close();
}

class IoHttpsFetcher implements HttpsFetcher { ... } // dart:io HttpClient
```
- `connectionTimeout` 15 s; each response (headers + body) 30 s; `followRedirects = false`, the fetcher follows
  `3xx Location` by hand, at most 3 hops, each `https://` (else `insecure`); `autoUncompress` on, `maxBytes`
  counted after decompression (`tooLarge`); `User-Agent: CoffeeDiary/<appVersion>`; `Accept:
  application/json`; no cookies, no auth header. 404 → `notFound`; other non-2xx → `httpStatus`;
  `SocketException`/`HttpException` → `offline`; `HandshakeException` → `tls` (as Drive, ADR-0037).
- `normalizeSourceUrl(String) → String` (pure, `sync_ids.dart`): trims; requires scheme `https`, a host, no user
  info, no query, no fragment, ≤ 2,048 chars; lower-cases the host; appends `/`. Throws `FormatException`.
- `datasetUri(base, path, version)`: `base.resolve(path)` with `?v=<version>`; must keep the base's origin and
  start with the base path (else the dataset is invalid).

### 4.2 Parse — `sync_format.dart` (pure Dart)
```dart
const int syncFormatVersion = 1;
class SyncManifest { final String? name; final List<SyncDatasetEntry> datasets; }
class SyncDatasetEntry { final String id, target, path; final int schemaVersion, version; }
class SyncDataset { final String target; final int schemaVersion; final List<Map<String, Object?>> records; }
class SyncFormatException implements Exception { final String where; final String why; } // 'waters.json#panna.tdsMgL'
SyncManifest parseManifest(Uint8List bytes);                           // throws SyncFormatException
SyncDataset parseDataset(Uint8List bytes, SyncDatasetEntry entry);     // envelope + ids + field whitelist
```
Row-level validation needs the DB's tables (`normalizeRow`, `fromJson`), so it lives in the planner input
builder (§4.4), shared by the engine and the data test.

### 4.3 Planner — `sync_plan.dart` (pure Dart, the rules in one place)
`syncNameKey(String s) = foldForSearch(s.trim()).replaceAll(RegExp(r'\s+'), ' ')`; a target's name key joins
its `nameFields` values with `|`. For `catalog.<kind>` the taken keys also include that kind's built-in labels
in every supported locale (injected by the caller, built from `lookupAppLocalizations` like the label
lexicon; the planner stays pure).

```dart
SyncTargetPlan planTarget({
  required String sourceId,
  required SyncTarget target,
  required List<UpstreamRecord> upstream,      // in dataset order; content + nameKey + refs resolved
  required Map<String, SyncRecord> records,    // this source + target, by recordId
  required Map<String, LocalRow> rows,         // whole target table by id: content, nameKey
  required Set<String> used,                   // ids of rows that count as used (SyncUse, §3.3)
  required Set<String> takenNameKeys,          // rows' name keys + built-in labels
  required bool complete,                      // every dataset of this target from this source was read
});
```
For each upstream record `r` with `k = syncLocalId(sourceId, target.key, r.id)` and `rec = records[r.id]`
(first matching line wins):

| # | Situation | Action | Reported as |
|---|---|---|---|
| 1 | no `rec`, row `k` exists or `r.nameKey` taken | nothing | `skippedTaken` |
| 2 | no `rec`, recipe whose method row is missing | nothing | `skippedMissingMethod` |
| 3 | no `rec` | insert row `k` (ordered: next sortOrder, in dataset order); record `linked`, baseline = content | `added` |
| 4 | `rec.state == released` | nothing | — |
| 5 | linked, row `k` missing (user deleted it) | record → `released` | — |
| 6 | linked, `content(row) != rec.baseline` (edited) | record → `released` | `keptEdited` if `r.content != rec.baseline`, else — |
| 7 | linked, `r.content == rec.baseline` | clear `goneUpstream` if set | — |
| 8 | linked, `k ∈ used` (and upstream changed it) | record → `released`, row untouched | `keptUsed` |
| 9 | linked, otherwise | update row `k`: every content column from `r` (absent → null); keep `sortOrder`, `archived`, `createdAt`; `updatedAt` = now. Baseline = new content, `goneUpstream` false | `updated` |

For each **linked** `rec` whose `recordId` is not upstream, only when `complete`: lines 5–6 apply as above
(silently); otherwise, if not yet `goneUpstream`, set it → `goneUpstream` (a used record stays linked: removal does
not change its content).
Every write to a `sync_records` row sets its `updatedAt` = now, in the same transaction as its local row
(they travel together in a merge). Released records are never deleted.

### 4.4 Engine — `sync_engine.dart`
```dart
enum SyncOutcome { added, updated, keptEdited, keptUsed, goneUpstream, skippedTaken, skippedMissingMethod }
enum SourceFailure { offline, unreachable, notFound, invalid, newerFormat, insecure }
class DatasetProblem { final String datasetId; final String detail; final bool needsNewerApp; }
class SourceReport {
  final String sourceName; final SourceFailure? failure; final int? httpStatus;
  final Map<SyncOutcome, int> counts; final List<DatasetProblem> problems;
}
class SyncReport {
  final List<SourceReport> sources;
  bool get changed;      // any added/updated/goneUpstream/kept
  bool get allOffline;   // every source failed with offline
}
class SyncProgress { final String sourceName; final String? datasetId; final bool applying; }

class SyncEngine {
  SyncEngine(this._db, this._fetcher, {required this.builtInLabels, DateTime Function()? now});
  /// Syncs [targetKeys] from every enabled source; one DB transaction for all writes.
  Future<SyncReport> run(Set<String> targetKeys, {void Function(SyncProgress)? onProgress});
}
```
1. Read the enabled sources (default first, then by name).
2. Per source, network phase (no DB writes): manifest → its datasets whose `target` ∈ `targetKeys` → each
   dataset file. A source failure (fetch or manifest) skips the source; a dataset failure skips that dataset and
   makes its target `complete = false` for that source.
3. Build rows from records (§3.3 path; `ArgumentError`/`RangeError`/`ImportException` → `invalid` dataset).
4. **One transaction**, targets in `syncTargets` order, sources in step-1 order: load records/rows/used/taken,
   `planTarget`, apply. Then `lastSyncedAt = now` for each source whose manifest was read.
5. Return the report. Any exception inside the transaction rolls everything back and reports `invalid` for all
   sources (logged with `debugPrint`); never a half-applied run.
- `SyncController` (`sync_providers.dart`): a `Notifier<bool>` "running" guard (one run at a time, all
  buttons disabled), `cancel()` closes the fetcher (cancel works in the network phase only; the transaction is
  short and not cancellable), and builds the engine with a fresh `IoHttpsFetcher` per run.
- `syncEngineProvider`, `httpsFetcherFactoryProvider` (overridden in tests with a fake).

### 4.5 Repository and tags — `sync_repository.dart`, `source_tag.dart`
```dart
class SyncRepository {
  Stream<List<SyncSource>> watchSources();
  Future<SyncSource> addSource({required String name, required String url});    // normalizes; duplicate URL → DuplicateNameException
  Future<void> updateSource(String id, {required String name, required String url, required bool enabled});
  Future<void> setEnabled(String id, bool enabled);
  Future<int> linkedCount(String sourceId);                                       // for the remove dialog
  Future<void> removeSource(String id);                                           // cascade; rows stay
  Future<void> addDefaultSource();                                                // when missing
  Stream<Map<String, SourceTag>> watchTags(String targetKey);
}
/// The tag of a synced row that is still the source's (not edited).
class SourceTag { final String sourceName; final bool goneUpstream; }
```
- `watchTags(target)` returns entries only for rows that are **linked, present and unedited** (one query over
  `sync_records` ⨝ `sync_sources` + the target table, re-run on changes to those tables). A used row keeps its
  source tag until a sync releases it (Q1). Every other non-built-in row is "Yours". Callers skip built-ins (`builtInKey != null`).
- `sourceTagsProvider` = `StreamProvider.family<Map<String, SourceTag>, String>`.
- `sourceTagChip(BuildContext, Map<String, SourceTag>? tags, String id) → Widget` (§6.1): the source name
  (with the "removed" mark when `goneUpstream`) or "Yours". One helper used by every picker and list.

## 5. Network policy (Sergio, S4; ADR-0043)
- `android/app/src/main/res/xml/network_security_config.xml`: add before the existing `domain-config`
  ```xml
  <base-config cleartextTrafficPermitted="false">
      <trust-anchors>
          <certificates src="system" />
      </trust-anchors>
  </base-config>
  ```
  and update the comment (Java stack: no cleartext, system CAs only; Dart's `HttpClient` reads neither this
  file nor the pin, so sync and Drive enforce HTTPS in Dart). The `googleapis.com` pin is unchanged: ML Kit
  telemetry stays blocked.
- `tool/release/check_android.sh` gate 1b (only when `INTERNET` is present) adds: a `base-config` element with
  `cleartextTrafficPermitted=false` (`bad 1b ... "base-config must forbid cleartext"`), and no
  `certificates` element with `src="user"` (`bad 1b ... "user CAs trusted"`).
- `tool/release/android_permissions.txt`, INTERNET reason: `optional Google Drive backup (ADR-0037) and online
  data sync (ADR-0043); ML Kit telemetry blocked by network_security_config pins (gate 1b)`.
- `test/core/network_guard_test.dart`: allow `core/sync/https_fetcher.dart`; add an expectation that
  `ios/Runner/Info.plist` contains no `NSAppTransportSecurity`.
- Privacy policy (`docs/store/privacy-policy.html`, EN + IT, and the in-app privacy page strings): one
  paragraph: "When you tap Sync online, the app downloads public data files (waters, grinders, ...) from the
  sources listed in Settings, by default the Coffee Diary repository on GitHub. Nothing about you or your data
  is sent; like any download, the server sees your IP address." Play Data safety stays "No data collected".
- Spike first (S0, release arm64 APK on the emulator, ~15 min): with the new NSC, `IoHttpsFetcher` reads
  `https://raw.githubusercontent.com/...` (use any public raw file until the repo is public), and an
  `http://` URL is refused before connecting. Record the result as a dated note in ADR-0043.

## 6. UI

### 6.1 Kit (Dario, D1) — `lib/core/ui/`
- `StatusChip` gains `IconData? icon` (small leading icon, same colour as the text). `SourceTagChip` is not a new
  widget: tags are `StatusChip(dense: true, tone: neutral)`; "removed" = icon `Icons.link_off` + semantics
  "No longer at the source".
- `showChoiceSheet`, `showPickSheet`, `showMultiChoiceSheet` gain `Widget? Function(T)? tagOf`, shown after the
  label on one line (label ellipsizes first).
- `EntityRow` gains `Widget? tag` (after the title). `EntityListPage` gains `List<Widget> actions` (app-bar
  actions; icon-only `IconButton`s with tooltips). If `fix/preset-waters-restore`'s `menuActions` lands first,
  keep one of the two, not both.
- `runWithProgress` gains `ValueListenable<String>? status` (live message, replaces `message` while set) and
  `VoidCallback? onCancel` (a Cancel text button; when null, as today).
- Strings §7.

### 6.2 Sync button — `lib/core/sync/sync_button.dart` (Sergio, S5)
`SyncButton({required Set<String> targets})`: `IconButton(icon: Icons.sync, tooltip: l10n.syncOnline)` for
`EntityListPage.actions`. Disabled while a run is going.
- No enabled source → snackbar "No online source is on" with action "Sources" (pushes the Sources page).
- Otherwise `runWithProgress(status: "Coffee Diary · waters…" / "Saving…", onCancel: controller.cancel)`.
- Afterwards: `allOffline` → snackbar "No internet connection. Nothing changed."; nothing changed and no
  failure/problem → snackbar "Up to date"; otherwise the result sheet (§6.3).
- Placed on: Waters `{waters}`, Grinders `{grinders}`, Methods and Recipes `{methods, recipes}`, Catalog values
  page `{catalog.<kind>}` (one screen, the kind comes from the route), Sources page = every target.
- The empty Waters/Grinders states add a hint line: "Add your own, or tap Sync to download a list."

### 6.3 Result sheet — `lib/core/sync/sync_report_sheet.dart` (Sergio S5, look by Dario)
`showSafeSheet`; title "Sync online"; one block per source: name, then one line per non-zero outcome
("3 added", "2 updated", "1 kept: you edited it", "1 kept: you used it", "1 no longer at the source, kept",
"2 skipped: you already have one with that name", "1 recipe skipped: its method is missing"), problems
("waters-de: needs a newer version of the app", "grinders: the data isn't valid (comandante.clickStep)"), or
the failure ("Couldn't reach it. Check the connection.", "Not found (HTTP 404)", "Server error (HTTP 503)",
"This source needs a newer version of the app", "Not a secure address"). A "?" opens the rules sheet (§6.4).

### 6.4 Sources — `lib/features/settings/ui/sources_screen.dart`, `source_form_screen.dart` (Sergio S5)
- Settings › Data section, after "Backup & export": `ActionTile` "Online sources" (IT "Fonti online"),
  subtitle "Coffee Diary · last sync 2 Dec 2026" / "Never synced" / "Off" (all disabled), navigates.
- Routes `AppRoutes.sources` `/settings/sources`, `sourceNew`, `sourceEdit(id)`.
- `EntityListPage`: rows = name; subtitle = host + path (ellipsized) and last sync; trailing `Switch`
  (enabled); actions Edit, Remove (destructive confirm: "Remove {name}? Its {count} records stay in your lists
  as yours."). FAB `+` adds. App bar: `SyncButton` (all targets), "?" (rules sheet: what sync does, the
  never-overwrite rules, what is sent), and, only when the default source is missing, an icon button
  `Icons.settings_backup_restore` "Add the Coffee Diary source".
- Form (`FormPage`, floating icon-only Save): Name (required), Address (required, `https://` hint, URL keyboard,
  inline errors "Use an https:// address", "This source is already in the list"), Enabled switch (edit only).
  Saving does not connect.

### 6.5 Tags in pickers and lists (Sergio S5)
Every place below passes `tagOf`/`tag` built with `sourceTagChip(context, tags, id)`; built-ins get none.
- Pickers: `OrderedItemField` (new `tagOf` param, used by `GrinderField`, `WaterField`), `MethodField`, the brew
  form's recipe pick sheet, `CatalogField` (single and multi sheets).
- Lists: Waters, Grinders, Methods, Recipes, Catalog values (custom rows).
- Water form: the "values change with each analysis, check your bottle" hint shows when the water has a
  source tag (replaces `isPresetWaterId`).

## 7. Strings (Dario, D1; EN template + IT; ICU plurals)
| key | EN | IT |
|---|---|---|
| syncOnline | Sync online | Sincronizza online |
| syncSourceYours | Yours | Personale |
| syncSourceRemoved | No longer at the source | Non più presente nella fonte |
| syncProgressSource | {source} · {dataset}… | {source} · {dataset}… |
| syncProgressSaving | Saving… | Salvataggio… |
| syncUpToDate | Up to date | Tutto aggiornato |
| syncOffline | No internet connection. Nothing changed. | Nessuna connessione a internet. Nessuna modifica. |
| syncNoSource | No online source is on | Nessuna fonte online attiva |
| syncAdded / syncUpdated | {n} added / {n} updated | {n, plural, =1{1 aggiunto} other{{n} aggiunti}} / … aggiornati |
| syncKeptEdited / syncKeptUsed | {n} kept: you edited it/them / you used it/them | {n} lasciati così: li hai modificati / usati |
| syncGone | {n} no longer at the source, kept | {n} non più nella fonte, conservati |
| syncSkippedTaken | {n} skipped: you already have one with that name | {n} saltati: ne hai già uno con quel nome |
| syncSkippedMethod | {n} recipes skipped: their method is missing | {n} ricette saltate: manca il metodo |
| syncNeedsNewerApp / syncInvalid | {dataset}: needs a newer version of the app / {dataset}: the data isn't valid ({detail}) | … |
| syncFailOffline / NotFound / Http / NewerFormat / Insecure | Couldn't reach it. Check the connection. / Not found (HTTP 404) / Server error (HTTP {status}) / This source needs a newer version of the app / Not a secure address | … |
| sourcesTitle, sourcesAdd, sourceName, sourceAddress, sourceAddressHint, sourceInvalidUrl, sourceDuplicate, sourceEnabled, sourceRemoveTitle, sourceRemoveBody, sourcesAddDefault, sourceLastSync, sourceNeverSynced, sourcesAllOff, sourcesHelpTitle, sourcesHelpBody, emptySyncHint, privacySync | as §6 | Dario |
Gendered IT plurals: Dario uses neutral wording ("elementi") where the noun is unknown.

## 8. Tasks (order: S0 → S1 → S2 → S3 ∥ D1 → S4 → S5 → T1 → Rita, one round → C1)
Each line is one commit. Run `flutter test test/<area>` while working; full suite once before review.
- **S0** Spike (§5 last bullet). ADR-0043 note.
- **S1** Data: tables, v14 step + snapshot, default-source seeding (onCreate, step, `seedFreshInstall`),
  remove preset seeding and the flag, `legacy_preset_waters.dart`, registry entries + checks + references,
  `exportSteps[13]`, fixture `v13.json`, replace-of-old-file seeds the default source; delete
  `_dropUntouchedPresets`; fix demo-data tests. `flutter test test/drift test/core/export test/core/db`.
- **S2** `sync_ids.dart`, `sync_format.dart`, `sync_targets.dart`, `sync_content.dart`, `sync_plan.dart`
  (pure), `data/manifest.json`, `data/waters.json`, `data/README.md`, `test/data/data_files_test.dart`.
- **S3** `https_fetcher.dart`, `sync_engine.dart`, `sync_repository.dart`, `sync_providers.dart`; guard test.
- **D1** Kit changes §6.1 + strings §7 (parallel with S1–S3).
- **S4** NSC, gate 1b, permissions reason, privacy texts.
- **S5** UI: `SyncButton`, result sheet, Sources page + form + Settings tile + routes, tags in pickers/lists,
  water hint, empty-state hint.
- **T1** Tommaso: §9.
- **C1** Carlo: CHANGELOG, ROADMAP, memory files.

## 9. Tests (Tommaso; lean, about 35 cases)
- `test/core/sync/sync_plan_test.dart` (pure, table-driven): every row of §4.3 (1–9), plus: a released record is
  never re-added in a second run; a deleted row is released and not re-added; missing upstream with
  `complete=false` changes nothing; a record back upstream clears `goneUpstream`; update keeps `sortOrder` and
  `archived`; built-in labels block a catalog value; recipes name key is per method.
- `test/core/sync/sync_targets_test.dart` (registry guard): every `exportReferences` FK that points at a target's
  table is in that target's `uses`; every field is a column of the table; one `catalog.*` target per
  `CatalogKind`; `syncContent` ignores `sortOrder`/`archived`/timestamps.
- `test/core/sync/sync_format_test.dart`: wrong `format`; newer `formatVersion`; dataset with newer
  `schemaVersion` skipped; path with `..` / absolute / other origin rejected; duplicate and malformed ids;
  unknown record field; a value outside `checkWater` limits invalidates the dataset; `normalizeSourceUrl` cases
  (http, user info, query, missing slash).
- `test/core/sync/sync_engine_test.dart` (in-memory DB + `FakeHttpsFetcher`): waters run adds 12, second run is
  a no-op; edited + used + deleted rows after an upstream change (report `keptEdited`, `keptUsed`; nothing
  overwritten, nothing re-added); offline → `allOffline`, DB untouched; one invalid dataset is skipped while
  another source applies; `lastSyncedAt` set; methods + recipes with a same-source method ref.
- `test/core/sync/https_fetcher_test.dart`: `http://` refused without connecting; redirect policy as a pure
  function (`https` → `http` refused, 4 hops refused).
- `test/drift/app_database/migration_v13_v14_test.dart`: untouched unused presets removed; edited, archived,
  used kept; default source seeded; new tables exist.
- Export: fixture `v13.json` through `migrateExport` (drop/keep as §2.3); round trip with sources and records
  (extend `test/helpers/everything.dart`); replace of a v13 file seeds the default source, merge does not;
  removed default source stays removed after a replace of a v14 file.
- `test/data/data_files_test.dart`: every `data/**/*.json` is listed by the manifest and every listed file
  exists; each parses and every record builds a valid row with the app's path (§3.3) on an in-memory DB.
- `test/core/data/local_reset_test.dart` (extend): after a reset there are no waters, one default source and no
  sync records.
- Widget: `test/features/equipment/water_sync_flow_test.dart`: Waters → Sync (fake fetcher) → result sheet
  "12 added" → the brew form's water picker shows "Coffee Diary" on Levissima; edit Levissima → "Yours".
- Network guard: the new allowed file and the `Info.plist` assertion.

## 10. Owner verification and questions
Verification (short list): SY2 (which old presets stay), SY3 placement (icon in the app bar), SY9 (removed at
the source = kept with a mark), SY10 (same name = skipped), SY11 ("Personale"; tags on every non-built-in row,
also for users who never sync), SY12 (result sheet wording).

Questions (owner answers 2026-12-02 in **bold**):
- **Q1 — "Used" for good?** Now a synced record used once is the user's forever and never updated again (your
  wording). Alternative: frozen only while something uses it, updated again when nothing does. Keep as is?
  **Edited = yours forever. Used = stays linked while upstream does not change it; released (frozen, "Yours") at
  the sync that would change it. Untouched, unused records are updated; deleted ones are never re-added.**
- **Q2 — Public data.** The default source needs the `data/` files to be public. Make the whole app repository
  public as planned, or keep the app private and publish `data/` in a small public repository
  (e.g. `Speed224/coffee-diary-data`)? The URL is one constant plus the migration's seed.
  **This repository; it is going public.**
- **Q3 — Roasters.** The roaster of a coffee is free text today. Syncing roasters needs a roaster list (a new
  catalog kind and a migration of the free text). Later round, or not wanted? **Roasters are not synced.**
- **Q4 — Tags for non-syncers.** Every non-built-in row shows "Personale" even if you never sync. Alternative:
  show tags only in lists that contain at least one synced record. **Always shown (source name or "Personale"),
  in pickers and lists.**

## 11. Doc updates
Done in this change: ADR-0043; ADR-0040 and ADR-0037 status lines; OWNER_DECISIONS (Data); ARCHITECTURE
(stack, layout, ids, data model v14, rules, export format, offline policy); PRODUCT (R8 section, R5 WP4–WP10
superseded, N2, out-of-scope line).
After merge of the other branches: ADR-0041 3c status note (`seedFreshInstall` seeds the default source, no
presets). DESIGN (Dario, D1), TESTING (Tommaso, T1), CHANGELOG/ROADMAP (Carlo, C1).
