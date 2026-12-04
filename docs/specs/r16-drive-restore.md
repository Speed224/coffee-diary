# R16 — Restore from Google Drive (spec)

Owner: **Arturo** · Owner feedback round 16 (2026-12-04) · Branch `feat/drive-restore` (off `main` 3d35c75 = rc.18)
· ADR-**0053** · No schema change, no new dependency, no permission, export format unchanged.

Owner decisions: `docs/OWNER_DECISIONS.md` → "Restore from Google Drive (R16, 2026-12-04)" (binding). Origin: after a
reinstall the first automatic backup overwrote the owner's Drive backup with a near-empty phone.

Golden rules: offline (only Drive actions need the network; offline = the existing "No internet connection"
SnackBar, nothing else changes); reuse (the `paused` flag of ADR-0041 is the hold, one import preview, one
summary widget, one Drive token/401 wrapper); lightweight (REST on `dart:io`, no package); exportable (nothing new
is persisted outside `backup_state.json`); localized (EN + IT); one-hand (`HandedActionArea` in sheets).

## 0. Decisions (DR1–DR13)

"Owner" = binding owner decision (2026-12-04). "CD" = **coordinator decision (to validate)**, proposed here.

**Status (2026-12-04): DR1–DR13 implemented** on this branch (S1, S2, D1, T1) and reviewed by Rita; the review
fixes are listed in §10. Still open: the S3 device check (§10, TODO for the coordinator).

