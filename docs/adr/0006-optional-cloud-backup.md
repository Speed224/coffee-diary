# ADR-0006: Optional cloud backup through the system file picker

- Status: Superseded by ADR-0021 · 2026-11-30

## Context
The owner wants an optional cloud backup without breaking offline-first and without accounts.

## Decision
Backup = the same export ZIP, saved to a folder the user picks through the OS file picker
(iOS Files → iCloud Drive; Android Storage Access Framework → Google Drive, etc.).
Optional automatic backup re-writes the ZIP to that folder after changes (debounced) or on a schedule.
No Google/Apple SDKs, no API keys, no OAuth.

## Consequences
Sync is one-way backup, not live multi-device sync. Restore = import of that ZIP.
Behaviour of background writes to cloud folders differs per OS and must be tested on devices.
