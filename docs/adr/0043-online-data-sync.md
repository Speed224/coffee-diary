# ADR-0043: Optional online sync of reference datasets (sources, provenance table, no preset data)

- Status: Accepted · 2026-12-02 (to be implemented in R8, schema **v14**, spec `docs/specs/r8-online-sync.md`)
- Supersedes:
  - ADR-0040, **preset waters** (seeded once, the `seedPresetWaters` flag, the "merge reconciles untouched
    presets" amendment). Conductivity and the coffee judgement stay.
  - ADR-0040 option 2 "A downloadable list ... Rejected": the owner now wants exactly that, as an optional,
    manual add-on.
  - ADR-0037, the two lines "only `drive_backup.dart` opens connections" and "Drive is the only online feature".
    The rest of ADR-0037 (Drive, the telemetry pin, gate 1b) stands; gate 1b gains two checks (below).
  - ADR-0041 3c, "`seedFreshInstall` seeds ... preset waters": it seeds the default source instead.
- Builds on ADR-0008 (deterministic ids, built-ins), ADR-0010/0020 (export, import, merge), ADR-0011 (content
  check, not `updatedAt`), ADR-0037 (`dart:io` `HttpClient`, telemetry pin), ADR-0038/0039 (user order).

## Context
Owner decisions 2026-12-02 (binding):
1. The app ships clean. Built-in data is only the fundamentals: flavour wheel, roast levels, origins, varieties,
   processes and the brew methods. Datasets that age (the 12 preset waters, any later list) leave the app.
   Existing installs drop the preset waters that are untouched and unused; edited or used ones stay as the
   user's own.
2. A "Sync online" button in Waters, Grinders, the catalog lists and Methods/Recipes downloads datasets. A new
   dataset must be data, not code.
3. Sources are configurable (name + HTTPS base URL; add, edit, disable, remove). The default source is this
   repository's `data/` folder on GitHub. Format: a manifest per source, a file per dataset, stable record ids,
   a schema version. CI validates `data/` with the app's own parser.
4. Sync never overwrites the user's data: a record the user **edited** becomes the user's and is no longer
   touched; a record the user **used** is never changed under them (answer to Q1 below). Records the user deleted are not added again (a dismissed list, exported).
5. Pickers and lists tag every record with its source name or "Yours".
6. Offline first: sync is optional and manual, with progress and errors. No background sync.

Rules that apply: offline (1), no parameter copies and behaviour as data (2), lightweight (3), everything
exported (4), localized (5), no secrets (9).

## Options — where provenance lives
1. **Columns on every synced table** (`sourceId`, `sourceRecordId`, `baseline`, `state`): five tables now
   (waters, grinders, catalog items, methods, recipes), five migrations, and every future syncable table
   repeats them. Built-in catalog rows and methods carry dead columns. A deleted row loses its provenance, so
   "do not add it again" still needs a second place. Rejected.
2. **A separate provenance table plus a `localModified` flag set by the repositories**: every write path
   (five repositories, catalog `replace`, import merge) must remember to set it; one forgotten path overwrites
   user data. Rejected.
3. **One provenance table `sync_records`, content baselines, deterministic ids. (chosen)**
   - One row per (source, target, record id). It holds the record's **baseline**: the canonical JSON of the
     row's content as sync last wrote it. "Edited" is computed: the row's current content differs from the
     baseline. This is the ADR-0011 lesson (content, not `updatedAt`: reorder and archive bump `updatedAt`
     but are not edits). No repository changes; any write path (form, import, future code) is covered.
   - The **local row id is deterministic**: `<sourceId>:<target>:<recordId>` (also the `sync_records` id).
     Two phones that sync the same source hold the same rows, so merging their backups is a tie, as with the
     ADR-0040 presets. Colons are route-safe (`water:levissima` already worked in paths); `/` is not.
   - A provenance row is `linked` (sync manages the row) or `released` (sync never touches it again and never
     adds it again). **The released rows are the dismissed list**: deleted, edited, or used records
     that upstream changed. They are
     exported like any row.
   - A deleted row is detected lazily: a `linked` record without its row is released at the next sync and
     ignored by the tags meanwhile. So deleting needs no hook either.
   - Cost: a polymorphic local id (no FK to five tables). Mitigated: the id is the record's own primary key,
     the import does not check it, and a dangling link is the same as "deleted".

## Options — "used"
- **Frozen only while used** (update again once no brew uses it): truer to "keep datasets fresh", but the owner
  wrote "it becomes internal". Listed as an owner question (spec §10 Q1).
- **Released for good on first use.** Simple, but a used record stops getting fixes even when upstream never
  changes it. Rejected by the owner (Q1, 2026-12-02).
- **Released when a sync would change it. (chosen, owner answer to Q1, 2026-12-02)** A used record stays
  linked (and tagged with its source) while upstream leaves it alone; the sync that would change it releases
  it instead (row untouched, reported `keptUsed`), so history never changes and the record becomes "Yours"
  at that moment. Usage is data per target: the referencing (table, column)
  pairs, the same FKs the export registry lists (`SyncUse`), with "references from rows of the same source that
  are still linked do not count" for methods used by synced recipes. A guard test compares the list with
  `exportReferences`, so a new FK cannot be forgotten. The tag shows "Yours" for an edited record before any
  sync; a used record flips to "Yours" when the sync that would change it releases it.

## Options — records removed at the source
Delete them (data loss if the user relied on them), release them (tag flips to "Yours" without a user action)
or **keep them linked with a `goneUpstream` flag (chosen)**: the tag shows the source with a "removed" mark; if
the record comes back it is updated and the flag clears.

## Options — format
- **JSON (chosen)**: `dart:convert`, no dependency, and the record fields **are the export JSON names**
  (`tdsMgL`, `clickStep`, `fields`, ...). One vocabulary for backups and datasets, and validation reuses the
  import path: build the row JSON → `normalizeRow` → `ExportTable.fromJson` → `checkRow` (`checkWater`,
  `checkGrinder`, `checkBrewMethod`, `checkRecipe`, `checkCatalogItem`). No second validator.
- CSV (no nesting for method `fields`; two parsers), YAML/TOML (a dependency). Rejected.
- **No JSON Schema file**: it would restate the Dart rules and drift from them. CI runs a Dart test that parses
  every file in `data/` with the app's own parser.
- Envelope keys unknown to the app are ignored (room for `license`, comments); **record fields unknown to the
  target are an error** (typos fail CI). New fields bump the target's `schemaVersion`; a dataset newer than the
  app is skipped and reported ("needs a newer app").

## Options — transport
- `package:http`: a dependency for one GET. Rejected (rule 3).
- **`dart:io` `HttpClient` behind a small `HttpsFetcher` interface (chosen)**, like the Drive client
  (ADR-0037). Android already links the Dart HTTP stack for Drive; iOS gains it (about 190 KB, the F2
  measurement). Tests use a fake fetcher. Only `drive_backup.dart` and `core/sync/https_fetcher.dart` may open
  connections (guard test).

## Decision — network policy
- **HTTPS only, enforced in Dart.** Dart's `HttpClient` does not read Android's Network Security Config
  (cleartext or pins; Flutter reverted the "insecure HTTP disabled" change in 2.2; the F2 spike showed pins are
  ignored), and on iOS it does not go through ATS. So the app itself enforces: source URLs must be `https://`
  with no user info, query or fragment; redirects are followed by hand (at most 3) and only to `https://`;
  dataset paths are relative and must resolve inside the source's origin and base path; size limits and
  timeouts on every response; no cookies, no credentials, a generic `User-Agent`.
- **User-configurable hosts cannot be pinned**, and need not be: the data is public, validated, and never
  executed. Trust = the platform's system CAs (Dart on Android reads the system store, not user-installed CAs;
  iOS uses the system trust).