| # | Decision | Source |
|---|---|---|
| DR1 | Connecting Drive when the app folder holds `coffee-diary-backup.zip` that this location does not already write never writes first: the backup is held (`paused`, persisted) and the guard sheet shows date, size and counts. | Owner |
| DR2 | Guard sheet: "Restore this backup" (recommended → the usual import preview), "Replace it with this phone's data" (confirm), Cancel. Cancel/dismiss/kill = Drive stays connected and held. | Owner (choices) + CD (what Cancel leaves) |
| DR3 | Before "Replace" overwrites the Drive backup, `files.copy` → "coffee-diary-backup (previous).zip" in the same folder (copy first, then delete older "(previous)" files); no expiry; the next replace overwrites it. | Owner (one copy) + CD (copy-then-delete) |
| DR4 | Every confirmed way out of the hold on Drive that lets the phone overwrite the backup saves that copy first: Replace, "Resume automatic backup", "Back up now" while paused. | CD (same intent as DR3) |
| DR5 | "Back up now" while paused ends the pause (folder and Drive), after its existing confirm. | CD (ADR-0053 §3) |
| DR6 | An applied import whose file came from the connected Drive backup (guard or Drive list, any version) ends the hold without a copy. Any other import keeps it (ADR-0041 amendment unchanged). | CD (derived from "until a choice is made") |
| DR7 | "Restore from Google Drive" next to "Import a backup" (Backup & export → Restore, and Settings' paused rows) when the location is Drive: current file + older revisions + the "(previous)" copy, newest first, date and size → download → the usual import preview. | Owner |
| DR8 | Older revisions download directly; on 403 the app pins (`keepForever`), downloads, unpins (only if it pinned). | CD (Drive docs, ADR-0053) |
| DR9 | Automatic writes never PATCH a backup file they did not already know (`BackupWriteStatus.exists` → hold). | CD (defence in depth) |
| DR10 | Empty Home (Diary) shows a discreet "Already have a backup? Restore it" link → Backup & export; hidden while loading and as soon as any coffee, bag, brew, grinder, water or recipe exists. | Owner (link) + CD (what counts as data) |
| DR11 | iOS and phones without Play services: no guard, no Drive list; the Home link still leads to Backup & export → "Import a backup". | Owner (ADR-0037) |
| DR12 | Generated label (R15 fix): the mark's cup, handle and saucer are tinted as one shape. **Done** on this branch (407aeb4, Sergio): `paintCoffeeMark` draws the parts opaque in an inner `saveLayer` carrying the ink alpha, then clears the ribbon gap and paints the ribbon; `test/core/ui/coffee_mark_test.dart`. | Owner |
| DR13 | "Restore from Google Drive" is shown whenever the Drive option is available (Play services), also before Drive is connected; tapping it unconnected runs the Drive connect flow, which then shows the guard sheet. Subtitle `driveRestoreConnectHint` until connected. | CD 2026-12-04 |

## 1. States (Drive location; persisted fields in **bold**)

Persisted: **location** (`gdrive:<email>?folder=<id>&file=<id>`), **auto**, **paused**, **pending**, **lastError**
in `backup_state.json`. No new field. "Held" = `paused == true` on a Drive location.

```
                 pick "Cloud backup"
 [Not on Drive] ─────────────────────► (Connecting: auth, folder, look up file)   memory only
       ▲  cancel / offline / error: nothing committed ◄──┘ │
       │                                                   ├─ no file, or the file this location already
       │                                                   │  writes (same account + same cached file id)
       │                                                   │      └─► [Active]  (paused was false: write now)
       │                                                   │      └─► [Held]    (paused was true: no write, ADR-0041)
       │                                                   └─ another file found
       │                                                          └─► commit location+file id, paused=true ─► [Held]
       │                                                               then (memory) Checking: download + read
       │                                                               ├─ offline/failed ─► SnackBar, stay [Held]
       │                                                               └─► Guard sheet
       │                                                                   ├─ Restore ─► import preview
       │                                                                   │    ├─ applied ─► resume(keepPrevious:false) ─► [Active]
       │                                                                   │    └─ dismissed ─► [Held]
       │                                                                   ├─ Replace ─► confirm ─► resume(keepPrevious:true)
       │                                                                   │    │   (copy "(previous)", then paused=false)
       │                                                                   │    ├─ ok ─► Back up now ─► [Active]
       │                                                                   │    └─ copy failed ─► SnackBar, [Held]
       │                                                                   └─ Cancel / dismiss / app killed ─► [Held]
       │
 [Held]  no automatic write (debounce not armed, background and next-start triggers skip, queued run stops).
         Rows: "Resume automatic backup" (confirm → resume(keepPrevious:true)), "Restore from Google Drive",
               "Import a backup" (stays Held after import), "Back up now" (confirm → resume(true) → write → Active),
               "Disconnect Google Drive" (location cleared; paused stays, as after a reset today).
 [Active] automatic writes as today. A write that finds an unknown same-named file → status exists → [Held].
          "Restore from Google Drive" → applied import → stays Active (the head becomes a Drive revision).
```

Invariants (tested): in Held, no request that changes file content (`PATCH /upload/…`, `PUT /upload/session/…`) is
ever sent except after a confirmed Replace / Resume / Back up now; a confirmed overwrite of an existing Drive
backup is always preceded by a successful `files/{id}/copy`.

## 2. Drive client — `lib/core/backup/drive_backup.dart` + `drive_session.dart` (Sergio, S1)

### 2.1 Types (in `drive_backup.dart`)
```dart
/// What a listed backup is.
enum DriveVersionKind { current, revision, previous }

/// One backup on Drive the user can restore.
class DriveBackupVersion {
  const DriveBackupVersion({
    required this.fileId,
    required this.kind,
    required this.modifiedTime,
    this.revisionId, // null for current and previous
    this.size,       // bytes; null when Drive does not say
    this.keepForever = false,
  });
  final String fileId;
  final DriveVersionKind kind;
  final DateTime modifiedTime; // UTC from Drive
  final String? revisionId;
  final int? size;
  final bool keepForever;
}

/// A Drive read/copy failed; [status] uses the write mapping (offline, unavailable, storageFull, failed).
class DriveFailure implements Exception {
  const DriveFailure(this.status);
  final BackupWriteStatus status;
}

/// The result of [DriveBackup.choose]: the location (with the file id when a backup was found) and that file.
typedef DriveChoice = ({BackupLocation location, DriveBackupVersion? existing});
```

### 2.2 Methods
- `Future<DriveChoice?> choose({folderName, fileName})` — as today, plus: find `fileName` in the folder
  (`fields=files(id,modifiedTime,size)`). Found → the ref carries `file=<id>` and `existing` is that file
  (`kind: current`). Errors map as today (`GoogleAuthException`).
- `write(...)` — unchanged signature. `put()` change: no live cached id and a same-named file found → **no PATCH**;
  return `(status: BackupWriteStatus.exists, refreshed: <ref with that file id>)`. No file → create (as today).
- `Future<List<DriveBackupVersion>> versions(BackupLocation at, {required String fileName, required String previousName})`
  1. Resolve the file: cached id alive, else find by name in the folder; none → no current/revisions.
  2. `GET files/{id}?fields=id,trashed,modifiedTime,size,headRevisionId` → the `current` entry.
  3. `GET files/{id}/revisions?pageSize=1000&fields=revisions(id,modifiedTime,size,keepForever)` → every revision
     except `headRevisionId` → `revision` entries (`nextPageToken` ignored: Drive keeps ≤ 100 + 200 pinned + head).
  4. Find `previousName` in the folder, newest `modifiedTime` → `previous` entry.
  5. Sort by `modifiedTime` descending. Empty list when nothing exists.
- `Future<void> download(BackupLocation at, DriveBackupVersion v, File to)`
  - `current`/`previous`: `GET files/{fileId}?alt=media`; `revision`: `GET files/{fileId}/revisions/{revisionId}?alt=media`.
  - Revision answered **403** and `!v.keepForever` → `PATCH files/{id}/revisions/{rid}` `{"keepForever":true}`,
    GET again, then in `finally` `PATCH … {"keepForever":false}` (best effort, errors ignored).
  - Streams the body to `<to>.part`, then renames to `to`; a byte count ≠ `v.size` (when known), a non-200, a
    3xx (redirects **not** followed: `req.followRedirects = false`) or a timeout → `DriveFailure`, `.part` deleted.
  - Timeout per response as `timeout`; body limit = the upload rule (`_uploadLimit` renamed `_transferLimit`,
    size from `v.size`, `minUploadTime` when unknown).
- `Future<void> keepPrevious(BackupLocation at, {required String fileName, required String previousName})`
  1. Resolve the source file as in `versions` step 1; none → return (nothing to keep).
  2. `GET files/{src}?fields=modifiedTime`.
  3. `POST files/{src}/copy?fields=id` `{"name": previousName, "parents": [folderId], "modifiedTime": <src>}`.
  4. List every non-trashed `previousName` in the folder; `DELETE files/{id}` for each id ≠ the new one (best
     effort: errors ignored, the next call cleans up).
- One private wrapper for "silent token, run, on 401 clear the token and retry once" used by `write`, `versions`,
  `download`, `keepPrevious` (extracted from today's `write` loop, same behaviour and tests). Read/copy methods throw
  `DriveFailure(_status(e))`; `write` keeps returning a status.
- `_Session`: `find` gains `fields` (and a `list` variant returning every match for step 4); new `fetch(Uri, File)`
  for binary bodies (`send` keeps decoding JSON). Still the only `HttpClient` site (guard test unchanged).

### 2.3 `lib/core/platform/file_transfer.dart`
`BackupWriteStatus.exists` — "Drive only: a backup file the location did not know is already there; nothing
written". The native channels never send it.

## 3. Backup service — `lib/core/backup/backup_service.dart`, `backup_providers.dart` (Sergio, S1)

- `static const String previousFileName = 'coffee-diary-backup (previous).zip';`
- `Future<({BackupState state, DriveBackupVersion? existing})> chooseLocation(BackupTarget target)`
  - Drive: `existing` is non-null only when the found file differs from the current Drive ref's cached file id
    (or the old location is not the same account). Then commit `location` (with file id), `auto: true`,
    `lastError: null`, **`paused: true`** and return without writing. Otherwise as today (write unless paused).
  - Folder: `existing` always null; behaviour unchanged.
- `Future<void> resume({bool keepPrevious = true})` — if Drive location and `keepPrevious`: `await
  _drive.keepPrevious(...)` **before** the flag changes; a `DriveFailure` propagates and the state stays paused.
  Then as today (clear `paused`, arm when pending). Not paused → no-op (no copy).
- `Future<List<DriveBackupVersion>> driveVersions()` and `Future<void> downloadDrive(DriveBackupVersion v, File to)`
  delegate to `_drive` with the current location, `fileName`, `previousFileName`; no Drive location → `StateError`.
- `_runOnce`: `BackupWriteStatus.exists` → commit `paused: true`, `location: refreshed`, `lastError: null`,
  `pending` unchanged.
- `backup_providers.dart`: new `driveBackupProvider = Provider<DriveBackup>` (built from `googleAuthProvider`),
  injected into `BackupService`; widget tests override it with a fake (§7).

## 4. UI (Sergio S2; Dario D1 for the pieces marked "Dario")

### 4.1 One import continuation — `lib/features/settings/ui/data_actions.dart`
- Split `importBackup`: the picker part stays; the rest becomes
  `Future<bool> importPlan(BuildContext context, WidgetRef ref, ImportPlan plan)` = `showImportSheet` → apply with
  progress → SnackBar with Undo (unchanged texts and Undo behaviour); returns true when applied.
- `_importProblem` becomes public `showImportProblem` (the Drive flows use it for unreadable files).

### 4.2 Connect guard — `backup_location_section.dart` + new `drive_found_sheet.dart`
- `chooseLocation(context, ref, BackupTarget.drive)`: after `service.chooseLocation`, when `existing != null`:
  1. `runWithProgress(importReading)`: `service.downloadDrive(existing, <temp>/drive-restore/coffee-diary-backup.zip)`
     then `transfer.readImport(file)`. `DriveFailure` → SnackBar by status (§4.5) and stop (Held). `ImportException`
     → keep it as `problem` and go on (the sheet shows it).
  2. `showDriveFoundSheet(context, found: existing, plan: plan, problem: problem)` → `DriveFoundChoice? {restore, replace}`.
  3. `restore` → `importPlan(...)`; applied → `service.resume(keepPrevious: false)`.
     `replace` → `service.resume()` (copy) → `service.backUpNow()` with progress → `backupDone` SnackBar.
     null → nothing (Held).
  4. `finally`: delete `<temp>/drive-restore/`.
  The "Backup saved" SnackBar after connecting is not shown when `existing != null`.
- **Dario** — `drive_found_sheet.dart` (pure widget, `showSafeSheet`): title `driveFoundTitle`; line
  `driveFoundSaved(date, size)` from Drive's `modifiedTime`/`size`; then `BackupSummary(plan)` (§4.4) or, with a
  `problem`, `importErrorMessage(l10n, problem)`; `HandedActionArea` FilledButton `driveFoundRestore` + hint
  `driveFoundRestoreHint` (hidden when `plan == null`); TextButton `driveFoundReplace` + hint `driveFoundReplaceHint`;
  the Replace confirm (`showConfirmDialog`, `driveReplaceConfirmTitle` / `driveReplaceConfirmMessage` /
  `driveReplaceConfirm`) sits above the sheet like the import sheet's Replace; dismissal = Cancel (no extra
  button needed unless DESIGN wants one).

### 4.3 Restore from Google Drive — new `lib/features/settings/ui/drive_restore.dart`
- `Widget driveRestoreTile(BuildContext, WidgetRef)`: `ActionTile` `driveRestore` / `driveRestoreHint`, icon
  `Icons.restore` (Dario may change it).
- `List<Widget> restoreTiles(BuildContext, WidgetRef, BackupState)` = `[importBackupTile, if Drive location
  driveRestoreTile]`; used by `data_screen.dart` (Restore section) and `reset_flow.dart` `pausedBackupRows` (so both
  places stay one list).
- `restoreFromDrive(context, ref)`: progress (`importReading`) → `service.driveVersions()`; empty → SnackBar
  `driveVersionsEmpty`; else `showPickSheet<DriveBackupVersion>` (title `driveVersionsTitle`, label = date
  `yMMMd().add_Hm()` local, subtitle = `formatBytes` + tag `driveVersionLatest` for `current` /
  `driveVersionPrevious` for `previous`, order as given) → progress (`importReading`) download + `readImport` →
  `importPlan` → applied and `paused` → `service.resume(keepPrevious: false)`. `ImportException` →
  `showImportProblem`; `DriveFailure` → §4.5. `finally` delete `<temp>/drive-restore/`.

### 4.4 Shared summary — `import_sheet.dart` (Dario)
Extract the "Made on … · app …" line and the counts line of `_ImportSheet` into public `BackupSummary(plan)`; the
import sheet and the guard sheet both use it (no second counts layout).

### 4.5 Errors, Resume and Back up now — `backup_location_section.dart`
- `DriveFailure` / copy failures: `offline` → `backupDriveOffline`; `unavailable` → `backupErrorDriveAccess`;
  else → `commonLoadError` (list, download) or `commonSaveError` (copy).
- `resumeBackup` and the paused branch of `backUpNow`: the confirm message is `backupOverwriteDriveMessage` on a
  Drive location (`backupOverwriteMessage` otherwise); then `service.resume()` (copy on Drive); `backUpNow`
  continues with the write. A copy failure stops before writing (state stays paused).

### 4.6 Home link — `diary_screen.dart`, `entity_list_page.dart`, new `lib/core/data/user_data.dart`
- `hasUserDataProvider = StreamProvider<bool>`: one drift `customSelect('SELECT EXISTS(SELECT 1 FROM coffees) OR
  EXISTS(SELECT 1 FROM lots) OR EXISTS(SELECT 1 FROM brews) OR EXISTS(SELECT 1 FROM grinders) OR EXISTS(SELECT 1
  FROM waters) OR EXISTS(SELECT 1 FROM recipes) AS has', readsFrom: {…})` `.watchSingle()`. (Built-in methods and
  catalog values are seeded, so they do not count.)
- `EntityListPage` gains `Widget? emptyAction`, passed to `EmptyState.action` (the kit already supports it).
- Diary: `emptyAction` = `TextButton(homeRestoreLink)` → `context.push(AppRoutes.data)` when
  `hasUserDataProvider` is `false` (hidden while loading or on error). Same on every platform.

### 4.7 `formatBytes` — `backup_status.dart` (Dario)
`String formatBytes(AppLocalizations l10n, String locale, int bytes)`: < 1,000,000 B → `sizeKb` with an integer
(min 1); else `sizeMb` with one decimal (`NumberFormat` of `locale`). Decimal (SI) units, metric rule.

## 5. Strings (EN template + IT; Dario D1)

| Key | EN | IT |
|---|---|---|
| `homeRestoreLink` | Already have a backup? Restore it | Hai già un backup? Ripristinalo |
| `driveRestore` | Restore from Google Drive | Ripristina da Google Drive |
| `driveRestoreHint` | Versions Drive keeps for about 30 days | Versioni che Drive conserva per circa 30 giorni |
| `driveRestoreConnectHint` | Connect Google Drive and pick a backup | Collega Google Drive e scegli un backup |
| `driveVersionsTitle` | Backup versions | Versioni del backup |
| `driveVersionLatest` | Latest | Più recente |
| `driveVersionPrevious` | Copy saved before replacing | Copia salvata prima della sostituzione |
| `driveVersionsEmpty` | No backup on Google Drive yet. | Ancora nessun backup su Google Drive. |
| `driveFoundTitle` | There's already a backup on Google Drive | C'è già un backup su Google Drive |
| `driveFoundSaved` | Saved on {date} · {size} | Salvato il {date} · {size} |
| `driveFoundRestore` | Restore this backup | Ripristina questo backup |
| `driveFoundRestoreHint` | Recommended. Shows what it holds before importing; you can undo. | Consigliato. Mostra cosa contiene prima di importarlo; puoi annullare. |
| `driveFoundReplace` | Replace it with this phone's data | Sostituiscilo con i dati di questo telefono |
| `driveFoundReplaceHint` | The backup on Drive is kept as a copy. | Il backup su Drive viene conservato come copia. |
| `driveReplaceConfirmTitle` | Replace the backup on Google Drive? | Sostituire il backup su Google Drive? |
| `driveReplaceConfirmMessage` | It's saved first as "coffee-diary-backup (previous).zip" in the same folder, replacing any older copy with that name. | Prima viene salvato come «coffee-diary-backup (previous).zip» nella stessa cartella, al posto di una copia precedente con lo stesso nome. |
| `driveReplaceConfirm` | Replace | Sostituisci |
| `backupOverwriteDriveMessage` | The backup on Drive is replaced with what is on this phone now. It's saved first as "coffee-diary-backup (previous).zip". | Il backup su Drive viene sostituito con i dati ora sul telefono. Prima viene salvato come «coffee-diary-backup (previous).zip». |
| `sizeKb` | {value} KB | {value} KB |
| `sizeMb` | {value} MB | {value} MB |

Reused, not duplicated: `importReading`, `importCount*`, `importMadeOn`, `importErrorMessage`, `backupDriveOffline`,
`backupErrorDriveAccess`, `backupPaused`, `backupResume*`, `backupDone`, `commonLoadError`, `commonSaveError`.
Privacy (`aboutPrivacyBody` EN/IT + `docs/store/privacy-policy.html` + the Portfolio privacy page): "uploads the
backup file there over the internet" → "uploads the backup file there over the internet and downloads it when you
restore it" (IT: "… e lo scarica quando lo ripristini"). Play Data safety unchanged. Dario may polish wording; keys
are the contract.

## 6. Acceptance criteria
1. Fresh install, Drive account with a backup: choosing Cloud backup sends no upload request; the guard sheet shows
   the Drive date, size and the file's counts; killing the app and reopening it still sends no upload.
2. Restore → import preview → Replace all → data is the backup's; Undo works; the backup is no longer paused.
3. Replace → confirm → Drive holds exactly one "coffee-diary-backup (previous).zip" with the old bytes and
   `modifiedTime`, and the backup file holds the phone's data; a second Replace leaves one copy with the newer bytes.
4. Cancel → Settings shows "Automatic backup paused" with Resume, Restore from Google Drive and Import a backup;
   changes, app backgrounding and restarts write nothing.
5. Restore from Google Drive lists latest, revisions and the copy newest first with date and size; any entry opens
   the import preview; an older revision downloads also when Drive requires the pin, and is unpinned afterwards.
6. Offline at any Drive step: "No internet connection. Connect and try again."; nothing else changes.
7. Empty Diary shows the link; adding a coffee hides it; it opens Backup & export. iOS shows the link and no Drive rows.
8. `flutter analyze` clean; area tests pass; network guard test unchanged (no new `HttpClient` site).

## 7. Tests (Tommaso; lean, real behaviour, no new slow tests)
Extend `test/helpers/fake_drive_server.dart` (loopback, plain `test()`, not the widget binding): `fields` on
files get/list (`modifiedTime`, `size`, `headRevisionId`), revisions per file (each PUT adds one), `GET
…/revisions`, `GET …?alt=media` on files and revisions (switch `revisionsNeedPin`: 403 unless `keepForever`),
`PATCH …/revisions/{id}`, `POST files/{id}/copy`, `DELETE files/{id}`. New `test/helpers/fake_drive_backup.dart`
(implements `DriveBackup`, scripted results, records calls) for widget tests via `driveBackupProvider`.

- `test/core/backup/drive_backup_test.dart` (+5): **owner incident**: `write` with no cached id and a same-named
  file → `exists`, bytes unchanged, no PATCH/PUT in the log; `choose` returns the found file's metadata;
  `keepPrevious` twice → exactly one copy holding the second source's bytes and `modifiedTime`, source untouched;
  `versions` order and kinds; `download` of current and of a pin-needing revision writes exact bytes and leaves
  `keepForever` false (an already-pinned one stays pinned); a size mismatch leaves no file.
- `test/core/backup/backup_service_drive_test.dart` (+4): guard hold survives change + debounce + `appHidden` + a
  new service on the same store with no upload; same account + same file id → no hold, write; `resume()` copies
  before the first write, a copy failure keeps `paused`; `resume(keepPrevious: false)` makes no copy; a run hitting
  `exists` pauses.
- `test/features/settings/drive_restore_test.dart` (new, ≤ 5 widget tests): guard → Restore → Replace all →
  data present and not paused; guard Cancel → paused rows incl. "Restore from Google Drive", no write recorded;
  Replace → calls in order `keepPrevious`, `write`; Drive list order + tags → preview; offline list → SnackBar.
- `test/features/brew/brew_diary_test.dart` (+1): link on an empty install opens Backup & export; hidden after a
  coffee is added.
- Run while working: `flutter test test/core/backup test/features/settings test/features/brew/brew_diary_test.dart`.

## 8. Task split

| Task | Who | Files | Done when |
|---|---|---|---|
| D1 strings + kit | Dario | `lib/core/l10n/app_en.arb`, `app_it.arb` (§5 + privacy text), `lib/features/settings/ui/import_sheet.dart` (`BackupSummary`), `drive_found_sheet.dart` (new, pure), `backup_status.dart` (`formatBytes`), `lib/core/ui/entity_list_page.dart` (`emptyAction`), `docs/store/privacy-policy.html` | gen-l10n clean; sheet renders with plan and with a problem; DESIGN note for the guard sheet |
| S1 Drive + service | Sergio | `lib/core/backup/drive_backup.dart`, `drive_session.dart`, `backup_service.dart`, `backup_providers.dart`, `lib/core/platform/file_transfer.dart` | §2–§3 contracts; existing backup tests green |
| S2 UI flows | Sergio | `lib/features/settings/ui/data_actions.dart`, `backup_location_section.dart`, `drive_restore.dart` (new), `data_screen.dart`, `reset_flow.dart`, `lib/core/data/user_data.dart` (new), `lib/features/brew/ui/diary_screen.dart` | §4, AC 1–7 on an emulator with the debug OAuth client |
| T1 tests | Tommaso | §7 files | suite stays fast; each test checks a real behaviour |
| S3 device check | Coordinator | — | AC 1–6 on Android with a real account; fill ADR-0053 Notes (pin needed?, copy `modifiedTime` kept?, no redirect) |
| Doc pass | Arturo (+ Carlo) | `docs/ARCHITECTURE.md` (backup: guard, `exists`, previous copy, Drive restore, network-use line), ADR-0037/0041 status lines → "partly superseded by ADR-0053", `docs/PRODUCT.md` (DR1–DR12 pending), `docs/TESTING.md` (R16 block), CHANGELOG/ROADMAP (Carlo) | after Rita's review |

Order: D1 and S1 in parallel → S2 → T1 → full suite → Rita → doc pass → S3.

## 9. Not in R16
A "(previous)" copy and a version list for folder locations (see §11), pinning versions from
the app, choosing which revisions Drive keeps, a Wi-Fi-only switch, iOS Drive API.

## 10. Review fixes and device check (2026-12-04)

Rita's review (two rounds) changed these behaviours; ADR-0053 Decision text and Notes carry them:
- Android Auto Backup / device transfer no longer restores `backup_state.json` (`backup_rules.xml`,
  `data_extraction_rules.xml`): a reinstall restored from the OS backup has no location and cannot skip the guard.
- `importPlan(…, {onUndone})`: Undo after a Drive restore (guard or list) calls `service.pause()` → Held.
- A stalled or too-slow download fails the stream and ends as `DriveFailure` (no `StateError` from the sink).
- "Back up now" ending in `exists` shows `backupPaused`, not `backupDone`.
- Re-picking Cloud backup while held shows the guard again (`chooseLocation`: `paused` → `existing` returned).
- `DriveFailure(storageFull)` → `backupErrorStorageFull` (`driveFailureText`).
- Not done (ADR-0053 Open items, M11 RL8): iOS `isExcludedFromBackup` on `backup_state.json`.

**S3 device check — TODO (coordinator)**, Android, real account, release-signed or debug OAuth client; record the
answers in ADR-0053 Notes:
- [ ] AC 1–6 pass.
- [ ] Pin needed? Did an unpinned older revision download directly, or only through pin → download → unpin?
- [ ] `modifiedTime` kept? Does the "(previous)" copy show the source's date in Drive and in the list?
- [ ] Redirect? Did every `alt=media` download answer 200 with no 3xx?
- [ ] Silent token after reinstall? After uninstall + reinstall (and after an Auto Backup restore, if possible),
      does the non-interactive token come back, does the backup show Off, and does picking Drive show the guard
      with no upload before a choice?

## 11. Device folders (addendum 2026-12-04, ADR-0053 "Addendum: device folders")

Owner: the same guard for a folder location ("Va bene se è per il locale come dici aggiungilo").
- Picking a folder whose "Coffee Diary" folder already holds a non-empty `coffee-diary-backup.zip` that this
  location did not write (another folder before, none, or the backup held) commits the location with
  `paused: true`, writes nothing and shows the same sheet: title `folderFoundTitle`, date and size from the file,
  counts; **Restore this backup** (import preview, Merge / Replace all; applied → resume without a copy; Undo →
  held), **Replace it with this phone's data** (confirm `folderReplaceConfirmTitle` / `folderReplaceConfirmMessage`
  → resume → Back up now), Cancel / dismiss → held. Hint under Replace: `folderFoundReplaceHint`.
