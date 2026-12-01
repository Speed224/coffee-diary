# ADR-0021: Automatic backup — one rolling file at a user-chosen location, written after changes

- Status: Accepted · 2026-11-30 (to be implemented in M6). Backup location part superseded by ADR-0036 (F1). No-account principle superseded for the Drive option by ADR-0037.
- **Supersedes ADR-0006** (keeps its principle: the export ZIP through the OS file picker, no account, no
  SDK, no API key; refines "folder" and "debounced or on a schedule").
- Uses ADR-0019 (`coffee_diary/files`) for the location and the write.

## Context
Optional backup to iCloud Drive / Google Drive with no cloud SDK. The data changes only while the app runs
(no sync, no server). iOS gives a backgrounded app ~30 s with a background task and no reliable periodic
execution; Android can run a backgrounded process for a while but kills it at will. Cloud providers write
locally and upload later. Google Drive on Android exposes single documents, not folders (ADR-0019).

## Options for when to write
- **A. On a clock (daily, `WorkManager`/`BGTaskScheduler`).** Writes the same bytes when nothing changed;
  needs `androidx.work` or BGTask registration; iOS gives no timing guarantee.
- **B. After changes (chosen):** a reactive service watches drift `tableUpdates()`; it writes 2 minutes
  after the last change while the app is open, and at once when the app leaves the foreground (iOS inside a
  background task). A persisted "pending" flag covers kills: the next launch backs up. Nothing runs when
  nothing changed.

## Options for what to write
- **A. Timestamped files with rotation** (keep N). Needs listing and deleting in the location: impossible
  on Android Drive (single document grant).
- **B. One rolling file `coffee-diary-backup.zip`, replaced each time (chosen).** The same on both OSes.
  iOS replaces it atomically (coordinated write to a temp name, then `replaceItemAt`); Android rewrites the
  granted document (`"wt"`; a kill mid-write can leave a damaged file until the next run, which import
  then refuses). History is the user's manual exports (timestamped) and the provider's own versions
  (Google Drive keeps revisions). The UI says so.

## Device-local state is not exported
The location grant (Android URI / iOS bookmark), its label, "automatic on/off", "pending", and last
attempt/success/error belong to this phone: they are meaningless on another device and must survive a
replace import. They live in `backup_state.json` in the app-support directory (`path_provider`), not in
the DB (a DB row would also trigger `tableUpdates` and mark the backup pending). This is the documented
exception to golden rule 4.

## Decision
- `lib/core/backup/`: `BackupState` (+ `BackupStateStore`: file and in-memory), `BackupService`
  (reactive; clock, timers, lifecycle and writer injected), providers.
- Location gone or grant lost → status `unavailable`; the service keeps `pending` and stops writing until
  the user chooses the location again or taps "Back up now"; Settings shows the error. Other I/O errors →
  `failed`, retried on the next trigger.
- Default off. Choosing a location turns automatic backup on and writes once immediately.

## Consequences
- No new dependency, no background-execution API, no notification.
- The owner device test decides whether Google Drive on Android accepts later writes; if not, the UI copy
  points Android Drive users to manual export.
- A mistake (e.g. deleting a coffee) reaches the rolling backup within minutes; "Undo import" and manual
  exports cover restores. Versioned history (daily generations) is a later option where folders exist.
