# ADR-0036: Backup location — an explicit Google Drive option and an automatic "Coffee Diary" folder

- Status: Accepted · 2026-11-30 (to be implemented in F1, spec `docs/specs/f1-owner-feedback.md` §4.9). Android Drive option superseded by ADR-0037 (F2)
- Supersedes the **location** part of ADR-0021 ("Backup location opens one system picker") and ADR-0019's
  rule "on Android the backup location is the backup file". The rolling file, the write triggers and the
  device-local state of ADR-0021 stay.

## Context
The owner tested automatic backup to Google Drive on Android 16 and it worked (one `ACTION_CREATE_DOCUMENT`
file, rewritten with `"wt"`). He asks for (1) an **explicit "Google Drive" choice** instead of finding Drive
inside a generic picker, and (2) a **folder named after the app created automatically** when it does not
exist.

Hard constraints: no `INTERNET` permission (rule 1, ADR-0033 gate), no account, no API key or OAuth client
secret in the app or the repo (rule 9). So the **Google Drive REST API / Google Sign-In / OAuth are excluded**;
everything goes through the Storage Access Framework (Android) and the document picker (iOS), where the
Drive app or iCloud does the network work.

Facts that shape the design:
- A `DocumentsProvider` appears in the folder picker (`ACTION_OPEN_DOCUMENT_TREE`) only when its roots set
  `FLAG_SUPPORTS_IS_CHILD` and implement `isChildDocument()`. Google Drive's provider
  (`com.google.android.apps.docs.storage`) does not: Drive folders cannot be granted as trees, only single
  documents (`ACTION_OPEN_DOCUMENT` / `ACTION_CREATE_DOCUMENT`). Reported since 2019; no source found that
  shows a change up to Android 16, and the owner's M6 test matches it.
- Creating a folder (`DocumentsContract.createDocument(parent, MIME_TYPE_DIR, name)`) needs a write grant on
  the **parent**: possible with a tree grant, impossible with a single-document grant.
- `EXTRA_INITIAL_URI` is a hint: a document or tree URI; for a file the picker opens its parent; unknown
  locations fall back to the system default. Drive's document ids are opaque and per account: there is no
  documented way to build "the Drive root" URI.
- Android 11+ forbids tree grants on the storage root and `Download/` (the user picks e.g. `Documents/`).
- iOS: the folder picker can start in a directory (`directoryURL`, iOS 13+) only if we know its URL. The iCloud
  Drive URL of an app folder needs an iCloud entitlement + ubiquity container, which needs the paid Apple
  Developer Program (owner question Q3, open).

## Options
- **A. Drive REST API with OAuth.** Real folders and listing. Needs `INTERNET`, Google Sign-In, a client id,
  token storage. Breaks rules 1, 3, 9. Rejected.
- **B. Try the tree picker on Drive first, fall back to a file.** Drive never appears in the tree picker, so the
  user would always see a useless picker first. Rejected.
- **C. Two explicit targets on Android, folder-with-subfolder everywhere else. (chosen)**

## Decision
- **Android — "Backup location" opens a choice:**
  - **Google Drive** (shown only when the Drive provider resolves: `packageManager.resolveContentProvider(
    "com.google.android.apps.docs.storage", 0)`, made visible by a `<queries><provider
    android:authorities="com.google.android.apps.docs.storage"/></queries>` manifest entry — no permission):
    `ACTION_CREATE_DOCUMENT` of `coffee-diary-backup.zip` (as today). `EXTRA_INITIAL_URI` = the current backup
    document when it is on Drive (picker opens its folder); for the first pick, the Drive root URI only if the
    F1 spike proves DocumentsUI opens it (`content://com.google.android.apps.docs.storage/root/<rootId>`, root
    id read with `adb shell content query`); otherwise no hint. The app **cannot create the folder** on Drive;
    the sheet and the picker hint tell the user to tap "New folder", name it "Coffee Diary" and save inside.
  - **Folder on this phone or another app**: `ACTION_OPEN_DOCUMENT_TREE` (+ persistable read/write grant).
    If the picked folder is not itself named "Coffee Diary", find a child directory with that name or create it
    (`createDocument(MIME_TYPE_DIR)`); then find or create `coffee-diary-backup.zip` in it. The stored `ref` is
    the **tree URI**; each write resolves (and re-creates if deleted) folder and file under the tree, so a
    deleted file or folder is recreated instead of pausing backups. A provider that refuses `createDocument`
    → `notPersistable`-style error "This location can't hold the backup folder".
  - Existing document refs (M6) keep working unchanged: native code tells the kinds apart by
    `DocumentsContract.isTreeUri(ref)`.
- **iOS — one folder picker** (no separate iCloud entry: there is no entitlement-free way to open it at iCloud
  Drive). After the pick: use the folder if it is named "Coffee Diary", else create or reuse the "Coffee Diary"
  subfolder (coordinated, under security scope) and write there; the bookmark stays on the picked folder and
  each write re-creates the subfolder if needed. Hint copy names iCloud Drive as the usual choice.
  *Future (Q3 = paid account):* an iCloud ubiquity container gives an automatic "Coffee Diary" folder in iCloud
  Drive with no picker at all — a new ADR then.
- **Dart** (`core/platform/file_transfer.dart`, `core/backup/`): `enum BackupTarget { drive, folder }`;
  `Future<Set<BackupTarget>> backupTargets()` (Android `{drive?, folder}`, iOS `{folder}`; tests via
  `FakeFileTransfer`); `chooseBackupLocation({fileName, folderName, target})`. `BackupLocation(ref, label)` and
  `backup_state.json` keep their shape (the ref is opaque; the kind is in the URI), so no state migration and
  still nothing exported (ADR-0021 exception). The folder name is the constant `backupFolderName = 'Coffee
  Diary'` (brand name, not translated).

## Consequences
- Still no network permission, no account, no secret; the Drive app uploads the file as before.
- On Drive the folder is a user step (one tap in the picker), stated in the UI; elsewhere it is automatic.
- Tree mode heals a deleted file/folder; document mode still pauses with "Can't reach the backup location".
- One manifest `<queries>` entry (package visibility, not a permission; the ADR-0033 gate is unaffected).
- Pre-release: an iOS bookmark chosen before F1 starts writing into a new "Coffee Diary" subfolder; the old
  file stays where it was (no installed users yet).
- Owner verification on the A142: Drive option, folder creation on internal storage, a provider without tree
  support (Drive) absent from the folder option.

## Sources (retrieved 2026-11-30)
- Android Developers, *Access documents and other files from shared storage* (tree access, `EXTRA_INITIAL_URI`,
  Android 11 restrictions): https://developer.android.com/training/data-storage/shared/documents-files
- Android Developers, `DocumentsContract` reference (`EXTRA_INITIAL_URI`, `createDocument`, `isTreeUri`):
  https://developer.android.com/reference/android/provider/DocumentsContract
- Ian Lake, *Building a DocumentsProvider* (tree support needs `FLAG_SUPPORTS_IS_CHILD` + `isChildDocument`):
  https://medium.com/androiddevelopers/building-a-documentsprovider-f7f2fb38e86a
- Nextcloud issue #303 (provider hidden from the tree picker without subtree support):
  https://github.com/nextcloud/android/issues/303
- Stack Overflow answer (2019, mirror) — Google Drive does not support `ACTION_OPEN_DOCUMENT_TREE`:
  https://kiwix.lema.org/stackoverflow.com_en_all_2023-11/a/59390835