- Re-picking the folder being written: no guard, it writes. Automatic runs and "Back up now" overwrite as before.
- No version list and no "(previous)" copy for folders (ADR-0053 addendum §4).
- Platform: `chooseBackupLocation` → `BackupChoice` (`existing: FolderBackup?`), new `readBackup` (Android SAF,
  iOS coordinated read). Code: `backup_guard.dart`, `found_backup_sheet.dart` (generalized from the Drive sheet).

| Key | EN | IT |
|---|---|---|
| `folderFoundTitle` | There’s already a backup in this folder | C’è già un backup in questa cartella |
| `folderFoundReplaceHint` | The backup in this folder is overwritten; no copy is kept. | Il backup in questa cartella viene sovrascritto, senza conservarne una copia. |
| `folderReplaceConfirmTitle` | Replace the backup in this folder? | Sostituire il backup in questa cartella? |
| `folderReplaceConfirmMessage` | It’s overwritten with what is on this phone now. To keep it, restore it first or copy it somewhere else. | Viene sovrascritto con i dati ora su questo telefono. Per conservarlo, prima ripristinalo o copialo altrove. |

Device check (TODO, coordinator): Android emulator/phone with a folder already holding a backup (local storage and
the Google Drive app's SAF provider): guard shows, nothing written until a choice; same on iOS with iCloud Drive
(incl. a file not downloaded on the phone).
