# ADR-0019: Share, save, open and backup location through our own `coffee_diary/files` channel

- Status: Accepted · 2026-11-30 (to be implemented in M6). Backup location part superseded by ADR-0036 (F1).
- Replaces the *planned* `share_plus` and `file_selector` entries in ARCHITECTURE (never added).
- Same trade-off as ADR-0014 and ADR-0017. Adds `path_provider` as a **direct** dependency (it is already
  in the lockfile through `drift_flutter`, so it adds no code).

## Context
M6 needs five file operations on Android (minSdk 26) and iOS 15+:
1. **Share** a file (system share sheet: Drive, mail, chat…).
2. **Save as** a file to a place the user picks (Files/iCloud Drive, device storage, Google Drive…).
3. **Open** a file the user picks (import).
4. **Choose a backup location once** and keep write access across app restarts (automatic backup).
5. **Write** the backup there later, without UI, and tell "location gone" from other failures.

M9 (share card) needs (1) again for an image.

## Options
- **A. `share_plus` + `file_selector`.**
  - `share_plus` pulls `cross_file`, `mime`, `file`, `ffi`, `win32`, `web`, `url_launcher_*` and a
    platform interface for desktop/web we do not ship.
  - `file_selector` covers (3). On Android it has no "save as"; on iOS it has no folder picker and no
    "save as". Neither keeps a persistent grant (Android persisted URI permission, iOS security-scoped
    bookmark), so (4) and (5) still need native code of ours.
- **B. `file_picker` + `share_plus`.** `file_picker` adds "save as" and a directory picker but still no
  persistent write grant; more transitive packages.
- **C. One channel of ours, `coffee_diary/files`. (chosen)**
  - Android (~220 lines Kotlin, platform APIs only): `ACTION_SEND` + `FileProvider` (share),
    `ACTION_CREATE_DOCUMENT` (save as, backup location), `ACTION_OPEN_DOCUMENT` (open),
    `takePersistableUriPermission` (keep the grant), `ContentResolver.openOutputStream(uri, "wt")` (write).
  - iOS (~200 lines Swift, UIKit + Foundation): `UIActivityViewController` (share),
    `UIDocumentPickerViewController` for exporting (save as), opening `.zip`/`.json` as copies (open) and
    opening a `.folder` (backup location), a security-scoped bookmark of that folder, `NSFileCoordinator`
    for the write, `beginBackgroundTask` to finish a backup after the app leaves the foreground.
  - Pro: no Dart dependency, no new permission on either OS, exactly the five operations, one place for
    the M9 share. Con: native code we own, checked by hand on devices.

## Backup location: why a file on Android and a folder on iOS
- Google Drive's Android provider does not offer folder trees (`ACTION_OPEN_DOCUMENT_TREE`; community
  reports, not documented by Google), but it does appear in `ACTION_CREATE_DOCUMENT`. So on Android the
  user picks **the backup file** (`coffee-diary-backup.zip`) and the app keeps a persisted read/write grant
  on that document. Whether Drive honours a later `"wt"` write is device-tested in M6 (DoD); if it does not,
  the app reports "this location can't be used for automatic backup" and Drive stays available for manual
  export (share / save as).
- iOS has no durable grant on a file created through the export picker, but folders chosen in the picker
  give a security-scoped URL that can be bookmarked (Apple's documented way). So on iOS the user picks
  **a folder** (iCloud Drive, On My iPhone, any File Provider such as Google Drive) and the app writes
  `coffee-diary-backup.zip` inside it.
- Dart sees one opaque `BackupLocation(ref, label)`; the native side knows which kind it is.

## Decision
- `lib/core/platform/file_transfer.dart`: `abstract interface class FileTransfer` + `ChannelFileTransfer`
  + `fileTransferProvider` (overridable in tests). Methods: `share`, `saveAs`, `openFile`,
  `chooseBackupLocation`, `writeBackup`, `releaseBackupLocation`, `beginBackgroundWork`,
  `endBackgroundWork`. Cancel returns `null`/`false`; `MissingPluginException` is **not** swallowed here
  (unlike keep-awake): these calls are user-visible actions and must report failure.
- Native work that copies files runs off the main thread; replies go back on the main thread.
- No `MANAGE_EXTERNAL_STORAGE`, no storage permission, no Info.plist key.

## Consequences
- Android manifest gains a non-exported `FileProvider` (`${applicationId}.files`, `cache-path exports/`).
- Revisit (new ADR) if we need share targets with text + file combos, or opening backups from other apps
  ("Open in Coffee Diary", document types).
- The owner device test covers iCloud Drive (iOS) and Google Drive (Android) for share, save as, open and
  automatic backup.