- **Network Security Config** (Java stack in our process: ML Kit, Play services clients): add a `base-config`
  with `cleartextTrafficPermitted="false"` and `trust-anchors` = `system` only. These are the Android defaults
  for our target SDK, made explicit so the release gate can check them. The `googleapis.com` dummy pin stays:
  **ML Kit telemetry stays blocked** exactly as in ADR-0037. A source on `*.googleapis.com` still works,
  because Dart ignores the pin.
- **Gate 1b** (`tool/release/check_android.sh`), when `INTERNET` is present, additionally requires a
  `base-config` with `cleartextTrafficPermitted=false` and no `certificates src="user"` anywhere. The
  `INTERNET` reason in `android_permissions.txt` names both online add-ons.
- **iOS:** no `NSAppTransportSecurity` exceptions in `Info.plist` (asserted by the network guard test).
- **No background sync, no global switch.** Sync uses the network only while a sync the user started from a
  Sync button runs; adding or editing a source does not connect. Disabling every source is the off switch.

## Decision — data and migration (schema v14)
- Tables `sync_sources` (id, name, baseUrl, enabled, lastSyncedAt) and `sync_records` (id, sourceId → sources
  ON DELETE CASCADE, target, recordId, state `linked | released`, baseline, goneUpstream). Exported as
  `syncSources` and `syncRecords` (rule 4). `SyncState` is a persisted enum (a new value bumps the schema).
