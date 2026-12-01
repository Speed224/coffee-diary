# F2 — Google Drive backup through the Drive API (spec)

Owner: **Arturo** · Branch `feat/f2-drive-backup` (off `main` **after F1 is merged**) · **ADR-0037**. Related:
ADR-0021 (rolling backup, device-local state), ADR-0036 (F1 backup location; its Android Drive option is
replaced here), ADR-0023 (ML Kit) and ADR-0033 (release gates).

Source: owner decision 2026-12-01: "Per drive è scontato serva internet, è una di quelle funzioni extra".
With the F1 Drive option (one SAF document) the app cannot create the "Coffee Diary" folder. The owner wants
the app to create or reuse that folder automatically. Google Drive becomes an **optional online add-on**.
Everything else stays offline.

## 0. Decisions

| # | Decision |
|---|---|
| GD1 | **Android "Backup location" → "Google Drive (Google account, needs internet)"** replaces the F1 SAF Drive entry. The app creates or reuses **My Drive › Coffee Diary** and keeps `coffee-diary-backup.zip` in it. The "Folder on this phone or another app" option is unchanged. |
| GD2 | Auth = our own channel `coffee_diary/google_auth` on `play-services-auth` **AuthorizationClient**. Scope **`drive.file` only**. No Google sign-in screen of our own and no stored token. Google Play services shows the account chooser and consent and caches the token. |
| GD3 | API = **Drive REST v3, about six calls on `dart:io` `HttpClient`**. No pub package (`googleapis`, `http` and `google_sign_in` were rejected in ADR-0037). |
| GD4 | **iOS keeps the Files flow** (ADR-0036), owner answer Q3: the minimum for now. The Google Drive app's File Provider is a normal folder in the picker; "Coffee Diary" is created inside. No iOS OAuth client, no `Info.plist` change. Only the hint copy changes. **Verified on the simulator only; unverified on a real device** (the owner has no iPhone; the simulator cannot run the Google Drive app). |
| GD5 | The release app has **`INTERNET`** again. ML Kit telemetry is blocked by a **Network Security Config pin that matches nothing** for `*.googleapis.com` (Java HTTP stack only). Gate 1b checks it. **Hard requirement:** the pin must NOT break the Drive REST calls (Dart `HttpClient`) or the Google Play services authorization. The S1 spike proves both (§10 step 4). If either breaks, the narrower fallback (pin only `firebaselogging.googleapis.com` + `firebaselogging-pa.googleapis.com`) is the plan. **Spike 2026-12-01: the broad pin passes (ADR-0037 notes); no fallback.** |
| GD6 | **No global "online features" switch.** Drive is opt-in through the location choice and opt-out through another location or "Disconnect Google Drive". |
| GD7 | **Offline → wait, don't fail:** a new `BackupError.offline` is not shown in red. `pending` and automatic backup stay on, and the next trigger retries (change, leaving the app, returning to it, start). No connectivity listener. |
| GD8 | **Self-healing:** if the user deleted or trashed the file or the folder, the app creates it again on the next backup. A moved file keeps being updated wherever it is. |
| GD9 | **Disconnect** revokes the app's Drive access (best effort; offline → only forgotten locally). The backup file stays in Drive. |
| GD10 | **Nothing new is persisted in the DB or exported.** The Drive ref (account email, folder id, file id) sits in `backup_state.json`, the device-local ADR-0021 exception. |
| GD11 | Every backup **updates the same Drive file** (resumable upload). Drive keeps older revisions for its usual period. An interrupted upload leaves the previous version intact. |
| GD12 | Uploads use **any network, mobile data included** (owner answer Q2). No Wi-Fi-only option. |
| GD13 | The Google consent screen is published **"In production"** (owner answer Q1): no 7-day grant expiry. `drive.file` is non-sensitive, so no Google verification is needed (no logo uploaded). |

## 1. Owner setup (do this once, before testing F2)

Takes about 15 minutes in a desktop browser. Use the Google account whose Drive should hold the backups.
**Nothing here is secret, and nothing goes into the app or into git.**

1. Open https://console.cloud.google.com/ and sign in. In the project picker (top bar), choose **New project**,
   name it `Coffee Diary`, then **Create**. Make sure the new project is selected.
