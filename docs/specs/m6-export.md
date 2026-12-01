# M6 — Export / import / optional cloud-folder backup (spec)

Owner: **Arturo** · F6 (N1) · Branch `feat/m6-export` (off `main` after M5 is merged) · ADR-0010 (row JSON),
ADR-0012 (no tombstones), ADR-0015 (ratings by `brewId`), ADR-0017 (reminders), **ADR-0018** (own ZIP + CSV),
**ADR-0019** (`coffee_diary/files` channel), **ADR-0020** (import: validate, then apply in one transaction),
**ADR-0021** (automatic backup: one rolling file; supersedes ADR-0006).

Assumes M3–M5 landed as in [m3-equipment.md](m3-equipment.md), [m4-brew.md](m4-brew.md) and
[m5-rating.md](m5-rating.md), especially their export sections (schema **v5**: `catalogItems`, `coffees`,
`coffeeCatalogItems`, `lots`, `grinders`, `brewMethods`, `recipes`, `brews` with `pourMarksMs`, `ratings`
keyed by `brewId`, `ratingFlavorTags`; no `brewMarks`/`brewFlavorTags`) and
`RatingReminders.cancelAll()` (M5 §3.3).

Goal: the user exports all data as a ZIP (share or save anywhere), exports brews as a CSV for
spreadsheets, restores a ZIP by merging or replacing (undoable), and can turn on an automatic backup to a
location they pick once (iCloud Drive, Google Drive, device storage). No account, no SDK, no network code.

## 0. Product decisions (owner delegated until the first final version)
Each item is a **Coordinator decision — validate at final test**.

| # | Decision |
|---|---|
| E1 | **Settings → new last section "Data" → one row "Backup & export"** (subtitle = backup status, red when it fails) → a "Backup & export" page with Export, Restore and Automatic backup sections. No new tab. |
| E2 | **Export asks "Share…" or "Save to…" first**, then builds the file with a progress dialog and opens the system UI. Share = system share sheet (Drive, mail, AirDrop…); Save to = system "save as" picker. |
| E3 | **File names** (local time): backup `coffee-diary-YYYYMMDD-HHmm.zip`, CSV `coffee-diary-brews-YYYYMMDD-HHmm.csv`, automatic backup `coffee-diary-backup.zip`. |
| E4 | **CSV:** every brew (bag-less and unrated included), oldest first, one row per brew; comma-separated, `.` decimals, UTF-8 with BOM, CRLF; headers and labels (method, origin, flavors…) in the app language; dates `yyyy-MM-dd HH:mm` local; times in whole seconds; multi-values joined with `; `; text cells starting with `= + - @` get a leading `'` (spreadsheet formula safety). Excel IT users open it via Data → From Text/CSV. |
| E5 | **Import:** pick a file → it is checked first → a sheet shows "Made on {date} · app {version}" and counts (coffees, bags, brews, ratings) → **Merge** (primary, handed) or **Replace all data** (secondary, confirm dialog). A `.zip` backup or a bare `data.json` is accepted. |
| E6 | **Merge** adds what is new and keeps the most recently edited version of each item; the phone's settings stay. Items deleted on this phone after the backup was made come back (no tombstones). Custom values with the same name made on two phones both stay (merge them in Coffee lists). The sheet says this in one line. |
| E7 | **Replace** deletes everything on the phone and loads the backup, **settings included** (theme, language, handedness may change at once). |
| E8 | **Nothing is half-imported:** a damaged file, a file from a newer app ("update the app") or one with impossible values is refused whole, with a reason; the data is untouched. |
| E9 | **Undo:** before every import the app keeps a private copy of the current data. The result SnackBar has "Undo" (no confirm: it is right after the import), and the page shows "Undo the last import" until the next import. That row asks first (destructive confirm: "Go back to your data of {date}?" · "Changes made since then will be lost."). Undo **swaps**: it keeps a copy of the current data before restoring, so an undo can itself be undone (the row stays, dated at the undo). *(Amended 2026-11-30, Rita M6.)* |
| E10 | **Automatic backup is off by default.** "Backup location" opens the system picker — iOS: choose a **folder** (the app writes `coffee-diary-backup.zip` in it); Android: choose **where to save the backup file** (Drive, device…). Choosing a location turns automatic backup on and backs up at once. *(Location changed in F1: Drive option + "Coffee Diary" folder, ADR-0036.)* |
| E11 | **When:** 2 minutes after the last change while the app is open, and right away when the app is left; if the app was closed before that, on the next start. No daily schedule (nothing changes while the app is closed). "Back up now" is always available. |
| E12 | **One rolling backup file**, replaced each time (a safety copy for a lost phone, not a history). The switch's hint says so and points to Export for copies to keep. |
| E13 | **Location gone or access lost** (folder deleted, Drive file removed, signed out): automatic backups pause, the Settings row and the page show "Can't reach the backup location. Choose it again." No notification. Other failures retry on the next change. |
| E14 | Photos are not exported yet (M7), but the backup format already has their place. |

## 1. Dependencies and permissions
- **`path_provider`** becomes a direct dependency (`flutter pub add path_provider`, keep the lockfile
  version 2.1.6). Done in S1: `path_provider: ^2.1.6`. It is already in the lockfile through `drift_flutter`: zero added code (ADR-0019).
- **No other Dart dependency** (ADR-0018: own ZIP + CSV; ADR-0019: own channel). No new permission on
  Android or iOS; no Info.plist key.
- Android manifest: a non-exported `androidx.core.content.FileProvider`
  (`android:authorities="${applicationId}.files"`, `grantUriPermissions="true"`, meta-data
  `res/xml/file_paths.xml` = `<cache-path name="exports" path="exports/"/>`). If `FileProvider` does not
  resolve from the Flutter embedding's classpath, add `implementation("androidx.core:core:<the version
  already resolved>")` (no APK growth: the classes ship already). Record which in the PR.

## 2. Data and formats — `lib/core/export/` (Sergio unless marked)

### 2.1 Schema
**No schema change** — DB and export stay at `schemaVersion` **5**. Nothing about backups goes into the DB
(ADR-0021).

### 2.2 Table registry — `export_tables.dart`
One ordered list drives export, import, merge and the tests (golden rule 2):
```dart
/// One exported table (ADR-0010, ADR-0020). List order = import order (parents first).
class ExportTable<R extends DataClass> {
  const ExportTable({required this.key, required this.table, required this.fromJson, this.link,
    this.check, this.columnNormalizers = const {}});
  final String key;                                        // JSON array name
  final TableInfo<Table, R> Function(AppDatabase db) table;
  final R Function(Map<String, dynamic> json) fromJson;    // R.fromJson(json, serializer: exportSerializer)
  final ExportLink? link;                                  // link tables only
  final void Function(R row)? check;                       // S1: per-row domain rule (row_checks.dart)
  final Map<String, Object? Function(Object?)> columnNormalizers; // S1: per-column hook, replaces the generic one
  // plus generic helpers taking DataClass (checkRow, page, insertAll, upsert, deviceStamps, …): covariant
  // function fields are not safe to call through the raw type.
}
/// A link table's parent: rows follow the parent in merge (ADR-0020 §5).
class ExportLink { const ExportLink({required this.parentKey, required this.parentColumn,
  this.itemColumn = 'itemId', this.onlyKind}); … }        // S1: onlyKind = flavor for ratingFlavorTags
final List<ExportTable> exportTables = [ /* catalogItems, coffees, coffeeCatalogItems (link → coffees.coffeeId),
  lots, grinders, brewMethods, recipes, brews, ratings, ratingFlavorTags (link → ratings.brewId) */ ];
const Map<String, Set<String>> dateOnlyColumns = {'lots': {'roastDate', 'purchaseDate'}};
```
- Primary key and `updatedAt` are read generically (`table.$primaryKey`; JSON keys `id`/`brewId`, `updatedAt`).
- **As implemented (S1):** per-table domain rules are the entry's `check` hook (functions in
  `row_checks.dart` that call the shared rule helpers); per-column normalization exceptions (method `fields`
  + always-on) are `columnNormalizers`. `import_checks.dart` keeps the cross-row checks (duplicates,
  single-valued links, link kinds, references). A new table therefore needs only its registry entry.