- The **default source** (`coffee-diary`, "Coffee Diary",
  `https://raw.githubusercontent.com/Speed224/coffee-diary/main/data/`, `builtInTimestamp`) is seeded **once**:
  `onCreate`, the v13 → v14 step, `seedFreshInstall` (local reset) and after a **replace** import of a file
  older than v14 (that file cannot say the user removed it). Never in `beforeOpen` (it would come back after
  a removal), never on merge.
- **Preset waters removed**: no seeding anywhere. The v13 → v14 step deletes each `water:<key>` row that is
  untouched (content equal to the compiled ADR-0040 data, not archived) and unused (no brew). Kept presets
  become ordinary user rows with no provenance. The compiled data moves to a frozen, migration-only file.
- **Old files**: `exportSteps[13]` drops the same untouched, unused presets from a v11–v13 file (mirrors the DB
  step, so a merge cannot bring them back). The ADR-0040 merge reconciliation (`_dropUntouchedPresets`) is
  deleted: no device holds untouched presets any more.
- A synced record whose name is already taken by any row of the target (folded name; for recipes per method;
  for catalog values also the built-in labels in every app locale), or whose deterministic id exists, is
  **skipped** and reported. No provenance is written, so it can arrive later if the user renames theirs.

## Consequences
- No new dependency or permission. iOS binary +~190 KB (Dart HTTP stack). Two small tables; one more seeded row.
- A new dataset is a JSON file plus a manifest line. A new syncable **kind of record** is one `SyncTarget` entry
  (fields, uses, name fields) and, for a new table, its existing export entry. No engine change.
- New installs have no waters until the user adds or syncs some. The "No waters yet" state gets a Sync hint.
- Data changes reach users when they tap Sync; nothing is pushed. GitHub raw files are cached about 5 minutes.
- The repository (or a separate data repository) must be public for the default source to work: owner action.
- The same user-added source added on two phones gets two ids (uuids), so a merge can show both copies of its
  records; the name rule prevents most duplicates. The default source has a fixed id.
- A device that edits a synced record and another that syncs an update to it resolve by the usual merge rule
  (newer `updatedAt` per row); the provenance row travels with its record because both are written together.

## Amendment 2026-12-03: removing a source keeps the deletions (schema v15)
Rita's rc.11 review: removing a source cascaded its `sync_records`, released ones included, so removing the
default source and adding it back re-added every record the user had deleted. Now `SyncRepository.removeSource`
deletes only the linked records whose row still exists (those rows stay as the user's, as the dialog says),
releases the linked ones whose row is gone, and keeps the source as a hidden row (`sync_sources.removed`, v15)
while it holds released records; with none it is deleted outright. Removed sources are not listed, not synced
and do not block their address. Adding the address again (`addSource`, `addDefaultSource`) lists the same row
again, so its released records apply; another source edited to that address adopts them
(`_adoptRemoved`). The flag is exported (`exportSteps[14]` sets `false` on v14 files); a local reset deletes
everything as before. Tests: `sync_repository_test.dart`, `migration_v14_v15_test.dart`, fixture `v14.json`.

## Notes
- 2026-12-02, S0 spike (Sergio): `IoHttpsFetcher` (`dart:io` `HttpClient`, manual redirects) on the macOS Dart VM
  read a public `raw.githubusercontent.com` file (6.9 KB, ~300 ms), followed `github.com/.../raw/...` → raw (one
  https 302 hop), refused `http://example.com/` before connecting (`insecure`) and stopped at the byte limit
  (`tooLarge`); the default source answered 404 while the repository is private. The on-device half (release
  APK with the new NSC) was not run: the team rule for this round is no phones or emulators, so it moves to the
  release smoke test. Dart's client ignores the NSC either way (F2), so the NSC change cannot block it.
