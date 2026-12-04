# ADR-0041: Reset local data, with automatic backup paused so the last backup survives

- Status: Accepted · 2026-12-02 (owner request: "reset the local data, not the backups"). Amended 2026-12-03
  (no auto-resume after an import, see "Amendment"). **Partly superseded by ADR-0053** (R16, 2026-12-04): an
  applied import from the connected Drive backup and a confirmed "Back up now" also end the pause; on Drive the
  pause doubles as the connect guard's hold.
- Builds on ADR-0021 (one rolling backup file, written after changes), ADR-0036/0037 (folder and Drive
  locations), ADR-0020 (replace import in one transaction), ADR-0022 (photo files).

## Context
The owner wants to start from zero on the phone without losing the backups. The automatic backup keeps
**one** rolling file (`coffee-diary-backup.zip`) and writes it 2 minutes after any change, when the app goes
to the background and at the next start while a change is pending. A reset is a change: without a guard the
next trigger would overwrite the user's only backup with an empty database. That is the worst outcome
this feature can have, so it is prevented by design, not by timing.

## Decision
1. **Entry point.** Settings → Backup & export → last section "Start over" → a "Reset local data"
   `ActionTile` with the error colour. Step 1 is a sheet that offers a backup first ("Back up now" through the
   existing back-up-now path when a location is configured, "Save a copy" through the existing export, or
   "Continue without backup"); it says when the last backup failed or misses recent changes
   (`BackupState.failing` / `pending`). A successful backup or copy goes on to step 2; a failed or cancelled one
   shows the sheet again. Step 2 is `showConfirmDialog` with a new `acknowledge` checkbox that enables the red
   "Delete everything" button; Cancel is the default (focused, and any dismissal is a cancel).
2. **Pause flag.** `BackupState.paused`, saved in `backup_state.json` (device-local like the location,
   ADR-0021; never in the DB or the export). While paused no automatic trigger writes: the debounce timer is
   not armed, the background and next-start triggers do nothing, and a run already queued stops before it
   builds. Only explicit user actions write: "Back up now" asks first whenever the backup is paused (a superset
   of "when the database is empty": paused means the phone and the backup differ on purpose).
   Choosing a location while paused stores it but does not write (picking a folder is not consent to
   overwrite a backup that may be in it).
3. **`LocalReset.run()`** (`core/data/local_reset.dart`), in this order:
   a. `BackupService.pause()`: cancels the debounce, waits for a write in flight (it backs up the data as it
      was before the reset), then saves the flag with a strict save. If the flag cannot be saved the reset
      throws before anything is deleted.
   b. Cancels the rating reminders (the same callback a replace import uses).
   c. One transaction: deletes every exported table (children first) and the settings rows
      (`deleteAllRows`, shared with the replace import), then `AppDatabase.seedFreshInstall()`, the seeders a
      new install runs (built-in catalog values and methods with their sort orders; since ADR-0043 the default sync
      source instead of the preset waters). A failure
      rolls everything back: the database is untouched.
   d. Deletes the app's photo directory (`PhotoStore.deleteAll`), the camera captures, the backup build copy
      (`<temp>/backup`) and the import safety copy (`<support>/safety`, so "Undo the last import" cannot bring
      the data back). `<temp>/exports` is left: the share target may still be reading the copy the user just
      saved (it is replaced by the next export and is OS cache).
   e. Publishes the default settings. The backup location, Drive link, last-backup info and the pause flag
      live outside the database and are kept.
   The UI then invalidates the in-memory choices (stats filters, period) and goes to the Diary tab.
4. **Leaving the pause.** Settings shows "Automatic backup paused" with "Import a backup" (the import flow)
   and "Resume automatic backup", which warns that the next backup overwrites the backup file with what is on
   the phone now and needs a confirm. Only that confirmed Resume lifts the pause (amended 2026-12-03: imports
   no longer resume).

## Consequences
- The last backup is safe until the user resumes or backs up by hand; tests drive a change plus the
  debounce, a background and a restart after a reset and expect no write.
- One more device-local field; no exported field, no schema change.
- Not covered: a fresh install (or cleared app data) whose user picks the folder that already holds an old
  backup still writes at once (existing behaviour of `chooseLocation`, ADR-0036).

## Amendment 2026-12-03: no auto-resume after an import
The first version resumed a paused backup after any successful **replace** import (`DataTransfer.replaced`).
Rita's rc.11 review found the data-loss path: reset → replace-import the demo → the backup resumes → the next
trigger overwrites the one kept backup file with demo data. Coordinator decision (option a):
- No import resumes the backup, merge or replace. The pause stays and the "Resume automatic backup" row stays
  visible; the user resumes explicitly, with its existing warning and confirm.
- "Undo the last import" is a replace import too, so an undo whose safety copy was taken while paused leaves
  the backup paused.
- `DataTransfer.replaced` and `BackupService(restored:)` are removed. Tests: `local_reset_test.dart` (a replace
  import and an undo after a reset keep the backup paused, nothing is written).
