# ADR-0064: Recovery when the database does not open

- Status: Accepted · 2026-12-31
- Owner decision: `docs/OWNER_DECISIONS.md` → "Recovery screen". Builds on ADR-0010, ADR-0020, ADR-0041, ADR-0053.

## Context
`main()` read the settings from the database before `runApp`. When the file did not open (damaged, a failed upgrade,
no space), the app stayed on the launch screen at every start, with no way to reach the data.

## Decision
1. **`launch()` opens the diary or shows `RecoveryScreen`**, a small app of its own: the settings are in the
   database that does not open, so it uses the system theme and language and the default hand.
2. **Nothing on that screen deletes data.** Start from scratch and Restore move the database, its journals and
   `photos/` to `<app-support>/set_aside/<epoch ms>/`. Photos must move too: the janitor would delete them as
   unreferenced files of the new, empty diary. Renames need no free space.
3. **All or nothing.** `moving.json` lists the files before the first move and is deleted once the new diary opened,
   was filled and the automatic backup was paused. A failure puts the files back at once; a killed app does at the
   next launch. So a cancelled or failed restore changes nothing.
4. **The automatic backup is paused** (the `paused` flag of ADR-0041), so the new diary never replaces the last good
   backup by itself.
5. **Backup & export lists each diary set aside**: save a copy, or delete after a confirm. "Reset local data" deletes
   them too. They are left out of Android's cloud backup (25 MB limit) but follow a device transfer.
6. **Save a copy** is a ZIP of the files as they are. It cannot be imported: it is for repair by hand.

## Rejected
- **Copying the database before every upgrade.** Creation and upgrade are one transaction since 2026-12-31: a failure
  leaves the file as it was, so a copy would only double the space needed.
- **Repairing the file in the app.** No failure seen so far would make it testable.

## Consequences
- When even an empty diary cannot be created (no space), the screen says so and stays: freeing space and trying again,
  or saving a copy and reinstalling, are the only ways on.
- A kill between pausing the backup and deleting `moving.json` brings the old diary back with its backup paused:
  safe, and visible in Settings.
- iOS includes `set_aside/` in the iCloud device backup, like the rest of Application Support.
- Reminders already scheduled for the old diary still fire; opening one shows that the brew is missing.
