# ADR-0053: Restore from Google Drive: connect guard, a "(previous)" copy and Drive's own versions

- Status: Accepted · 2026-12-04 · implemented in R16 (spec `docs/specs/r16-drive-restore.md`; no schema change,
  no new dependency). Amended in place 2026-12-04 after Rita's review (see Notes). **Addendum 2026-12-04: the
  connect guard also covers device folders** (owner decision, section "Addendum: device folders").
- Supersedes:
  - ADR-0037 "Folder and file", the sentence "find `coffee-diary-backup.zip` in it, or create it" **for the write
    path**: a backup file the location does not already know is never overwritten by an automatic write. Folder
    lookup, creation, cached ids and healing a trashed or deleted file stay.
  - ADR-0041 §4 / amendment 2026-12-03, "No import resumes the backup" and "only that confirmed Resume lifts the
    pause", **for two cases only**: an import whose file came from the connected Drive backup ends the pause, and a
    confirmed "Back up now" while paused ends it too (below). Every other import keeps the backup paused.
  - ADR-0041 "Consequences", the "Not covered: a fresh install … still writes at once" line, for Drive and, since
    the addendum, for device folders too.
- Builds on ADR-0021 (one rolling file, device-local state), ADR-0037 (Drive REST on `dart:io`, scope
  `drive.file`, no package), ADR-0041 (the `paused` flag), ADR-0020 (import preview, Merge / Replace all, Undo).

## Context
Owner incident (2026-12-04): after a reinstall he reconnected Google Drive; the first automatic backup overwrote
his Drive backup with the near-empty phone. He recovered it by hand from Drive's version history. Cause in code:
`_Session.put()` with no cached file id finds `coffee-diary-backup.zip` by name in the app folder and PATCHes it,
and `chooseLocation` writes at once. With `drive.file` the app sees every file it created from any install with
the same OAuth client, so a reinstall or a second phone finds the old file.

Owner decisions R16 (binding, `docs/OWNER_DECISIONS.md`): connecting Drive when a backup is there never writes
first and offers Restore (recommended, the usual import preview) / Replace with this phone's data (confirm) /
Cancel; until a choice the automatic backup leaves the Drive file alone. "Restore from Google Drive" next to
"Import a backup" lists the versions Drive keeps, newest first, with date and size. Before Replace overwrites the
Drive backup, one copy "coffee-diary-backup (previous).zip" is saved in the same folder; the next replace
overwrites it. An empty Home shows "Already have a backup? Restore it". Backup format unchanged.

## Verified Drive v3 facts (retrieved 2026-12-04)
- `revisions.list`, `revisions.get`, `revisions.update`, `files.copy` and `files.delete` all accept
  `https://www.googleapis.com/auth/drive.file`. `files.delete` deletes permanently, without the trash.
- `revisions.list`: `pageSize` default 200, max 1000; the order is **not specified** (sort on the phone); "the first
  revision returned may not be the oldest" for long histories.
- Binary-file revisions are kept "typically 30 days", purged earlier once the file has 100 revisions not marked
  Keep Forever; the head revision is never purged. `keepForever` can be set on at most 200 revisions.
- **The guide says "You can only download blob file content revisions marked as Keep Forever"** (`revisions.get`
  with `alt=media`). So a plain download of an older revision may be refused; the design below handles it.
- `files.modifiedTime` is not output-only (setting it is allowed); `size` and `headRevisionId` are output-only.

## Options — what holds the "waiting for the user's choice" state
- **A new persisted flag** (`awaitingDriveChoice`): a second "do not write" flag next to `paused`, with the same
  triggers to block and the same Settings rows to show. Rejected (rule 2).
- **Reuse ADR-0041's `paused` (chosen).** `paused` already means "the phone and the backup differ on purpose; only
  an explicit user action writes", is persisted in `backup_state.json`, survives restarts, blocks the debounce,
  background and next-start triggers and a queued run, and shows "Automatic backup paused" with "Import a backup"
  and "Resume automatic backup". Exactly the held state the owner asks for. No new field.

## Options — keeping one "(previous)" copy
- **Delete the old copy, then `files.copy`.** Two calls, but there is a moment with no copy; a failed copy loses the
  old copy for nothing. Rejected.
- **PATCH the existing copy's content.** Drive has no server-side "copy content into another file": the phone
  would download the whole ZIP (tens of MB with photos) and upload it again, on mobile data too. Rejected.
- **Pin the head revision (`keepForever`) instead of a copy.** Invisible in the folder, capped at 200, and not what
  the owner chose (a file next to the backup). Rejected.