- **AC:** a test fails when a drift table other than `settings` is missing from `exportTables`, when a
  parent comes after its child, or when a `dateOnlyColumns` entry is not a column.

### 2.3 `data.json` writer — `export_writer.dart`
```dart
class ExportWriter {
  ExportWriter(AppDatabase db, {DateTime Function()? now});
  /// Writes data.json to [file], streaming each table in pages; returns row counts per table key.
  Future<Map<String, int>> writeDataJson(File file, AppSettings settings);
}
```
- Layout (exact, so diffs and round trips are byte-stable): first line
  `{"format":"coffee-diary","schemaVersion":5,"exportedAt":"<ISO UTC ms>","appVersion":"<appVersion>",`,
  then `"settings":<AppSettings.toJson() compact>,`, then per table in `exportTables` order
  `"<key>":[` + newline + one compact row JSON per line separated by `,\n` + newline + `]` (empty table:
  `"<key>":[]`), tables separated by `,\n`, closing `}` + newline. `schemaVersion` = `db.schemaVersion`.
- `exportSerializer` writes every `DateTime` as `toUtc().toIso8601String()` whatever zone it was read in
  (S1), so the output never depends on the phone's zone. The precision is whatever the DB holds: usually
  milliseconds, **microseconds when the stored value has them** (Dart `toIso8601String` prints 3 or 6
  fraction digits). Import accepts both; merge compares at milliseconds (§2.9).
- Rows: `row.toJson(serializer: exportSerializer)` → `jsonEncode`; ordered by primary key ascending (links
  by both columns); pages of 500 inside **one** `db.transaction` (consistent snapshot); `IOSink` to the file.
- `lib/core/export/app_version.dart`: `const String appVersion = '0.x.y';` — a test asserts it equals the
  `pubspec.yaml` version before `+` (Carlo bumps both).
- Built-in rows (catalog, methods) are exported like any row.

### 2.4 ZIP — `zip.dart` (ADR-0018)
```dart
class ZipWriter { // streams to a file; no ZIP64
  static Future<ZipWriter> create(File out);
  Future<void> addFile(String name, File source, {bool deflate = true});
  Future<void> addBytes(String name, List<int> bytes, {bool deflate = true});
  Future<void> close();               // central directory + end record
}
class ZipEntry { final String name; final int size; final int compressedSize; }
class ZipReader {
  static Future<ZipReader> open(File file);                 // throws ZipFormatException
  List<ZipEntry> get entries;
  Future<Uint8List> read(ZipEntry e, {required int maxBytes});            // CRC-checked
  Future<void> extract(ZipEntry e, File to, {required int maxBytes});     // streaming, CRC-checked
  Future<void> close();
}
```
- Methods 0/8 only; UTF-8 names (bit 11); DOS time from the entry's local time; CRC-32 table in this file.
- Reader: locate the end record (scan ≤ 64 KiB + 22 bytes from the end), read the central directory, use its
  sizes/offsets (data descriptors OK); refuse encrypted, ZIP64, unknown methods, overlapping/out-of-range
  offsets, size or CRC mismatch, more than `maxEntries`. Inflation stops with `ZipLimitException` as soon
  as `maxBytes` is exceeded.
- **Names are never paths.** The importer only looks up `data.json` and names matching
  `^photos/[A-Za-z0-9_-]{1,64}\.(jpg|jpeg|png)$` (M7); everything else (e.g. `__MACOSX/`) is ignored.
- Assembly runs in `Isolate.run` (paths in, path out).