2. Open **APIs & Services → Library**, search **Google Drive API**, open it and click **Enable**.
3. Open **Google Auth Platform** (https://console.cloud.google.com/auth/overview) → **Get started**:
   - App name `Coffee Diary`; support email = your address.
   - **Audience: External**; contact email = your address; accept the policy → **Create**.
   - **Do not upload a logo.** A logo triggers brand verification.
4. **Audience → Test users → Add users**: your Gmail address, plus any other account you will use. Leave the
   app in **Testing** only while you do steps 5–6 and the first try.
5. **Data access → Add or remove scopes**: filter for `drive.file`, tick
   `https://www.googleapis.com/auth/drive.file` → **Update** → **Save**. Add no other scope.
6. **Clients → Create client → Android**:
   - Name: `Android debug`.
   - Package name: `dev.speed224.coffeediary`.
   - SHA-1 certificate fingerprint: run the command below on **the Mac that builds the APK you install**
     (the coordinator can run it and send you the value; it is not secret):
     ```
     keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey \
       -storepass android -keypass android | grep SHA1
     ```
     The password `android` is the public default of every debug keystore.
   - Click **Create**. No client secret is shown, and none is needed. Do **not** create a "Web application"
     client and do not download any `client_secret*.json`.
7. Later, at M11 (release signing, ADR-0032), add a second Android client `Android release` with the SHA-1 of
   the release keystore:
   ```
   keytool -list -v -keystore <release.jks> -alias <alias>
   ```
   The keystore password comes from 1Password. If Google Play is used, add a third client with the SHA-1 from
   **Play Console → Test and release → App integrity → App signing**. Until then the release build is signed
   with the debug key (`android/app/build.gradle.kts`), so step 6 covers it.
8. Save a 1Password item `Coffee Diary — Google Cloud` with the project ID, the Android client IDs, the
   SHA-1s, and the console links. They are reference only and not secret. The app needs none of them.
9. iPhone: nothing to set up (GD4, owner answer Q3: the Files picker only for now). If Google sign-in on iOS is
   ever added (new ADR), its client ID is config, not a secret. It will live in an untracked
   `ios/Flutter/GoogleAuth.xcconfig` with a committed `GoogleAuth.xcconfig.example`.
10. **Audience → Publish app → Confirm**, so the status becomes **In production** (owner answer Q1). In
    "Testing", Google removes the Drive grant after 7 days. `drive.file` is non-sensitive and there is no
    logo, so no verification is needed. If the console still asks for verification, stop and tell the
    coordinator. Nothing becomes public or listed.
11. If you made a "Coffee Diary" folder by hand in Drive during the F1 test, the app cannot see it: `drive.file`
    only sees what the app created. After F2 the app creates its own "Coffee Diary" folder. Delete or rename
    the old one so you don't have two.

## 2. Dependencies, permissions, config (Sergio, S1)
- `android/app/build.gradle.kts`: add `implementation("com.google.android.gms:play-services-auth:22.0.0")`
  with the comment `// Drive backup authorization (ADR-0037)`. Measured: arm64 release **+66,257 B**. No pub
  package.
- `android/app/src/main/AndroidManifest.xml`:
  - Replace the `INTERNET` `tools:node="remove"` line and its comment with
    `<uses-permission android:name="android.permission.INTERNET"/>`, commented "Optional Google Drive backup
    (ADR-0037); ML Kit telemetry is blocked by network_security_config".
  - Add `android:networkSecurityConfig="@xml/network_security_config"` on `<application>`.
  - Remove the `<queries><provider android:authorities="com.google.android.apps.docs.storage"/>` entry (§6).
- New `android/app/src/main/res/xml/network_security_config.xml`:
  ```xml
  <?xml version="1.0" encoding="utf-8"?>
  <!-- ADR-0037: blocks Java-stack HTTPS to *.googleapis.com from this app (ML Kit datatransport telemetry).
       The pin matches no certificate. Dart's HttpClient (Drive backup) does not read this file. -->
  <network-security-config>
      <domain-config>
          <domain includeSubdomains="true">googleapis.com</domain>
          <pin-set>
              <pin digest="SHA-256">AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=</pin>
          </pin-set>
      </domain-config>
  </network-security-config>
  ```
  Android lint may warn "missing backup pin". Suppress it in the file with `tools:ignore="MissingBackupPin"`
  and the `tools` namespace.
- Debug and profile manifests: unchanged. They already have `INTERNET` for Flutter tooling.
- iOS: no change.

## 3. Platform — `coffee_diary/google_auth` (Sergio, S1)

### 3.1 Dart — `lib/core/platform/google_auth.dart` (new)
```dart
/// Why no Drive token was returned.
enum GoogleAuthFailure { offline, needsUser, notSetUp, unavailable, failed }

class GoogleAuthException implements Exception {
  const GoogleAuthException(this.failure);
  final GoogleAuthFailure failure;
}

abstract interface class GoogleAuth {
  /// Google Play services present (Android). False on iOS (missing plugin).
  Future<bool> isAvailable();

  /// A `drive.file` access token for [account] (email; null = let the user choose).
  /// [interactive]: may show account choice/consent; returns null when the user cancels.
  /// Non-interactive never shows UI: it throws `needsUser` instead.
  Future<String?> driveToken({required bool interactive, String? account});

  /// Drops a token the API rejected (401) from Play services' cache.
  Future<void> clearToken(String token);

  /// Revokes this app's access for [account]. Best effort.
  Future<void> revoke(String account);
}

class ChannelGoogleAuth implements GoogleAuth { /* channel 'coffee_diary/google_auth' */ }
final googleAuthProvider = Provider<GoogleAuth>((ref) => const ChannelGoogleAuth());
```
Mapping:
- `PlatformException.code` `offline` | `needsUser` | `notSetUp` | `unavailable` → that failure; any other
  code → `failed`.
- `MissingPluginException`: `isAvailable` returns false; the other methods throw `unavailable`.
- No Flutter UI import.

### 3.2 Android — `GoogleAuthChannel.kt` (new, ≲ 150 lines)
- Registered in `MainActivity.configureFlutterEngine` and disposed in `cleanUpFlutterEngine`, like the other
  channels. `onActivityResult` claims request code `4741` (`REQUEST_AUTHORIZE`; 4731 is PhotosChannel's). Add it to the `claimed`
  chain.
- `isAvailable` → `GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(ctx) ==
  ConnectionResult.SUCCESS`.
- `driveToken {interactive, account?}`:
  - Build `AuthorizationRequest.builder().setRequestedScopes(listOf(Scope(DRIVE_FILE)))`; when `account` is
    given, also `.setAccount(Account(account, "com.google"))`. Call
    `Identity.getAuthorizationClient(activity).authorize(req)`.
  - On success without a resolution → reply the `accessToken`.
  - Resolution needed:
    - Interactive → `activity.startIntentSenderForResult(pendingIntent.intentSender, 4741, null, 0, 0, 0,
      null)`. On the result, `RESULT_OK` → `getAuthorizationResultFromIntent(data).accessToken`;
      cancelled → `null`.
    - Not interactive → error `needsUser`.
  - Failure `ApiException.statusCode`:
    - `NETWORK_ERROR` (7) → `offline`.
    - `DEVELOPER_ERROR` (10) → `notSetUp` (no Android client for this package + SHA-1).
    - `SIGN_IN_REQUIRED` (4) or `RESOLUTION_REQUIRED` (6) → `needsUser`.
    - Anything else → `failed`.
  - One interactive call at a time; a second one → error `busy` (Dart maps it to `failed`).
- `clearToken {token}` → `clearToken(ClearTokenRequest.builder().setToken(token).build())`.
- `revoke {account}` → `revokeAccess(RevokeAccessRequest.builder().setAccount(Account(account,
  "com.google")).setScopes(listOf(Scope(DRIVE_FILE))).build())`.
- `DRIVE_FILE = "https://www.googleapis.com/auth/drive.file"`.

## 4. Drive client — `lib/core/backup/drive_backup.dart` (new, Sergio S2, ≲ 300 lines, pure Dart + `dart:io`)
```dart
class DriveRef {            // gdrive:<email>?folder=<id>[&file=<id>]   (Uri; '@' is legal in the path)
  const DriveRef({required this.account, required this.folderId, this.fileId});
  static DriveRef? parse(String ref);   // null when not a gdrive: ref
  String get ref;
}

class DriveBackup {
  DriveBackup({required GoogleAuth auth,
               Uri? apiBase,            // default https://www.googleapis.com/drive/v3
               Uri? uploadBase,         // default https://www.googleapis.com/upload/drive/v3
               Duration timeout = const Duration(seconds: 30)});
  static bool owns(BackupLocation? at);          // ref starts with 'gdrive:'
  Future<bool> isAvailable();                    // auth.isAvailable()
  /// Interactive token → email (about) → folder found or created. Null when cancelled.
  /// Throws GoogleAuthException (offline / notSetUp / unavailable / failed).
  Future<BackupLocation?> choose({required String folderName, required String fileName});
  Future<({BackupWriteStatus status, BackupLocation? refreshed})> write(BackupLocation at, File file);
  Future<void> release(BackupLocation at);       // auth.revoke(account); errors swallowed
}
```
- **The only place in `lib/` that creates an `HttpClient`** (guard test T1-13). Set
  `connectionTimeout = timeout`, and apply `timeout` to each response; the upload body gets 5 minutes. Send
  `Authorization: Bearer <token>` on every call. Close the client after each operation.
- Calls (`<api>` = `apiBase`, `<up>` = `uploadBase`; Drive query strings escape `\` and `'`):

  | Purpose | Request |
  |---|---|
  | Email for the label | `GET <api>/about?fields=user(emailAddress)` |
  | Check folder/file | `GET <api>/files/{id}?fields=id,trashed` |
  | Find folder | `GET <api>/files?q=name = 'Coffee Diary' and mimeType = 'application/vnd.google-apps.folder' and trashed = false&orderBy=createdTime&pageSize=1&fields=files(id)&spaces=drive` |
  | Create folder | `POST <api>/files?fields=id` JSON `{"name":"Coffee Diary","mimeType":"application/vnd.google-apps.folder"}` (My Drive root) |
  | Find file | `GET <api>/files?q=name = 'coffee-diary-backup.zip' and '<folderId>' in parents and trashed = false&orderBy=createdTime&pageSize=1&fields=files(id)` |
  | Create file | `POST <up>/files?uploadType=resumable&fields=id`, headers `X-Upload-Content-Type: application/zip`, `X-Upload-Content-Length: n`, JSON `{"name":…,"parents":["<folderId>"],"mimeType":"application/zip"}` → `Location`; then `PUT <Location>` with `Content-Length: n`, `Content-Type: application/zip`, the file streamed (`addStream(file.openRead())`) → `{"id":…}` |
  | Update file | `PATCH <up>/files/{fileId}?uploadType=resumable&fields=id`, same headers, body `{}` → `Location` → `PUT` as above |
- **`choose`**:
  - `token = driveToken(interactive: true)`; null → return null.
  - The account is the one Play services authorized (`AuthorizationResult.toGoogleSignInAccount()?.account`,
    returned by the channel with the token); `about` is only a fallback when it is null. Then find the folder
    or create it.
  - Switching to another Google account: Play services may silently reuse the account already granted, so
    **Disconnect Google Drive first**, then choose Google Drive again (owner device check).
  - Return `BackupLocation(ref: DriveRef(email, folderId).ref, label: 'Google Drive · <email> › Coffee Diary')`.
    The label is a brand and an address, so it is not translated.
  - `BackupService` then writes once (as today).
- **`write`**:
  - `token = driveToken(interactive: false, account: ref.account)`.
  - If `fileId` is set: check the file. If it exists and is not trashed → update it; done.
  - Otherwise, folder: check `folderId`. If it is gone or trashed → find it, or create it.
  - Then find the file in the folder → update it, or create it.
  - `refreshed` = the new ref when `folderId` or `fileId` changed, else null. Steady state is 3 requests:
    check, initiate, PUT.
- **Result mapping:**

  | Condition | Result |
  |---|---|
  | `SocketException`, `HandshakeException`, `HttpException`, `TimeoutException`, `GoogleAuthException(offline)` | `offline` |
  | `GoogleAuthException(needsUser \| notSetUp \| unavailable)` | `unavailable` |
  | HTTP 401 | `clearToken(token)`, then retry the whole write once with a fresh silent token; a second 401 → `unavailable` |
  | HTTP 403 with `error.errors[].reason` `storageQuotaExceeded` | `storageFull` |
  | HTTP 403 `insufficientPermissions` / `appNotAuthorizedToFile` | `unavailable` |
  | HTTP 404 on a cached id | treated as "gone": the id is cleared and the item found or created again |
  | 403 rate limits, 429, 5xx, unexpected JSON, `GoogleAuthException(failed)` | `failed` |

## 5. Backup service and state (Sergio, S2)
- `lib/core/platform/file_transfer.dart`: `BackupWriteStatus` gains `offline` and `storageFull`.
  `BackupTarget.drive` now means the Drive API option (enum names are not persisted).
- `lib/core/backup/backup_state.dart`:
  - `BackupError` gains `offline` and `storageFull`. `fromJson` already maps unknown names to null.
  - Add `bool get failing => lastError != null && lastError != BackupError.offline;` and use it everywhere
    the UI decides red. One rule, not repeated per widget.
- `lib/core/backup/backup_service.dart`:
  - The constructor gains `DriveBackup? drive`.
  - `Future<Set<BackupTarget>> targets()` = `{if (drive != null && await drive.isAvailable()) drive, folder}`.
  - Route through three private helpers (`_choose`, `_write`, `_release`) by `target == drive` or
    `DriveBackup.owns(location)`. No other branching.
  - Write status `offline` → `lastError: offline`, `pending` kept. `_canAuto` is unchanged: only
    `unavailable` stops automatic backup, so `offline` keeps re-arming on change, resume and start.
  - `storageFull` behaves like `failed`.
- `lib/core/backup/backup_providers.dart`:
  - `backupServiceProvider` passes `drive: DriveBackup(auth: ref.watch(googleAuthProvider))`. On iOS
    `isAvailable` is false, so nothing changes there.
  - `backupTargetsProvider` → `ref.watch(backupServiceProvider).targets()`.

## 6. F1 SAF Drive option removed (Sergio, S2)
- `FileTransfer`: remove `backupTargets()` and the `target` parameter of `chooseBackupLocation` (always a folder
  now). Update `FakeFileTransfer`.
- `FilesChannel.kt`: remove `backupTargets`, the `target == "drive"` branch, `DRIVE_AUTHORITY`, the
  `lastDriveRef` pref and its write. **Keep** the M6 document-ref write path, so existing SAF document refs
  from F1 test installs keep backing up.
- `FilesChannel.swift`: remove `backupTargets`.
- Manifest: remove the `<queries><provider>` entry (§2).

## 7. UI and strings
UI wiring (Sergio, S3), files `features/settings/ui/backup_location_section.dart` and `backup_status.dart`:
- *Amended 2026-12-01 (owner request on 1.0.0-rc.5: make cloud backup explicit, not hidden in "Backup
  location").* No picker sheet. The Automatic backup section lists one row per destination the device
  offers: **Cloud backup** (`backupCloud`, `Icons.add_to_drive`; only with Play services, or while Drive is
  the active destination) and **Backup to a folder** (`backupFolder`; iOS shows only this one, with
  `backupLocationHintIos`). Inactive subtitles: `backupCloudConnect` / `backupTargetFolderHint`; the active
  row shows its label ("Google Drive · email › Coffee Diary" or the folder) and is followed by the
  switch, "Back up now" (status line) and Disconnect / Stop using this folder. Tapping the active row
  picks again (another account or folder). One active destination: tapping the other one first confirms
  (`backupSwitchToDrive` + `backupSwitchMessage`, or `backupSwitchToFolder` +
  `backupSwitchFromDriveMessage`; button `backupSwitch`), then `chooseLocation(target)` as before.
- `chooseLocation` catches `GoogleAuthException`:
  - `offline` → SnackBar `backupDriveOffline`.
  - `notSetUp` → `backupDriveNotSetUp`.
  - `unavailable` → `backupDriveUnavailable`.
  - `failed` → `commonSaveError`.
- `backUpNow`: when the result is `offline`, show the SnackBar `backupDriveOffline` instead of nothing.
- `backupStatusText`:
  - `offline` → `backupErrorOffline`.
  - `storageFull` → `backupErrorStorageFull`.
  - `unavailable` with `DriveBackup.owns(location)` → `backupErrorDriveAccess`.
  - Red only when `state.failing`.
- The "Stop using this folder" row for a Drive location reads `backupDisconnectDrive` with the message
  `backupDisconnectDriveMessage`. Same action (`forgetLocation`), which revokes through `release`.

Strings (Dario, D1; EN template + IT; "Coffee Diary" and "Google Drive" are never translated):

| Key | EN | IT |
|---|---|---|
| `backupCloud` (2026-12-01) | Cloud backup | Backup su cloud |
| `backupCloudConnect` (2026-12-01) | Google Drive · Connect your account | Google Drive · Collega il tuo account |
| `backupFolder` (2026-12-01) | Backup to a folder | Backup in una cartella |
| `backupSwitchToDrive` (2026-12-01) | Use Google Drive instead of the folder? | Usare Google Drive invece della cartella? |
| `backupSwitchToFolder` (2026-12-01) | Use a folder instead of Google Drive? | Usare una cartella invece di Google Drive? |
| `backupSwitchMessage` (2026-12-01) | The old backup file stays where it is. | Il vecchio file di backup resta dov’è. |
| `backupSwitchFromDriveMessage` (2026-12-01) | The backup file stays in Drive and the app’s access to your Drive is removed. | Il file di backup resta su Drive e l’accesso dell’app al tuo Drive viene rimosso. |
| `backupSwitch` (2026-12-01) | Switch | Cambia |
| `backupForget` (2026-12-01) | Stop using this folder | Smetti di usare questa cartella |
| `backupLocationHintIos` (changed) | Pick a folder, e.g. iCloud Drive or Google Drive. A Coffee Diary folder is created inside. | Scegli una cartella, ad esempio iCloud Drive o Google Drive. Al suo interno viene creata una cartella Coffee Diary. |
| `backupLocationNone`, `backupLocation`, `backupLocationChoose`, `backupTargetDrive(Hint)`, `backupTargetFolder` | removed 2026-12-01 (no sheet) | |
| `backupErrorOffline` | Waiting for internet. The backup runs when you’re online. | In attesa di internet. Il backup parte appena sei online. |
| `backupErrorDriveAccess` | Google Drive access was removed. Tap Cloud backup to reconnect. | L’accesso a Google Drive è stato rimosso. Tocca Backup su cloud per ricollegarlo. |
| `backupErrorStorageFull` | No space left at the backup location. Free some space; it will be retried. | Spazio esaurito nella posizione del backup. Libera spazio: verrà ritentato. |
| `backupDriveOffline` | No internet connection. Connect and try again. | Nessuna connessione a internet. Collegati e riprova. |
| `backupDriveNotSetUp` | Google sign-in isn’t set up for this version of the app. | L’accesso Google non è configurato per questa versione dell’app. |
| `backupDriveUnavailable` | Google Drive needs Google Play services on this phone. | Google Drive richiede i servizi Google Play su questo telefono. |
| `backupDisconnectDrive` | Disconnect Google Drive | Scollega Google Drive |
| `backupDisconnectDriveMessage` | Automatic backup stops and the app’s access to your Drive is removed. The backup file stays in Drive. | Il backup automatico si ferma e l’accesso dell’app al tuo Drive viene rimosso. Il file di backup resta su Drive. |

## 8. Tasks (order: S1 spike → S1 ∥ D1 → S2 → S3 → T1 → Rita, one round → Carlo)
- **S1 Sergio — Android platform, manifest, telemetry block (spike first).** §2, §3. Spike: §10 steps 1–4 on a
  release build before writing the Dart client. AC:
  - The §10 checks pass and their output is pasted into the PR.
  - `flutter build apk --release --split-per-abi` succeeds; the arm64 APK delta against F1 is in the PR.
    Measured +279,709 B (play-services-auth + dart:io's HTTP client), accepted by the coordinator 2026-12-01
    instead of the original < 150 KB.
  - `flutter build ios --simulator --no-codesign` succeeds.
- **D1 Dario — strings and status colour.** §7 strings EN + IT; DESIGN note "offline status is neutral, not
  red". AC: gen-l10n clean; IT complete.
- **S2 Sergio — Drive client, service, F1 cleanup.** §4, §5, §6. AC:
  - T1 tests green.
  - `HttpClient` appears only in `drive_backup.dart`.
  - No Flutter UI import in `google_auth.dart` or `drive_backup.dart`.
  - `backup_state.json` written before F2 still loads.
- **S3 Sergio — UI wiring.** §7. AC, on the emulator (Play Store image, signed in):
  - Pick Drive → consent → "Coffee Diary/coffee-diary-backup.zip" in drive.google.com.
  - Change a coffee, leave the app → the file is updated (Drive "Manage versions" shows 2).
  - Airplane mode → status "Waiting for internet", not red; back online + reopen → uploaded.
  - Trash the folder in Drive, then "Back up now" → recreated.
  - Disconnect → the app disappears from myaccount.google.com/connections.
- **T1 Tommaso — tests (§9).** About 14 tests. Run `flutter test test/core/backup test/core/platform
  test/features/settings` while working; the full suite runs once before review.
- **Rita** — one round. Focus: no token or secret persisted or logged; offline never stops automatic backup;
  401 retry bounded to one; no network call outside `drive_backup.dart`; the NSC gate; the revoke path.
- **Carlo** — CHANGELOG `F2`, ROADMAP row, memory hygiene.

## 9. Tests (Tommaso, lean: ≈ 14)
`test/core/backup/drive_backup_test.dart` uses a fake Drive on `HttpServer.bind(InternetAddress.loopbackIPv4,
0)` that scripts responses and records requests, plus `FakeGoogleAuth`. Use plain `test()` and **never**
`TestWidgetsFlutterBinding.ensureInitialized()`: its `HttpOverrides` answers every request with 400. Inject
`apiBase`/`uploadBase` as `http://127.0.0.1:<port>/…`.
1. `choose` with no folder → creates it; the label holds the email; the ref has the folder id.
2. `choose` with an existing app folder → reused, no create request.
3. First `write` → resumable create with the folder as parent; the PUT body equals the file bytes;
   `refreshed` has the file id.
4. Steady `write` → exactly check + PATCH + PUT; no search.
5. File trashed (or 404) → found or created again; `refreshed` changes.
6. 401 → `clearToken` and one retry → ok. 401 twice → `unavailable`, with no third attempt.
7. Auth `needsUser` → `unavailable`; auth `offline` and a closed server socket → `offline`.
8. 403 `storageQuotaExceeded` → `storageFull`; 500 → `failed`.

`test/core/backup/backup_service_test.dart` (extend):

9. A Drive location writes through `DriveBackup`; a folder location writes through `FileTransfer`.
10. `offline` → `lastError: offline`, `pending` stays true, `auto` stays on; the next change re-arms and
    succeeds.
11. `targets()` = `{drive, folder}` when auth is available, else `{folder}`.

`test/features/settings/backup_status_test.dart` (extend):

12. Offline text and `failing == false`; a Drive `unavailable` → `backupErrorDriveAccess`.

`test/core/network_guard_test.dart`:

13. Every `.dart` under `lib/` except `core/backup/drive_backup.dart` contains no `HttpClient(`,
    `package:http/`, `Socket.connect` or `WebSocket`.

`test/core/platform/google_auth_test.dart`:

14. Mock channel: the codes in §3.1 map to `GoogleAuthFailure`; `MissingPluginException` → `isAvailable`
    false.

TESTING.md: `FakeGoogleAuth` (scripted tokens and failures, records `clearToken`/`revoke`); the fake Drive
server helper lives in `test/helpers/fake_drive_server.dart`.

## 10. Spike and telemetry verification (S1; paste the outputs into the PR)
Use the Android emulator with a **Google Play** system image (API 35+) and a Google account that is a test
user. Build `flutter build apk --release --split-per-abi` on the Mac whose debug SHA-1 is registered (§1.6).
Set `A=dev.speed224.coffeediary` and `APK=build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`
(x86_64 APK for an x86 emulator).
1. Permissions: `aapt2 dump permissions $APK` shows exactly `POST_NOTIFICATIONS`, `VIBRATE`, `INTERNET`,
   `ACCESS_NETWORK_STATE` and `$A.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`.
2. NSC wiring (gate 1b):
   - `aapt2 dump xmltree --file AndroidManifest.xml $APK | grep networkSecurityConfig` shows the attribute.
   - `aapt2 dump resources $APK | grep -A1 'xml/network_security_config'` gives the file path, then
     `aapt2 dump xmltree --file <path> $APK` shows `googleapis.com`, `includeSubdomains=true` and the zero
     pin.
3. Telemetry blocked:
   - Enable the logs: `adb shell setprop log.tag.TRuntime.CctTransportBackend VERBOSE`, `adb shell setprop
     log.tag.TRuntime.Uploader VERBOSE`.
   - Install, then read two bag labels (OCR).
   - Find the job: `adb shell dumpsys jobscheduler $A | grep -A3 JobInfoSchedulerService` (job id); run it with
     `adb shell cmd jobscheduler run -f $A <id>`.
   - Expected: `adb logcat -d | grep -E 'TRuntime|Pin verification|SSLPeerUnverified'` shows a failed send
     (pin failure or transient error) and **no** successful upload.
   - Repeat after 2 minutes.
4. **The pin must not break Drive (hard requirement, GD5).** Same install, with the broad
   `*.googleapis.com` pin in place. Prove both:
   - (a) **Play services authorization works:** Settings → Backup location → Google Drive → account chooser
     and consent appear, and a token comes back. Also a silent re-authorization: force-stop the app, reopen
     it, "Back up now" succeeds without UI.
   - (b) **The Drive REST calls from Dart's `HttpClient` work:** the "Coffee Diary" folder and
     `coffee-diary-backup.zip` appear in drive.google.com. A second "Back up now" adds a version. `adb logcat`
     shows no `Pin verification failed` / `SSLPeerUnverified` / `HandshakeException` attributed to our
     Drive calls.
   - If (a) or (b) fails with a TLS, pin or handshake error, **the narrower fallback is the plan**: pin only
     `firebaselogging.googleapis.com` and `firebaselogging-pa.googleapis.com` (`includeSubdomains="false"`,
     two `<domain>` entries in the same `<domain-config>`). Adjust gate 1b to check those two hosts, repeat
     steps 2–4, and record the outcome in this spec (GD5) and as a dated note in ADR-0037. Merging with
     Drive broken by the pin is not allowed.
5. Wrong-SHA check (once): install a CI-built or otherwise differently signed APK → picking Drive shows
   `backupDriveNotSetUp`, with no crash.

## 11. Definition of done and owner verification
- CI green; `flutter analyze` 0; `dart format` clean. No new pub package; one Gradle line.
- §10 outputs in the PR. The arm64 APK delta is +279,709 B or less (accepted by the
  coordinator 2026-12-01; originally < 150 KB). Export and round-trip tests are unchanged
  (nothing new exported).
- Doc updates (§12) applied on the branch.
- Coordinator device check: the S3 ACs on the emulator, plus on the iOS simulator: the folder picker opens
  and "Coffee Diary" is created inside the picked folder ("On My iPhone").
- **iOS + Google Drive is unverified on a real device** (owner answer Q3: no iPhone). The simulator cannot run
  the Google Drive app, so "Drive in the Files picker" stays a known unverified item in the M11 §9 list and
  in the release notes until someone tests it on an iPhone.
- **Owner verification (A142):**
  1. Google Drive → choose account → allow → "Coffee Diary" appears in Drive with the backup.
  2. Change something, leave the app, and check that Drive shows a new version a moment later.
  3. Airplane mode, change something: the status says "Waiting for internet". Turn it off and reopen the
     app: the backup goes through.
  4. Delete the "Coffee Diary" folder in Drive, then "Back up now": it is back.
  5. Disconnect Google Drive: the file stays in Drive, and the app is gone from your Google account's
     third-party access list.
  6. Decisions GD1–GD13 (Q1–Q3 already answered, §13).

## 12. Doc updates to apply (on the F2 branch)
- **ARCHITECTURE.md**:
  - New stack row "Google Drive backup (Android, optional, online): own channel `coffee_diary/google_auth`
    (`play-services-auth` AuthorizationClient, `drive.file`) + Drive REST v3 on `dart:io` (ADR-0037)".
  - OCR row: "Release manifest has no `INTERNET`" → "telemetry blocked by network_security_config pins
    (ADR-0037)".
  - Layout: `core/platform/google_auth.dart` and `core/backup/drive_backup.dart`.
  - Device-local rule: the Drive ref.
  - Export-format paragraph: Android Drive = "Coffee Diary" folder created by the app.
  - **Offline policy rewritten:** "Nothing requires network. One optional online feature, the Google Drive
    backup (ADR-0037): network only when the user picks it and for its uploads; no token stored; only
    `drive_backup.dart` opens connections (guard test). The release build has `INTERNET` for it alone; ML Kit
    telemetry is blocked by a Network Security Config pin (gate 1b)."
- **ADR status lines:**
  - 0036: "Android Drive option superseded by ADR-0037 (F2)".
  - 0023: "No-`INTERNET` mechanism superseded by ADR-0037".
  - 0033: "§1 `INTERNET` rule amended by ADR-0037 (gate 1b)".
  - 0021: "No-account principle superseded for the Drive option by ADR-0037".
- **m11-release.md** (if M11 is not merged yet; otherwise the files themselves):
  - S3 `check_android.sh` gains check 1b.
  - S4 `android_permissions.txt` gains `INTERNET` with the ADR-0037 reason, and the `ACCESS_NETWORK_STATE`
    reason becomes "uploads blocked by network_security_config pins (ADR-0037)".
  - The negative gate test becomes "removing `android:networkSecurityConfig` fails the gate".
  - The offline-policy line at §12 changes.
  - The §6 privacy text and the store data-safety answers no longer say "`INTERNET` absent". New wording:
    "the only network use is the optional Google Drive backup that the user turns on; it sends the backup file
    to the user's own Drive and nothing to us".
  - §9 gets the owner-verification items above.
  - Release setup gets "add an Android OAuth client for the release SHA-1 (f2 §1.7)".
- **PRODUCT.md** (owner approval):
  - E10/OF13 → "Android: Google Drive (Google account, needs internet; app folder 'Coffee Diary') or a folder;
    iOS: a folder (iCloud Drive or Google Drive in Files)".
  - O16 → "Diagnostics of the OCR library are blocked in the app (ADR-0037)".
  - GD1–GD13 (GD4, GD12, GD13 are owner answers; the rest pending owner verification).
- **CONVENTIONS.md** (Rita): "Network: only `core/backup/drive_backup.dart` opens connections (guard test). A
  new online feature needs an ADR, must be opt-in, and must work as 'pending' offline."
- **TESTING.md** (Tommaso): `FakeGoogleAuth`, the fake Drive server, no test binding in Drive tests.
- **DESIGN.md** (Dario): offline backup status is neutral; Drive sheet subtitle.
- **f1-owner-feedback.md** §4.9 and **m6-export.md** backup location: one-line "Drive option changed in F2
  (ADR-0037)".

## 13. Owner answers (2026-12-01)
- **Q1 → In production.** The consent screen is published "In production" (§1 step 10), so there is no 7-day
  grant expiry. `drive.file` is non-sensitive, so it needs no verification. (GD13)
- **Q2 → Mobile data too.** Uploads use any network; there is no Wi-Fi-only option. (GD12)
- **Q3 → Minimum for now on iOS.** Only the Files picker flow: no Google sign-in in the iOS app. It is
  verified on the simulator only and is **unverified on a real device** (the owner has no iPhone). (GD4)