- **`files.copy` first, then delete every other "(previous)" file (chosen).** Server-side, no bytes through the
  phone, never zero copies; a failed delete leaves an extra copy that the next replace removes. The copy keeps the
  source's `modifiedTime` (set in the copy body) so the restore list shows when that backup was made.

## Options — downloading an older version
- **`revisions/{id}?alt=media` only.** Contradicts the documented Keep Forever rule; may fail on real accounts.
- **Pin every listed revision.** Changes the user's Drive for browsing a list. Rejected.
- **Direct download, and on a 403 pin it, download, unpin (chosen).** The current file and the "(previous)" copy
  download with `files/{id}?alt=media` (no revision call). An older revision is tried directly; if Drive answers
  403, the app sets `keepForever: true`, downloads, and sets it back to `false` in a `finally`, **only when it was
  false before** (a revision the user pinned stays pinned). The R16 device check records which path Drive takes
  (Notes). Honest limit: a lost connection between pin and unpin leaves that one revision kept forever (it counts
  toward the user's storage); nothing is lost.

## Decision
1. **Connect guard.** `DriveBackup.choose` also looks for `coffee-diary-backup.zip` in the app folder and returns
   its metadata (id, `modifiedTime`, `size`). When one exists and either it is not the file this location already
   writes (same account, same cached file id) **or the backup is held** (`paused`: re-picking Cloud backup after a
   Cancel is no consent to overwrite, so the guard shows again), `BackupService.chooseLocation` commits the
   location **with that file id and `paused: true`** before anything else and writes nothing. The UI then downloads the file to a temp file, reads it
   with the existing `DataTransfer.readImport` (counts, date) and shows the guard sheet:
   - **Restore this backup** → the existing import preview with that plan (Merge / Replace all, Undo). Applied →
     the pause ends without a copy (the phone now holds that backup). Preview dismissed → still paused. **Undo** of
     that import → `BackupService.pause()`: held again, so the data from before the restore never replaces the
     Drive backup without a confirmed choice.
   - **Replace it with this phone's data** → confirm → `resume(keepPrevious: true)` (copy, then the pause ends) →
     "Back up now".
   - **Cancel** (or dismiss, Back, app killed) → stays connected and paused: no automatic write until the user
     restores, resumes or backs up by hand. Settings and Backup & export show the paused rows.
2. **The write path never overwrites an unknown file.** `put()` with no live cached file id that finds a
   same-named file returns the new `BackupWriteStatus.exists` with the found id; the service pauses (no write).
   A "Back up now" that ends in `exists` shows "Automatic backup paused", never "Backup saved". Defence in depth for refs saved before R16, a lost create response, or a file created meanwhile by another phone.
3. **Leaving the pause on Drive by overwriting saves the copy first.** `BackupService.resume({keepPrevious = true})`
   on a Drive location calls `DriveBackup.keepPrevious` before it clears the flag; a failure (offline, access)
   leaves the backup paused and is reported. Used by the guard's Replace, by "Resume automatic backup", and by
   "Back up now" while paused, which now **also ends the pause** (after the kept backup is overwritten the pause
   protects nothing, and a second "Back up now" would otherwise overwrite the copy with the first one's data).
   Folder locations: unchanged except that a confirmed "Back up now" while paused ends the pause too.
4. **Restore from Google Drive.** Shown next to "Import a backup" (Backup & export → Restore, and the paused rows in
   Settings) when the location is Drive. Lists the current file, its older revisions and the "(previous)" copy,
   newest first, with date and size; picking one downloads it to `<temp>/drive-restore/` and opens the same import
   preview. An applied import from Drive ends a pause without a copy (as in 1); its Undo holds the backup again
   (paused, as in 1), also when it was not paused before the restore.
5. **One import UI.** `importBackup` is split so the file picker, the guard and the Drive list all hand a file (or
   a plan already read) to one continuation `importPlan(context, ref, plan, {onUndone})`: preview → apply with
   progress → SnackBar with Undo; the Drive flows pass `onUndone: service.pause`.
6. **Network and offline.** Network only for the user's Drive actions (connect, list, download, copy) and the
   existing backups. Offline → the existing "No internet connection" SnackBar; nothing changes, the rest of the
   app works. No new `HttpClient` site: all calls live in `drive_backup.dart` / `drive_session.dart` (guard test).
   Redirects on downloads are not followed (the bearer token never leaves `www.googleapis.com`). A download whose
   body stalls (no bytes for `timeout`) or exceeds the transfer limit fails the stream itself and surfaces as a
   `DriveFailure` (`.part` deleted), never as an `Error` that `on Exception` handlers miss. A full Drive on the
   copy maps to `storageFull` → the existing "storage full" message (`backupErrorStorageFull`).
7. **Persisted state.** Nothing new: the file id goes into the existing location ref, the hold is `paused`. No DB
   row, no export change (device-local, ADR-0021 exception). The "(previous)" copy and revisions live in Drive.
   **`backup_state.json` (and its `.tmp`) is excluded from the OS backup on Android**: `android:fullBackupContent`
   = `res/xml/backup_rules.xml` (Android ≤ 11 Auto Backup) and `android:dataExtractionRules` =
   `res/xml/data_extraction_rules.xml` (Android 12+ cloud backup and device transfer). Device-local state must
   not travel to a new install: restored, it would carry the Drive file id and `paused: false`, and the
   non-interactive AuthorizationClient call still returns a token after a reinstall, so the next change would
   PATCH Drive with the restored (possibly older) data without the guard. The database and photos stay in the
   OS backup (M11 RL8); the backup location is chosen again, and choosing Drive shows the guard.
8. **iOS and phones without Play services.** No Drive API (ADR-0037): no guard, no "Restore from Google Drive". The
   Home link leads to Backup & export, where "Import a backup" opens the Files picker (iCloud Drive, the Google
   Drive app's provider, …).

## Consequences
- The owner's incident cannot repeat through the app on Android, including after an OS restore (Auto Backup or
  device transfer): a found backup is never written before a choice, the location that would skip the guard is
  not restored, and every overwrite the user confirms keeps one copy with no expiry.
- An OS restore on Android brings back the data but no backup location: the backup shows Off until the user
  chooses it again (M11 RL8). Folder locations on Android are not restored either (same file).
- No dependency, no permission, no schema or export change. About six more REST calls in `drive_session.dart`.
- `BackupWriteStatus` gains `exists` (Dart only; the native channels never send it).
- Re-picking Drive on the phone that writes that file shows no guard; picking it on another phone or after a
  reinstall always does, even when the found backup is older than the phone's data (safe default).
- Active users make many revisions (one per automatic backup); with Drive's 100-revision rule the list may span
  fewer than 30 days. The UI says "about 30 days", as the owner wrote.
- After a Drive restore the backup runs again; an "Undo import" holds it again (paused), so the data from before
  the restore reaches Drive only through Resume / Back up now, which keep the "(previous)" copy first. Undoing a
  restore from the list while the backup was active also leaves it paused (safe default; one Resume to go on).
- A lost create response can pause the backup on the app's own new file (`exists`); "Resume" fixes it.
- Privacy text: "uploads the backup file" gains "and downloads it when you restore it". Play Data safety unchanged.

## Open items
- ~~Folder locations still write at once into a folder that already holds a backup~~: done, see "Addendum: device
  folders".
- **iOS device backup:** `<app-support>` (`Library/Application Support`) is in the iCloud / Finder device backup,
  so a restore to a new or reset iPhone brings back `backup_state.json` with the folder bookmark; if the bookmark
  resolves, the next change writes the restored data into that folder at once, over a possibly newer backup.
  Fix (not done in R16): set `NSURLIsExcludedFromBackupKey` (`URLResourceValues.isExcludedFromBackup`) on
  `backup_state.json` from the `coffee_diary/files` channel, like the Android exclusion (M11 RL8).

## Addendum: device folders (2026-12-04)
Owner (after the rc.19 emulator test showed a picked folder's backup overwritten at once): "Va bene se è per il
locale come dici aggiungilo". Binding text in `docs/OWNER_DECISIONS.md` (R16, last bullets).

1. **Detection is native, at pick time.** `chooseBackupLocation` already resolves the "Coffee Diary" folder; it now
   looks for `coffee-diary-backup.zip` there **before** creating it. Found and non-empty → left untouched and
   returned as `existing` (`{modified: ms, size}`; either may be missing). Android: `DocumentsContract` child query,
   `COLUMN_SIZE` / `COLUMN_LAST_MODIFIED` (a provider without a size counts as a backup). iOS: a coordinated
   metadata-only read (`.immediatelyAvailableMetadataOnly`), so an iCloud file not on the phone is not downloaded;
   its `.icloud` placeholder counts (date and size unknown). An empty file (left by an earlier pick whose first
   write failed) is not a backup: no guard.
2. **Same rule as Drive** (`_isUnknown`): the guard shows when the picked folder is not the location this phone
   already writes (another tree URI / bookmark, or none) or when the backup is held. Re-picking the folder being
   written: no guard, it writes. On iOS a new bookmark of the same folder may differ byte-for-byte from the stored
   one: the guard then shows (safe side). Automatic runs and "Back up now" on the chosen folder overwrite as before:
   `put()`'s `exists` stays Drive-only.
3. **One type, one guard.** `FoundBackup` (interface: `modifiedTime?`, `size?`) is implemented by `FolderBackup` and
   `DriveBackupVersion`; `chooseLocation` returns `FoundBackup? existing`; `BackupService.downloadBackup(found, to)`
   downloads a Drive version or copies the folder's file through the new `FileTransfer.readBackup` (read only, into
   the app's cache, `.part` then rename). `backupGuard`, `showFoundBackupSheet` and `applyRestoredPlan` serve both;
   only the title, the Replace hint and the Replace confirm differ (`foundBackupTexts`, four `folder*` keys).
   Restore, Undo (re-holds) and Cancel (stays held) behave exactly as for Drive.
4. **No "(previous)" copy in a folder.** Rejected as not cheap and safe on every provider: SAF has no portable
   server-side copy (`DocumentsContract.copyDocument` only where the provider sets `FLAG_SUPPORTS_COPY`), so the
   phone would stream the whole ZIP through itself (for cloud providers a download plus an upload, tens of MB);
   `createDocument` with a taken name auto-renames ("… (1).zip") on many providers, so "exactly one copy" needs
   find-then-truncate per provider; a half-written copy would sit next to the backup. iOS could do it cheaply, but
   the two platforms would then differ. Instead the sheet says "no copy is kept" and the confirm suggests
   restoring or copying the file first. Revisit if the owner asks.
5. **Every Undo of a restore holds the backup** (emulator finding, 2026-12-04: the persistent "Undo the last
   import" row skipped the SnackBar's re-hold, and the next automatic run wrote the pre-restore data over the
   folder backup; Drive had the same gap). `importPlan(…, restore: true)` → `DataTransfer.applyImport(…, restore:
   true)` writes a marker `before-import.restore` next to the safety copy (`<app-support>/safety/`); it is
   replaced with the copy (a plain import deletes it), removed with it by a local reset, and kept by an undo (so
   undoing the undo says the same). `undoLastImport()` returns whether the marker was set, and the one `_undo`
   (SnackBar and row, also after a restart) then calls `BackupService.pause()`. The marker is device-local like
   the safety copy: ADR-0021's exception applies, no export change. Replaces the `onUndone` callback.
6. **Fail closed on detection** (Rita, 2026-12-04). Android: a found file whose metadata cannot be read, a listing
   still loading (`EXTRA_LOADING`) and a create the provider renamed ("… (1).zip", deleted again) all count as a
   backup with unknown date and size; a 0-byte file is "no backup" only on local storage
   (`com.android.externalstorage.documents`). iOS: a failed file coordination counts as a backup.
7. **Consequences.** `FileTransfer` gains `readBackup` and `chooseBackupLocation` returns `BackupChoice?`
   (channel: `existing` map; `readBackup` method). No new permission, no persisted field, no export change.
   Unverified on devices: SAF metadata of third-party providers (Drive app, OneDrive), iCloud placeholders.

## Notes
- 2026-12-04 (Rita review, R16): amended in place before release. (1) Android Auto Backup / device transfer
  restored `backup_state.json`, so a reinstall could skip the guard → exclusions in `backup_rules.xml` and
  `data_extraction_rules.xml` (Decision 7). (2) Undo after a Drive restore left the backup active → `importPlan`
  `onUndone` re-holds it (Decisions 1, 4, 5). (3) A stalled download threw a `StateError` from the sink close →
  the stream fails, `DriveFailure` (Decision 6). (4) "Back up now" ending in `exists` said "Backup saved" → shows
  paused (Decision 2). (5) Re-picking Cloud backup while held skipped the guard → it shows again (Decision 1).
  (6) `storageFull` on Drive reads/copy fell back to a generic error → `backupErrorStorageFull` (Decision 6).
- TODO (coordinator, R16 device check S3, real account on Android): (a) did an unpinned older revision download
  directly, or was the pin → download → unpin path needed? (b) did `files.copy` keep the given `modifiedTime` on
  the "(previous)" copy? (c) did `alt=media` answer 200 with no redirect? (d) after uninstall + reinstall (and
  after an Auto Backup restore), does the silent token come back, and does picking Drive still show the guard
  with no upload before a choice?

## Sources (retrieved 2026-12-04)
- Manage file revisions: https://developers.google.com/workspace/drive/api/guides/manage-revisions
- revisions.list / get / update and the Revision resource:
  https://developers.google.com/workspace/drive/api/reference/rest/v3/revisions
- files.copy: https://developers.google.com/workspace/drive/api/reference/rest/v3/files/copy
- files.delete: https://developers.google.com/workspace/drive/api/reference/rest/v3/files/delete
- File resource: https://developers.google.com/workspace/drive/api/reference/rest/v3/files