### 2.5 Photos slot (designed now, implemented in M7)
- ZIP: `photos/<name>` stored (not deflated), streamed from disk. `data.json` rows reference them with a
  relative `photoPath` = `photos/<name>`; **the DB stores the same relative path** (relative to the app's
  photo directory's parent), so export/import copy nothing in JSON.
- Photo files are **immutable**: a new or changed photo is a new file with a fresh uuid name. So merge can
  never overwrite a device photo with different content, and same name = same photo.
- Export: a row whose photo file is missing on disk is exported with `photoPath: null` (one place:
  `PhotoStore.exists`), keeping the round trip identical.
- Import: check each non-null `photoPath` has its ZIP entry (else `brokenReference`); before the
  transaction extract **all** referenced photos into a staging directory; after commit move only those of
  rows written (replace: all; merge: rows the file won) into place, then delete staging and run the photo
  sweep — after **every** import, not only replace. Any failure before commit deletes staging. A bare
  `data.json` carries no photos: on **replace** its photo paths import as `null`; on **merge** a row the file
  wins keeps the device row's photo paths (new rows get `null`) — coordinator decision, M7 review 2026-11-30
  ([m7 §2.4](m7-photo-ocr.md)).
- **M7 details** ([m7 §2.4](m7-photo-ocr.md), applied 2026-11-30): the staging directory is
  `<documents>/photos/.staging-<epochMs>/` (same volume as `photos/`, so the move is a rename); a non-null value
  not matching the whitelist → `invalidData`; an entry over `maxPhotoBytes` → `tooLarge`; staged bytes must
  start with JPEG `FF D8 FF` or PNG `89 50 4E 47` (else `invalidData`, table `photos`, row = name); after commit
  an existing `photos/<name>` is kept (immutable: same name = same photo). ZIP photo entries are written after
  `data.json`, sorted by name. The import snapshot is a normal backup, so Undo restores photos too.
- M6 code: `ExportTable` and the reader's whitelist accept the slot; `const List<PhotoColumn> photoColumns
  = []` in `export_tables.dart` (M7 adds `coffees.photoPath`; brew photos are deferred). No photo code in M6.

### 2.6 Forward migration of old exports — `export_migrations.dart` (ADR-0020)
```dart
typedef JsonMap = Map<String, Object?>;
/// exportSteps[v] turns a data.json map of version v into version v + 1.
final Map<int, JsonMap Function(JsonMap)> exportSteps = {1: _same, 2: _same, 3: _v3To4, 4: _same};
JsonMap migrateExport(JsonMap json, int from);   // applies steps from..current-1, sets schemaVersion
```
- Missing arrays mean "empty" in every version (so steps 1→2, 2→3, 4→5 are identity).
- `_v3To4` mirrors the DB step `from3To4`: each brew without `methodId` gets `method:v60` (`builtInId`), each
  brew without `pourMarksMs` gets `[]`.
- Rule (ARCHITECTURE + CONVENTIONS): every `schemaVersion` bump adds a step here (identity allowed) and a
  fixture test. **AC:** a test fails when `exportSteps.keys` ≠ `{1 … schemaVersion − 1}`.
- Known later steps: M7 adds `5: _same` (v6, `coffees.photoPath`; missing = null) and M8 adds `6: _same`
  (v7, index only). M9–M11 change no schema.

### 2.7 Import reader — `import_reader.dart`
```dart
const int maxDataJsonBytes = 32 << 20;  // 32 MiB (~50k brews)
const int maxPhotoBytes = 25 << 20;     // M7
const int maxEntries = 20000;
class ImportReader {
  ImportReader(AppDatabase db);
  /// Reads, migrates, normalizes and checks [file]. Never writes. Throws [ImportException].
  Future<ImportPlan> read(File file);
}
class ImportPlan {
  final int sourceSchemaVersion; final DateTime? exportedAt; final String? appVersion;
  final AppSettings settings;                       // normalized
  final Map<String, List<DataClass>> rows;          // by ExportTable.key, normalized + checked
  int count(String key);
}
```
1. **In `Isolate.run`:** sniff the container — `PK\x03\x04` → ZIP (`data.json` entry required); `{` after
   optional BOM/whitespace → bare JSON; else `unreadable`. Size limits → `tooLarge`. `jsonDecode` (not an
   object → `unreadable`); `format != "coffee-diary"` → `notBackup`; `schemaVersion` not an int ≥ 1 →
   `notBackup`; `> AppDatabase.latestSchemaVersion` (a static const that `schemaVersion` returns) →
   `newerVersion(version)`; else `migrateExport`. Returns the migrated map.
2. **Main isolate:** normalize (§2.8) → decode every array with `ExportTable.fromJson` (a missing array =
   empty; not a list, not an object, or a decode error → `invalidData(table, index)`) → checks (§2.8) →
   references (§2.8) → `ImportPlan`.

### 2.8 Normalize and check — `import_normalizer.dart`, `import_checks.dart` (ADR-0020 §2–3)
**Normalizer** (the only place that changes imported values), on the JSON maps before `fromJson`, driven
by drift column metadata so new columns are covered automatically:
- `DriftSqlType.dateTime` columns → parsed and re-written as UTC ISO; `dateOnlyColumns` → `DateTime.utc(y, m, d)`
  of the UTC date. Unparsable → `invalidData`. **A value without a zone is read as UTC** (S1: `2026-02-21`
  → `2026-02-21T00:00:00Z`, `…T10:00` → `…T10:00Z`); `DateTime.parse` would read it as local time and shift
  the day.
- Nullable string columns without a type converter → `blankToNull`.
- `brewMethods.fields`: plus every `BrewField.alwaysOn` field (the app never stores a method without dose);
  unknown names are dropped by the converter. `pourMarksMs`: the converter sorts and drops non-ints.
- `settings`: `AppSettings.fromJson` → `normalizeSettings` (the supported-locale rule moved from
  `SettingsController._normalized` to a public function in `core/settings/app_settings.dart`; the
  controller calls it).
- JSON key = drift Dart getter name (camelCase of the SQL name); a test asserts this matches the generated
  `toJson` keys for every table.
- Kept as is: unknown built-in catalog keys and method keys, unknown `MethodIcon` names (display falls back).

**Checks** (refuse = `ImportException`, with table key and row key):
- Duplicate primary key in a table → `invalidData`.
- Built-in rows: `builtInKey != null` ⇒ `id == builtInId(kind or 'method', builtInKey)` and `label`/`name`
  null; custom rows: `builtInKey == null` ⇒ name/label required → `invalidData`.
- Domain rules, through the same functions the repositories call (move private helpers to public pure
  functions; the repositories then call them — no copies):
  - `requireName(String?)` in `core/utils/text.dart` (coffees, grinders, recipes, custom methods, custom
    catalog labels);
  - `checkLotNumbers(weightGrams:, lowStockThresholdGrams:, price:)` in `core/stock/lot_rules.dart`
    (from `LotsRepository._checked*`);
  - `checkBrewValues(brew.values)` and `checkBrewTiming(brew.timing)` (all stored values, no `only`, B11);
    `checkBrewValues` on recipe values; `checkRating(entry.toDraft())`;
  - `checkSingleValued(Map<CatalogKind, Iterable<String>>)` in `core/catalog/` (from
    `CoffeesRepository._checked`) over each coffee's links; rating tags must point to `kind == flavor`.
- Cross-row (`import_checks.dart`, after references resolve): **a brew's recipe must belong to the brew's
  method** (`brew.recipeId != null` ⇒ `recipes[brew.recipeId].methodId == brew.methodId`) → else
  `invalidData` (table `brews`, the brew's key). Same function `BrewsRepository` calls on save
  (`checkRecipeMethod`, no copy); checked on the file rows only (exports are complete).
  Any `ArgumentError`/`RangeError` → `invalidData`. This includes a brew/recipe value with more decimals
  than its `BrewField.decimals` (`checkBrewValues` rejects, never rounds; spec m3 §2).
- **References** (one rule for both modes): every non-null foreign key and every link resolves to a row
  **in the file** (exports are always complete) → else `brokenReference`. The FK list is a const
  `exportReferences` (table key → column → parent table key) in `export_tables.dart`; a test compares it
  with SQLite's `PRAGMA foreign_key_list(<table>)` for every table, so a new FK cannot be forgotten.

### 2.9 Apply — `importer.dart` (ADR-0020 §4–7)
```dart
enum ImportMode { merge, replace }
class Importer {
  Importer(AppDatabase db, {required Future<void> Function() cancelReminders});
  Future<void> apply(ImportPlan plan, ImportMode mode);   // one transaction; throws ImportException(failed)
}
```
- One `db.transaction`; first statement `PRAGMA defer_foreign_keys = ON` (FK check at commit = backstop).
- **Replace:** `cancelReminders()` (= `RatingReminders.cancelAll`) **before** the transaction; delete every
  `exportTables` table (reverse order) and all `settings` rows; insert all plan rows in order; write the
  plan's settings with `SettingsRepository.save`; re-seed built-ins (`CatalogRepository.seedBuiltIns`,
  `MethodsRepository.seedBuiltIns`, insert-or-ignore).
- **Merge:** per entity table: read device `pk → updatedAt` (one query), then insert new rows, upsert rows
  whose file `updatedAt` is strictly newer **at millisecond precision** (`millisecondsSinceEpoch` on both
  sides; the export may carry microseconds when the DB has them (§2.3) and either side may store more
  digits: they are floored, so **sub-millisecond differences are ties**, a tie keeps the device and merging
  the same file twice is a no-op) (`insertOnConflictUpdate` — **never** `InsertMode.replace` or
  `insertOrReplace`, which delete and cascade children), skip the rest; record winners (inserted or
  upserted). Link tables: for each winning parent, delete the device links of that parent and insert the
  file's links of that parent; links of losing parents are ignored. Settings untouched.
- After commit, `DataTransfer` publishes settings (replace only) via its `publishSettings` callback =
  `ref.read(settingsProvider.notifier).change((_) => plan.settings)` (M1 note; saves the same values again).
- Any exception inside → rollback → `ImportException(ImportProblem.failed)` with the cause logged via
  `debugPrint`.
- No depletion tracking, no reminders scheduled (imported brews have past `createdAt`; a brew saved on
  another phone minutes ago may still get its reminder — accepted).

### 2.10 Errors — `import_exception.dart`
```dart
enum ImportProblem { unreadable, notBackup, newerVersion, tooLarge, invalidData, brokenReference, failed }
class ImportException implements Exception {
  const ImportException(this.problem, {this.table, this.row, this.version});
  final ImportProblem problem; final String? table; final String? row; final int? version;
}
```
One function `importErrorMessage(AppLocalizations, ImportException)` (Dario's strings, §6) maps it to text.

### 2.11 CSV — `csv.dart`, `brews_csv.dart` (ADR-0018)
- `csv.dart` (pure): `const String csvBom = '﻿'`; `String encodeCsvRow(List<String?> cells)` (RFC 4180,
  CRLF appended; `null` → empty; quote when a cell has `,` `"` CR LF or leading/trailing space; formula
  prefix per E4 on text cells only); `String csvNumber(num? v, {int decimals = 1})` (`.` separator, no
  exponent, trailing `.0` dropped: 18.0 → `18`, 16.666 → `16.7`); `String csvDateTime(DateTime utc)`
  (`yyyy-MM-dd HH:mm` local); `String csvDate(DateTime dateOnly)` (`yyyy-MM-dd`, no shift). Cells pass
  through `csvText` (formula prefix) or `csvNumber` — the column list says which.
- `brews_csv.dart`: columns as data —
  ```dart
  class CsvColumn { const CsvColumn(this.key, this.cell, {this.numeric = false}); final String key;
    final String? Function(BrewCsvRow r, AppLocalizations l10n) cell; final bool numeric; }
  const List<CsvColumn> brewCsvColumns = [ /* keys below */ ];
  Future<void> writeBrewsCsv(IOSink sink, List<BrewCsvRow> rows, AppLocalizations l10n);
  ```
  Keys (in order; header text = `l10n.csvColumn(key)`): `brewedAt, coffee, roaster, origin, process,
  roastLevel, variety, roastDate, method, recipe, grinder, grindSetting, dose, water, yield, ratio,
  temperature, totalTime, bloomEnd, pours, brewNotes, overall, aroma, acidity, body, sweetness, aftertaste,
  flavors, ratingNotes, brewId`. Labels via `methodLabel`, `catalogLabel`; ratio = the diary's ratio
  (`brewRatio` with the method's basis), 1 decimal; times = whole seconds (floor); pours = seconds joined
  with `; `; scores from `RatingEntry.scores`. *(F1 adds `grindClicks`, `grindRpm` right after `grindSetting`.)*
- `BrewCsvRow` = `BrewEntry` (M4/M5) + coffee items + rating flavors. Data comes from
  `BrewsRepository.watchDiary().first` (reversed: oldest first) and
  `CatalogRepository.itemsByOwner(CatalogLink link)` → `Map<ownerId, List<CatalogItem>>` — one new method
  over M5's private link-table list (`enum CatalogLink { coffees, ratings }`), no copied query.
- Streams row by row to the file; no whole-file string.

### 2.12 Orchestrator and providers — `data_transfer.dart`, `export_providers.dart`
```dart
enum ExportDestination { share, saveAs }
class DataTransfer {
  DataTransfer({required AppDatabase db, required FileTransfer files, required Future<Directory> Function() tempDir,
    required Future<Directory> Function() supportDir, required AppSettings Function() settings,
    required Future<void> Function() cancelReminders,
    required Future<void> Function(AppSettings) publishSettings, // settingsProvider.notifier.change((_) => s)
    DateTime Function()? now});
  Future<File> buildBackup({required Directory dir, String? fileName}); // data.json + ZIP; default E3 name
  Future<File> buildBrewsCsv(AppLocalizations l10n);
  Future<File> newExportFile(String fileName);   // empties <temp>/exports/, returns <temp>/exports/<fileName> (not created)
  Future<bool> deliver(File file, ExportDestination to, String mimeType); // share → true; saveAs → saved?
  Future<ImportPlan> readImport(File file);
  Future<void> applyImport(ImportPlan plan, ImportMode mode);   // snapshot first, then Importer.apply
  Future<DateTime?> snapshotDate();                              // null when no undo is available
  Future<void> undoLastImport();                                 // swap: snapshot current data, replace-import the old snapshot
}
```
- After every replace commit (import or undo) `DataTransfer` calls `publishSettings(plan.settings)`; screens
  never touch settings for an import.
- **Atomic files (S1):** `buildBackup` writes `<name>.json`, zips to `<name>.part` and renames to `<name>`
  (temp files deleted in `finally`); the import snapshot is built as `before-import.zip.new` and renamed over
  `before-import.zip` **only when the import commits** (a failed import keeps the previous Undo).
- **Undo swaps (E9):** `undoLastImport` reads the snapshot (`readImport`), builds a snapshot of the current
  data as `before-import.zip.new`, replace-imports the old one (`Importer.apply`, replace) and, only when it
  commits, renames `.new` over `before-import.zip`; then `publishSettings`. A failed undo keeps the old
  snapshot and the data untouched. So the Undo row survives an undo (dated at the undo) and undoing twice
  returns to the imported data. One code path with `applyImport` (snapshot-then-apply), no copy.
- Directories: exports in `<temp>/exports/` (emptied at the start of each export, not after: the share
  target may still be reading); imports copied by the channel; snapshot `<support>/safety/before-import.zip`
  (overwritten by each import); backup build in `<temp>/backup/`.
- `newExportFile` is the only code that prepares `<temp>/exports/`; the user-facing ZIP and CSV exports
  use it, and so does the M9 share card (the exports dir is shared). File names come from
  `lib/core/export/export_names.dart`: `String exportStamp(DateTime local)` (`yyyyMMdd-HHmm`) and the E3
  names built from it (`backupFileName(now)`, `brewsCsvFileName(now)`); the automatic backup keeps its
  fixed `BackupService.fileName`.
- Providers: `dataTransferProvider`, `importSnapshotDateProvider` (`FutureProvider`, invalidated after
  import/undo). `tempDir`/`supportDir` come from `path_provider`, overridden in tests.

## 3. Platform — `coffee_diary/files` (ADR-0019, Sergio)

### 3.1 Dart — `lib/core/platform/file_transfer.dart`
```dart
class BackupLocation { const BackupLocation({required this.ref, required this.label}); final String ref; final String label;
  Map<String, Object?> toJson(); factory BackupLocation.fromJson(Map<String, Object?> j); }
enum BackupWriteStatus { ok, unavailable, failed }
/// The picked location does not allow a durable grant (e.g. a provider without persistable permissions).
class BackupLocationRejected implements Exception { const BackupLocationRejected(); }
abstract interface class FileTransfer {
  Future<void> share(File file, {required String mimeType});
  Future<bool> saveAs(File file, {required String fileName, required String mimeType}); // false = cancelled
  Future<File?> openFile();                         // a local copy of the picked file; null = cancelled
  Future<BackupLocation?> chooseBackupLocation({required String fileName}); // null = cancelled
  Future<({BackupWriteStatus status, BackupLocation? refreshed})> writeBackup(BackupLocation at, File file);
  Future<void> releaseBackupLocation(BackupLocation at);
  Future<int?> beginBackgroundWork();               // iOS task id; null on Android
  Future<void> endBackgroundWork(int? id);
}
class ChannelFileTransfer implements FileTransfer { … }       // MethodChannel('coffee_diary/files')
final fileTransferProvider = Provider<FileTransfer>((ref) => const ChannelFileTransfer());
```
- Method names = Dart names; arguments `{path, mimeType, fileName, ref}`; `chooseBackupLocation` returns
  `{ref, label}`; `writeBackup` returns `{status, ref?}`. `PlatformException` code `notPersistable` (the
  provider refused a durable grant) → `BackupLocationRejected` exception; other `PlatformException`s
  propagate (callers show a localized error). Busy (a picker already open) → code `busy`.

### 3.2 Android — `MainActivity.kt` registers `FilesChannel.kt` (~220 lines)
- `share`: `FileProvider.getUriForFile` (the file must be under `cache/exports/`), `ACTION_SEND` with
  `EXTRA_STREAM`, `FLAG_GRANT_READ_URI_PERMISSION`, `Intent.createChooser`.
- `saveAs`: `ACTION_CREATE_DOCUMENT` (type, `EXTRA_TITLE`) → copy the file into the returned URI on a
  background executor → `true`; cancel → `false`.
- `openFile`: `ACTION_OPEN_DOCUMENT`, `CATEGORY_OPENABLE`, `EXTRA_MIME_TYPES` = `application/zip`,
  `application/x-zip-compressed`, `application/json`, `application/octet-stream` → copy to
  `cache/imports/import.bin` → path.
- `chooseBackupLocation`: `ACTION_CREATE_DOCUMENT` (`application/zip`, title = `fileName`) with
  `FLAG_GRANT_READ/WRITE_URI_PERMISSION | FLAG_GRANT_PERSISTABLE_URI_PERMISSION` →
  `takePersistableUriPermission(uri, READ|WRITE)` (`SecurityException` → error `notPersistable`) →
  `ref = uri.toString()`, `label = "<provider app label> · <DISPLAY_NAME>"`.
- `writeBackup`: grant missing from `persistedUriPermissions`, `FileNotFoundException` or
  `SecurityException` → `unavailable`; open `"wt"`, fall back to `"rwt"` on `IllegalArgumentException`/
  `UnsupportedOperationException` (never plain `"w"`: it may not truncate and the ZIP end record must be
  last); other `IOException` → `failed`.
- `releaseBackupLocation`: `releasePersistableUriPermission`, ignore errors. Background work: no-op.
- Activity results via `startActivityForResult`/`onActivityResult` (FlutterActivity is not a
  `ComponentActivity`); one pending request at a time (else `busy`).

### 3.3 iOS — `AppDelegate.swift` registers `FilesChannel.swift` (~200 lines)
- Channel on `engineBridge.applicationRegistrar.messenger()` in `didInitializeImplicitFlutterEngine`
  (M4 learning); present pickers from the key window's root view controller (top-most presented).
- `share`: `UIActivityViewController([fileURL])`; iPad popover anchored to the root view's center.
- `saveAs`: `UIDocumentPickerViewController(forExporting: [url], asCopy: true)` → picked = `true`.
- `openFile`: `UIDocumentPickerViewController(forOpeningContentTypes: [.zip, .json], asCopy: true)` → path.
- `chooseBackupLocation`: `forOpeningContentTypes: [.folder]` → `startAccessingSecurityScopedResource` →
  `bookmarkData(options: .minimalBookmark)` → `ref` = base64 bookmark, `label` = folder name (localized
  provider name when available) → stop accessing.
- `writeBackup` (background queue): resolve the bookmark (failure → `unavailable`; `isStale` → new
  bookmark returned as `ref`), start accessing (false → `unavailable`), folder missing → `unavailable`;
  `NSFileCoordinator` write with `.forReplacing`: copy to `.coffee-diary-backup.tmp` in the folder, then
  `FileManager.replaceItemAt` the target (atomic); other errors → `failed`; always stop accessing.
- `beginBackgroundWork`/`endBackgroundWork`: `UIApplication.beginBackgroundTask` (expiration handler ends
  the task) / `endBackgroundTask`.

## 4. Automatic backup — `lib/core/backup/` (ADR-0021, Sergio)
> Backup location changed in F1 (ADR-0036, spec f1 §4.9): `BackupTarget` drive/folder, tree refs on Android. Drive option changed in F2 (ADR-0037).

### 4.1 State — `backup_state.dart`
```dart
enum BackupError { unavailable, failed }
class BackupState { // device-local, never exported
  const BackupState({this.location, this.auto = false, this.pending = false, this.lastSuccessAt,
    this.lastAttemptAt, this.lastError, this.running = false});
  final BackupLocation? location; final bool auto; final bool pending;
  final DateTime? lastSuccessAt; final DateTime? lastAttemptAt; final BackupError? lastError;
  final bool running;                     // memory only, not persisted
  Map<String, Object?> toJson(); factory BackupState.fromJson(Map<String, Object?> j); // never throws
  BackupState copyWith(...);
}
abstract interface class BackupStateStore { Future<BackupState> load(); Future<void> save(BackupState s); }
class FileBackupStateStore implements BackupStateStore { … } // <support>/backup_state.json, temp + rename
class MemoryBackupStateStore implements BackupStateStore { … } // tests
```

### 4.2 Service — `backup_service.dart` (pure Dart: no widget import, no `DateTime.now()`/`Timer` directly)
```dart
class BackupService {
  BackupService({required BackupStateStore store, required FileTransfer files,
    required Future<File> Function() buildBackup,  // DataTransfer.buildBackup(dir: <temp>/backup, fileName: 'coffee-diary-backup.zip')
    required Stream<void> changes,                 // db.tableUpdates() mapped to void
    DateTime Function()? now, Timer Function(Duration, void Function())? startTimer});
  static const Duration debounce = Duration(minutes: 2);
  static const String fileName = 'coffee-diary-backup.zip';
  Stream<BackupState> get states; BackupState get state;
  Future<void> start();                     // load; subscribe; pending && canAuto → arm debounce
  void appHidden();                         // pending && canAuto → run now inside begin/endBackgroundWork
  void appResumed();                        // pending && canAuto → arm debounce
  Future<BackupState> chooseLocation();     // pick; release the old one; auto = true; run now
  Future<void> setAuto(bool on);
  Future<BackupState> backUpNow();          // needs a location; ignores auto and a previous `unavailable`
  Future<void> forgetLocation();            // release; location = null; auto = false; lastError = null
  void dispose();
}
```
- `canAuto` = `auto && location != null && lastError != unavailable`.
- **Change:** `_generation++`; if not `pending` → `pending = true`, persist; if `canAuto` → (re)arm the
  2-minute timer.
- **Run** (never two at once; a trigger during a run sets "run again"): `gen = _generation`; `running = true`;
  `buildBackup()` → `files.writeBackup` → `ok`: `lastSuccessAt = now`, `lastError = null`, store `refreshed`
  location, `pending = false` only if `_generation == gen`; `unavailable`/`failed`: `lastError` set, `pending`
  kept. Build exceptions → `failed`. Always `lastAttemptAt = now`, `running = false`, persist, emit.
- Wiring: `backupServiceProvider` (`start()` once; `ref.onDispose(dispose)`); `backupStateProvider`
  (`StreamProvider`). The app widget forwards `AppLifecycleListener(onHide: …, onResume: …)`.
- An import is just changes: no special case. A startup with no edits must not set `pending`
  (subscribe after `beforeOpen` seeding; tested).

## 5. UI

### 5.1 Kit — `lib/core/ui/` (Dario)
- `action_tile.dart`: `ActionTile({required IconData icon, required String title, String? subtitle,
  bool error = false, bool navigates = false, VoidCallback? onTap})` — a settings-style row; `error` paints
  the subtitle in `colorScheme.error`; `navigates` adds the chevron; `onTap == null` = disabled. Replaces the
  private `_navTile` in `settings_screen.dart` (second use).
- `setting_tile.dart`: optional `String? subtitle`, shown on `bool` rows (choice rows keep the value label).
- `progress_dialog.dart`: `Future<T> runWithProgress<T>(BuildContext context, {required String message,
  required Future<T> Function() task})` — non-dismissible dialog (spinner + message, back blocked), closed
  when the task ends; rethrows. Used by every export/import/backup action.
- `date_field.dart` (M2 review L6): `firstDate` = the earlier of `DateTime(2000)` and the current value, so
  an imported 1998 roast date opens the picker without an assert. Data is never clamped.

### 5.2 Screens — `lib/features/settings/ui/` (Sergio)
- `settings_screen.dart`: last section `SectionHeader(settingsSectionData)` with one `ActionTile`
  (`Icons.backup_outlined`, `dataTitle`, subtitle = `backupStatusText(l10n, state)`, `error` when
  `lastError != null`, navigates → `/settings/data`).
- `data_screen.dart` (`/settings/data`, `ListView`):
  - Export: `ActionTile` `dataExportBackup` (hint subtitle) and `dataExportCsv`. Tap →
    `showPickSheet<ExportDestination>` (labels `exportShare`/`exportSaveAs`, icons share/save) →
    `runWithProgress(exportWorking, build)` → `deliver` → `exportSaved` SnackBar after save-as. Failures →
    `exportFailed`.
  - Restore: `dataImport` → `openFile` → `runWithProgress(importReading, readImport)` → on
    `ImportException` an error dialog (`importErrorTitle`, message, small `importErrorDetails` line when
    table/row are set) → `showImportSheet` → mode → (replace: `showConfirmDialog` destructive) →
    `runWithProgress(importApplying, applyImport)` → SnackBar
    `importMerged`/`importReplaced` with `commonUndo` → `undoLastImport` (no confirm) → `importUndone`. Row
    `dataUndoImport` (subtitle `dataUndoImportHint(date)`) only while a snapshot exists; tap →
    `showConfirmDialog` destructive (`importUndoConfirmTitle(date)`, `importUndoConfirmMessage`, confirm
    `commonUndo`) → `undoLastImport` → `importUndone`. The SnackBar action and the row share one undo
    function; only the row passes through the confirm.
  - Automatic backup: `ActionTile` `backupLocation` (subtitle = label or `backupLocationNone`; tap →
    `chooseLocation`; `BackupLocationRejected` → `backupLocationRejected` SnackBar);
    when a location exists: `SettingTile<bool>` `backupAuto` (subtitle `backupAutoHint`), `ActionTile`
    `backupNow` (subtitle = status: `backupRunning` / `backupLast(when)` / `backupNever` / error text in
    error color) and `ActionTile` `backupForget` (confirm).
- `import_sheet.dart`: `Future<ImportMode?> showImportSheet(BuildContext, ImportPlan)` — modal bottom sheet
  from kit pieces: title, `importMadeOn(date, version)`, counts line (`importCountCoffees`, `…Bags`, `…Brews`,
  `…Ratings` joined by ` · `), then the merge hint and a handed primary **Merge** (`HandedActionArea`), then
  the replace hint and a secondary **Replace all data** in error color. Scrollable at 360×640.
- `backupStatusText(l10n, BackupState, {now})` in `lib/features/settings/ui/backup_status.dart`: one place
  for the status line (Settings row and page). `when` = M4's `diaryDayLabel` (Today/Yesterday/date, in
  `lib/core/brew/brew_labels.dart`) + `DateFormat.Hm` — reused, not copied.
- All async actions catch `on Exception` with a localized message; no `on Object`.

### 5.3 Routes — `lib/app/router.dart`
`AppRoutes.data = '/settings/data'`, top-level route outside the shell (M2 rule).

## 6. Strings (EN template + IT), Dario
- **Settings/page:** `settingsSectionData` ("Data"), `dataTitle` ("Backup & export"), `dataSectionExport`,
  `dataSectionRestore` ("Restore"), `dataSectionBackup` ("Automatic backup"), `dataExportBackup` ("Export
  backup"), `dataExportBackupHint` ("All your data in one ZIP file"), `dataExportCsv` ("Export brews
  (CSV)"), `dataExportCsvHint` ("One row per brew, for spreadsheets"), `dataImport` ("Import a backup"),
  `dataImportHint` ("A Coffee Diary ZIP file"), `dataUndoImport` ("Undo the last import"),
  `dataUndoImportHint` (`{date}` String: "Back to your data of {date}").
- **Export:** `exportShare` ("Share…"), `exportSaveAs` ("Save to…"), `exportWorking` ("Preparing the
  file…"), `exportSaved` ("File saved"), `exportFailed` ("Couldn't create the file. Check the free space
  and try again.").
- **Import:** `importReading` ("Checking the backup…"), `importApplying` ("Importing…"), `importTitle`,
  `importMadeOn` (`{date}`, `{version}` Strings), plurals `importCountCoffees`, `importCountBags`,
  `importCountBrews`, `importCountRatings`, `importMerge` ("Merge"), `importMergeHint` ("Adds what's new
  and keeps the latest edit of each item. Your settings stay. Items you deleted after this backup come
  back."), `importReplace` ("Replace all data"), `importReplaceHint` ("Deletes everything on this phone,
  then loads the backup, settings included."), `importReplaceConfirmTitle` ("Replace all data?"),
  `importReplaceConfirmMessage` ("Everything on this phone will be replaced by the backup. You can undo it
  right after."), `importReplaceConfirm` ("Replace"), `importMerged` ("Backup merged"), `importReplaced`
  ("Data replaced"), `importUndone` ("Import undone").
- **Import errors:** `importErrorTitle` ("Can't import this file"), `importErrorUnreadable`,
  `importErrorNotBackup`, `importErrorNewer` (`{version}` int: "This backup comes from a newer version of
  Coffee Diary (data version {version}). Update the app, then try again."), `importErrorTooLarge`,
  `importErrorInvalid` ("…values the app can't accept. Nothing was changed."), `importErrorBrokenLink`
  ("The backup is incomplete: some items point to data that isn't in it. Nothing was changed."),
  `importErrorFailed` ("The import failed. Nothing was changed."), `importErrorDetails` (`{table}`, `{row}`).
- **Backup:** `backupLocation`, `backupLocationNone` ("Choose where to keep a copy, e.g. iCloud Drive or
  Google Drive"), `backupLocationRejected`, `backupAuto` ("Back up automatically"), `backupAutoHint`
  ("Replaces one backup file a few minutes after each change. For copies to keep, use Export backup."),
  `backupNow`, `backupRunning`, `backupLast` (`{when}`), `backupNever`, `backupOff` ("Automatic backup
  off"), `backupErrorUnavailable` ("Can't reach the backup location. Choose it again."),
  `backupErrorFailed` ("The last backup failed. It will be retried."), `backupForget` ("Stop using this
  location"), `backupForgetMessage`, `backupDone` ("Backup saved").
- **CSV:** one ICU select `csvColumn(key)` with the §2.11 keys; units in the text ("Dose (g)",
  "Temperature (°C)", "Total time (s)", "Pours (s)"); IT by Dario. A test checks every key is non-empty in
  both locales.

## 7. Deferred (not M6)
- Photos in the ZIP (M7, §2.5 contract). Daily/versioned backup generations; restore picker listing
  backups in the location. "Open in Coffee Diary" from Files/Drive (document types).
- Merge tombstones (deletions that propagate); duplicate custom-label auto-merge; partial imports.
- CSV of coffees/bags; CSV import; ZIP64 / encrypted / password-protected backups.
- Low-storage pre-check before export (a failed write already reports `exportFailed`).

## 8. Tasks (order: S1 → D1 ∥ S2 → S3; Tommaso starts unit tests after S1/S2)

**S1 — Sergio: formats and import/export core.** §2 (registry, writer, ZIP, steps, reader, normalizer,
checks + rule extraction, importer, errors, CSV, `DataTransfer` incl. `newExportFile`, `export_names.dart`,
`appVersion`, `normalizeSettings`, `CatalogRepository.itemsByOwner`, `AppDatabase.latestSchemaVersion`), `path_provider`. AC:
- No schema change; CI drift step unchanged; M2–M5 tests pass untouched except the moved rule helpers.
- `exportTables` is the only table list in export, import and merge; no per-table `if`/`switch` outside it.
- Rule helpers are moved, not copied (`git grep` shows one definition each; repositories call them).
- No `insertOrReplace`/`InsertMode.replace` in `lib/core/export/`.
- `lib/core/export/` imports no Flutter widget library except `AppLocalizations` in `brews_csv.dart`.
- Hand-off lists `git diff --stat main...HEAD`; every claim checked against the diff.

**D1 — Dario: kit and strings.** §5.1, §6, DESIGN.md (data page, import sheet, progress dialog, ActionTile,
status colors). AC:
- `core/ui/` knows no entity; tokens only; dark mode checked; ≥ 48 dp targets.
- EN + IT complete (incl. every `csvColumn` key); the longest IT hints and the import sheet fit at 360 dp.
- `_navTile` gone from `settings_screen.dart` (uses `ActionTile`); DateField L6 test passes.

**S2 — Sergio: files channel + backup service.** §3, §4, manifest + `file_paths.xml`. AC:
- Native code compiles on Android (minSdk 26, target 36) and iOS 15; no new permission or Info.plist key.
- `BackupService` uses only injected clock/timers/store/files; `backup_state.json` is the only device-local
  file; nothing backup-related is in the DB or in `data.json`.
- Checked by hand before hand-off on one Android device/emulator and the iOS simulator: share, save as,
  open, choose location, write twice (second write replaces), delete the target → `unavailable`.

**S3 — Sergio: screens and wiring.** §5.2, §5.3, lifecycle forwarding, reminders `cancelAll` wiring. AC:
- Every long action goes through `runWithProgress`; no own spinner dialogs; errors localized.
- Import sheet primary follows handedness; Replace always confirms; Undo works from the SnackBar (no confirm)
  and the row (destructive confirm); an undo can be undone (swap).
- Phone-size smoke test of the data page (all backup states) and the import sheet before hand-off.

**T1 — Tommaso: tests.** Reuse `createTestDb`, `Fixtures`, `pumpCoffeeDiary`, `usePhoneView`. Add
`Fixtures.everything()` (every table, every column set at least once and null at least once, built-in and
custom rows, archived flags, `pourMarksMs`, rating with tags), `FakeFileTransfer` (records calls; scripted
results incl. `unavailable`/`notPersistable`/cancel), `FakeTimers` (reuse M5's), temp-dir helper, and
fixtures `test/fixtures/export/v1.json … v5.json` (hand-written, minimal, one per schema version) and
`cli.zip` (made with the `zip` CLI, containing `data.json` + an extra `__MACOSX/` entry).
- **Unit:**
  - `zip_test`: round trip stored + deflated, empty and 5 MB entries, UTF-8 names; `cli.zip` reads;
    `unzip -t` on our output when `unzip` is on PATH (skip otherwise); truncated file, bad CRC, encrypted
    flag, ZIP64 marker, unknown method → `ZipFormatException`; over `maxBytes` → `ZipLimitException` without
    inflating everything; `../x`, `/abs`, `photos/../x` never extracted (name whitelist).
  - `csv_test`: quoting (comma, quote, CR, LF, spaces), CRLF, BOM, null, formula prefix only on text cells,
    `csvNumber` (18.0, 18.5, 16.666, 0.1, 1e-7 → `0`, large), IT locale still `.`; `csvDateTime` local.
  - `brews_csv_test`: EN and IT headers; bag-less unrated brew; brew with rating, attributes, flavors
    (`; `), pours, ratio per basis; oldest first; notes with newline and leading `-`.
  - `export_writer_test`: exact layout (first line, one row per line, empty `[]`), table order = registry,
    rows ordered by key, built-ins included, `schemaVersion == db.schemaVersion`, settings object;
    `exportTables` covers every drift table except `settings`; `app_version` equals pubspec.
  - `export_migrations_test`: `exportSteps` keys = `1..schemaVersion-1`; each fixture v1…v5 reads into a plan
    with the expected rows (v3 brew → `method:v60`, `pourMarksMs: []`; v4 → no ratings).
  - `import_reader_test`: every `ImportProblem` (non-ZIP/non-JSON, wrong `format`, `schemaVersion` 6 →
    `newerVersion(6)`, oversize data.json, duplicate id, bad date, dose 0, score 11, unknown `ratioBasis`,
    built-in with a wrong id, custom coffee with blank name, two origins on one coffee, rating tag pointing to
    a process item, a brew → missing lot, a link → missing item); normalization (non-UTC timestamp → UTC,
    roast date with a time → midnight, blank notes → null, method fields without dose → dose added,
    `locale: "fr"` → null, unknown flavor built-in key kept, unknown icon kept, `doseGrams: 18` int → 18.0);
    bare `data.json` accepted; `__MACOSX` ignored.
  - `importer_test`: replace (wipe + load, settings rows replaced, `cancelReminders` called once, an older
    plan without some built-ins → built-ins re-seeded); merge (new row inserted; newer file row wins; older
    loses; tie keeps device; winning coffee replaces its links, losing coffee keeps device links; rating
    merges by `brewId` independently of its brew; device settings kept; merging the same plan twice → no
    change and no `updatedAt` moved; a merge never deletes a device row); all-or-nothing (a plan made to fail
    at commit via a deferred FK, and an exception thrown mid-insert → DB identical to before, settings too).
  - `round_trip_test` (**mandatory**): `Fixtures.everything()` → export (fake clock) → replace-import into a
    fresh DB → export (same clock) → **byte-identical** `data.json`; same via merge into an empty DB; CSV of
    both DBs identical.
  - `data_transfer_test`: snapshot written before each import; `undoLastImport` restores the exact previous
    export bytes and swaps the snapshot (a second undo restores the imported data byte-identically; a failed
    undo keeps the snapshot and the DB); `newExportFile` empties `exports/`; `exportStamp` and file names per E3 (local
    time, fake clock).
  - `backup_service_test` (fakes, no real waiting): change → `pending` persisted → write after 2 min; a
    change at 1:59 re-arms; `appHidden` with pending → immediate run inside begin/end background work;
    `appResumed` with pending → armed; restart with persisted `pending` → backup after `start`; startup
    without edits → nothing; `unavailable` → error state, pending kept, no automatic retry, `backUpNow`
    retries; `failed` → retried on next change; change during a run → pending stays and one more run;
    `chooseLocation` releases the old location, turns auto on, runs; `forgetLocation`; refreshed iOS ref
    persisted; auto off → no writes; corrupt `backup_state.json` → defaults.
  - `file_transfer_test`: method names/arguments over a mocked channel; cancel → null/false;
    `notPersistable` → `BackupLocationRejected`.
  - `settings_test` (extend): `normalizeSettings` shared by controller and importer.
- **Widget:** `action_tile_test` (error color, chevron, disabled), `setting_tile_test` (bool subtitle),
  `progress_dialog_test` (blocks back, closes, rethrows), `date_field_test` (value in 1998 opens the picker
  without assert), `import_sheet_test` (counts, handed primary in 3 modes, replace hint).
- **Flow** `features/settings/data_flow_test.dart` (fake files channel): export backup → share called with a
  ZIP whose `data.json` matches the DB; save-as cancelled → no SnackBar; CSV → save-as; import a valid file →
  merge → new coffee visible in Stock; replace → confirm → data and language replaced → Undo → back; row Undo → confirm (cancel = nothing) → swapped
  back to the imported data; damaged
  file → error dialog with details, DB unchanged; newer version message; choose location → auto on → status
  "Last backup"; scripted `unavailable` → red row in Settings and on the page; IT labels.
- **Phone** `features/settings/data_phone_test.dart` (360×640, EN and IT): data page with no location, with
  location ok, running, error, undo row; import sheet; error dialog with details — no overflow.
- **Integration** (`integration_test/`, device/emulator, fake files channel): the TESTING happy path (coffee +
  bag → brew with timer → rate → stock decreases) ends with export, and the exported `data.json` has 1
  coffee, 1 lot, 1 brew, 1 rating (M4 deferred item).

## 9. Definition of done
- CI green; `flutter analyze` 0 issues; `dart format` clean; drift step unchanged (no schema change).
- Only `path_provider` added (already in the lockfile); no new permission; native channels tested in Dart and
  checked by hand.
- Round-trip test (byte-identical) and the per-version export fixtures pass.
- EN and IT complete; every new screen/sheet has a phone-size test; no `on Object` in `lib/`.
- The doc updates in §11 are applied on the branch; CHANGELOG has the M6 entry; ROADMAP shows M6 done.
- Hand-offs checked against `git diff`/`git status` by the coordinator; Rita's checklist passes.
- **Device check by the coordinator** before merge (Android emulator + iOS simulator, results in the PR;
  E1–E14 listed for validation by the owner at the final test, M11 §9 I, K). Steps that need the owner's
  real accounts and phones (iCloud Drive, Google Drive, Numbers/Sheets/Excel, cross-device) are run on the
  simulator/emulator where possible (device storage and "On My iPhone" as locations) and otherwise move to
  the final test:
  - **iOS + iCloud Drive:** export → Share (AirDrop/Mail) and Save to… an iCloud Drive folder (name per E3);
    CSV saved and opened in Numbers (accents, a note with a comma and a line break stay in one cell, numbers
    are numbers); choose an iCloud Drive folder as backup location → file appears; log a brew → after
    ~2 min the file's date changes; log a brew and go home at once → updated within ~30 s; force-quit right
    after a change → reopen → backup written; delete/rename the folder in Files → red status → choose again
    → OK; import that backup (merge: counts unchanged; replace + Undo).
  - **Android + Google Drive:** Share to Drive; Save to… Drive; choose Drive as backup location → first
    backup appears in Drive; a change then leaving the app → Drive shows a newer version
    (drive.google.com → Manage versions). **If Drive rejects the grant or later writes**, the app must show
    `backupLocationRejected`/`backupErrorUnavailable` (not crash or hang); record it, and test a device-storage
    location as control. Delete the Drive file → red status. Import a backup from Drive via the picker;
    merge, replace, Undo. CSV in Google Sheets (File → Import) and, if available, Excel IT (Data → From Text/CSV).
  - Cross-device if both phones are available: export on one, merge on the other, then the reverse.
  - Both: Italian texts, the three handedness modes on the import sheet, dark mode.

## 10. What M7 (photo + OCR) gets from M6
- The photo slot of §2.5: relative `photoPath` (`photos/<name>`) in DB and export, immutable uuid-named files,
  `PhotoStore.exists`, a `photoColumns` entry for `coffees` (brews later), stored (not deflated) ZIP entries,
  staging of all referenced photos + move-after-commit of the written rows' photos + a sweep after every
  import. `maxPhotoBytes`/`maxEntries` are already enforced.
- M7's schema bump (v5 → v6) adds `exportSteps[5]` (identity: a missing `photoPath` is null) and a v5→v6
  fixture test. The automatic backup then carries photos; measure backup time with 100 photos on iOS
  (background budget ~30 s) and report.

## 11. Doc updates to apply (on the M6 branch)
Applied 2026-11-30 on `feat/m6-core` by Arturo: ARCHITECTURE (stack, layout, rules, export format incl. S1
contract notes, offline policy), ADR-0006 and ADR-0004 status lines, AGENTS.md rule 4, CONVENTIONS (Data),
TESTING (M6 block), DESIGN (non-kit notes: data page, import sheet), m5 §9 wording, m2 L6 resolved, PRODUCT
E1–E14 under F6 as coordinator decisions. S1 contract changes recorded in §1, §2.2, §2.3, §2.8, §2.9, §2.12.
Still open: DESIGN kit entries (Dario, D1), ROADMAP/CHANGELOG (Carlo).
- **ARCHITECTURE.md** (Arturo/Sergio)
  - Stack/planned list: remove `archive`, `share_plus`, `file_selector`; add "ZIP and CSV: own encoders on
    `dart:io` (ADR-0018)", "Share / save / open / backup location: own channel `coffee_diary/files`
    (ADR-0019)", "`path_provider` (direct; already pulled by `drift_flutter`): temp and app-support dirs".
  - Layout: `core/export/  # export table registry, data.json writer, ZIP, CSV, export steps, import reader/
    normalizer/checks/importer, DataTransfer (ADR-0010, ADR-0018, ADR-0020)`; `core/backup/  # automatic
    backup state + service (ADR-0021)`; `core/platform/` also holds `file_transfer.dart`;
    `features/settings/` also holds the data page and import sheet.
  - Rules: add "Import = read → migrate → normalize → check → apply in one transaction; refused whole on any
    problem; merge = upsert, newer `updatedAt` wins, ties keep the device, links follow their parent, never
    `INSERT OR REPLACE` (ADR-0020)"; "Every `schemaVersion` bump adds an `exportSteps` entry and a fixture";
    "Device-local state (backup location, status) lives in `backup_state.json` and is never exported
    (ADR-0021)"; "Photo files are immutable, uuid-named; `photoPath` is relative (M7)".
  - Export format: example `schemaVersion: 5`; arrays in registry order (`catalogItems, coffees,
    coffeeCatalogItems, lots, grinders, brewMethods, recipes, brews, ratings, ratingFlavorTags`); layout
    "one row per line, rows ordered by primary key"; import accepts a bare `data.json`; older versions
    migrated by `exportSteps`, newer refused; replace applies the file's settings, merge keeps the
    device's; CSV columns → [specs/m6-export.md](specs/m6-export.md#211-csv--csvdart-brews_csvdart-adr-0018);
    automatic backup file `coffee-diary-backup.zip` (ADR-0021).
  - Offline policy: "Backups go through the OS file providers (iCloud Drive, Google Drive…); the app never
    calls a cloud API."
- **ADR-0006**: status line → "Superseded by ADR-0021 · 2026-11-30" (the only edit).
- **AGENTS.md** golden rule 4: append "(device-local state such as the backup location is the only exception,
  ADR-0021)".
- **CONVENTIONS.md** (Rita): Data — "every schema bump: `exportSteps` entry + fixture"; "no
  `insertOrReplace` on tables with children"; "a new table = one `exportTables` entry".
- **TESTING.md** (Tommaso): round trip is byte-identical with an injected clock; export fixtures per schema
  version in `test/fixtures/export/`; `FakeFileTransfer`; widget tests never hit `coffee_diary/files`.
- **DESIGN.md** (Dario, in D1): `ActionTile`, `SettingTile.subtitle`, `runWithProgress`, data page, import
  sheet, status colors.
- m5-rating.md §9 (rating without its brew → refused): already applied in the 2026-11-30 consistency pass;
  CSV file name and reminder-cancel wording aligned in the M6 doc pass.
- **m2-stock.md** deferred L6: resolved in M6 (DateField `firstDate`).
- **PRODUCT.md**: E1–E14 listed under F6 as "Coordinator decision — validate at final test"; after the final
  test, mark the validated ones (Android: backup *file* location; iOS: folder; one rolling file).
- **ROADMAP.md / CHANGELOG.md** (Carlo): M6 status and entry.
