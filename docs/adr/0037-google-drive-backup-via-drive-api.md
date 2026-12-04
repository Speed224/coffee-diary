# ADR-0037: Google Drive backup through the Drive API (optional online add-on, Android)

- Status: Accepted · 2026-12-01 (to be implemented in F2, spec `docs/specs/f2-drive-backup.md`)
  "Only `drive_backup.dart` opens connections" and "Drive is the only online feature" are **superseded by
  ADR-0043** (optional online dataset sync, R8). The telemetry pin stays; gate 1b gains the base-config checks.
  **Partly superseded by ADR-0053** (R16, 2026-12-04): the write path never overwrites a same-named backup file
  it did not know ("find it, or create it"), and Drive gains read/copy calls for restore.
- Supersedes:
  - ADR-0036, **Android "Google Drive" option** only (single SAF document, "tap New folder yourself"). The
    folder option, the iOS flow and `backupFolderName` stay.
  - ADR-0023, **mechanism** of "No network for diagnostics" (removing `INTERNET`). The goal stays: ML Kit
    diagnostics never leave the app. The new mechanism is below.
  - ADR-0033 §1, the rule "`INTERNET` fails the gate and no allowlist entry can permit it". The gate now
    allows `INTERNET` only together with the telemetry block (below).
  - ADR-0021/ADR-0006, the principle "no account, no API, no OAuth" **for the Drive option only**. Every other
    location still uses only the OS file pickers.

## Context
Owner decision 2026-12-01: "Per drive è scontato serva internet, è una di quelle funzioni extra". A Google
Drive backup that uses the network is an **optional online add-on** (golden rule 1: nothing may *require*
internet). The owner's complaint about F1 (ADR-0036): with the Drive option the app cannot create the
"Coffee Diary" folder. Drive's SAF provider grants single documents only. No folder can be created
through it (ADR-0036 facts). He wants the app to create or reuse the folder and write the backup there.

Constraints:
- Golden rule 3 (lightweight): every dependency needs a reason. Golden rule 9 and the org rule: no secrets in git.
- O16 (owner): the OCR library's diagnostics must never be sent. Today this holds because the release
  manifest has no `INTERNET`. A Drive upload from the app process needs `INTERNET` back. ML Kit's
  `datatransport` (Firelog, `firebaselogging*.googleapis.com`, every ~15 min) would then be able to upload.
- The data stays on the phone. The backup is one rolling ZIP (ADR-0021). Nothing new goes into the export.

## Options — authorization and API
- **A. `google_sign_in` 7.x + `googleapis` (+ `extension_google_sign_in_as_googleapis_auth`, `googleapis_auth`,
  `http`).** Five pub packages, one of them a huge generated package. The plugin is federated, so the iOS
  GoogleSignIn SDK (AppAuth, GTMAppAuth, GTMSessionFetcher) is linked even when iOS does not use it. Android
  also brings Credential Manager (`androidx.credentials`, `googleid`) for sign-in, which we do not need.
  Rejected (rule 3).
- **B. `google_sign_in` 7.x + `http` + hand-written REST.** Same plugin weight and iOS linkage as A. Rejected.
- **C. Our own channel `coffee_diary/google_auth` on `play-services-auth` `AuthorizationClient` + four REST
  calls on `dart:io` `HttpClient`. (chosen)** Same pattern as ADR-0014/0017/0019/0022/0023/0034.
  `AuthorizationClient` is Google's recommended Android API for scope authorization, separate from sign-in.
  It needs **no client ID in the app**: Google matches the call by package name + signing-certificate SHA-1
  against an Android OAuth client in the owner's Cloud project. Google Play services caches and refreshes the
  token. The app stores **no token and no refresh token**: a silent `authorize()` returns a fresh 1-hour
  access token while the grant lasts. `revokeAccess` and `clearToken` cover disconnect and stale tokens.
  - One Gradle line: `com.google.android.gms:play-services-auth:22.0.0`. Its play-services-base, -basement
    and -tasks are already in the app through ML Kit.
  - **Measured** (empty Flutter 3.50.1 app + bundled ML Kit 16.0.1, arm64 split release APK, R8, an
    `authorize()` call reachable): 28,053,719 → 28,119,976 B (**+66,257 B**). No new permission. It merges
    `SignInHubActivity` (not exported), `RevocationBoundService` (exported, guarded by a Play-services-only
    permission) and `GoogleApiActivity` (not exported).
  - No pub package. Dart's `HttpClient` is in the SDK, and `http` would add nothing we need.

**Scope:** only `https://www.googleapis.com/auth/drive.file`. It is non-sensitive and recommended by Google.
It covers only files and folders the app created. With it, `about.get` returns the account email for the
label. Consequence: the app cannot see a "Coffee Diary" folder the user made by hand (for example during the
F1 test). It creates its own folder, which has the same name.

## Options — iOS
- **A. Google sign-in on iOS** through the GoogleSignIn SDK or our own `ASWebAuthenticationSession` + PKCE.
  Needs an iOS OAuth client, its client ID in `Info.plist` plus the reversed-ID URL scheme, and on iOS a
  refresh token we would have to keep in the Keychain.
- **B. Keep the iOS Files flow (ADR-0036). (chosen)** The user picks a folder in the document picker,
  including the Google Drive app's File Provider. The app creates or reuses "Coffee Diary" inside it with
  `FileManager.createDirectory` under security scope (already in F1). File Provider locations, unlike
  Android's Drive SAF provider, are real folders: picking and creating directories is the normal Files
  behaviour. Zero new code, zero config, no account in the app. The Drive app uploads. Owner answer Q3
  (2026-12-01): the minimum for now, Files picker only. **Verified on the simulator only; unverified on a
  real device:** the owner has no iPhone, and the simulator cannot run the Google Drive app. Whether Drive
  is listed in the picker and accepts the "Coffee Diary" folder stays a known unverified item. If it fails
  on a device, a later ADR adds A with our own PKCE flow (no SDK).

## Decision — telemetry once `INTERNET` exists
- **Block it in the app process with a Network Security Config pin that matches no certificate.** The new
  `android/app/src/main/res/xml/network_security_config.xml` has one `<domain-config>`:
  `googleapis.com` with `includeSubdomains="true"` and a `<pin-set>` holding one SHA-256 pin of 32 zero
  bytes. `<application android:networkSecurityConfig="@xml/network_security_config">`.
  - Firelog's CCT backend uploads through `HttpURLConnection`, which enforces the config. Every connection to
    `firebaselogging.googleapis.com`, `firebaselogging-pa.googleapis.com` and any other `*.googleapis.com`
    endpoint a Java library in our process might use fails the TLS handshake (`SSLPeerUnverifiedException`).
    The CCT backend treats that as a transient error: events stay queued, are retried with backoff and
    expire locally. **That is the failure mode M7 shipped with** (then the socket was refused).
  - **Hard requirement: the pin must NOT break the Drive REST calls or the Play services authorization.**
    Expected: Dart's `HttpClient` (BoringSSL, Flutter engine) does not read Network Security Config pins, so
    the Drive calls to `www.googleapis.com` work. Authorization runs inside Google Play services (IPC), which
    has its own process, network and config. The F2 spike (spec §10 step 4) must prove both on a release
    build: interactive and silent authorization, and folder/file create and update.
  - Honest limit: a DNS lookup and a TLS handshake start before the pin check fails. No HTTP request and no
    event payload is ever sent.
  - **Fallback, which becomes the plan if either proof fails:** pin only `firebaselogging.googleapis.com`
    and `firebaselogging-pa.googleapis.com` (`includeSubdomains="false"`); gate 1b checks those two hosts.
    Record the outcome as a dated note here and in the spec. Never ship with Drive broken by the pin.
- **Rejected: removing datatransport's `TransportBackendDiscovery` with `tools:node="remove"`.** The
  backend registry returns no "cct" backend. In current transport-runtime the uploader then answers
  `fatalError` with an empty `sentEvents` list inside a `while (hasPendingEvents)` loop, which can spin.
  Older versions deleted the batch. The result depends on the library version, so this is a CPU/battery risk.
  **Rejected: removing the scheduler components.** M7 decision: possible crashes inside closed ML Kit code.
  **No ML Kit opt-out API exists** (data-disclosure page, retrieved 2026-12-01). Reflection hacks are fragile.
- Out of scope, unchanged since M7: diagnostics ML Kit might hand to Google Play services over IPC
  (`TelemetryLogging`). Play services sends those with its own permission. Our `INTERNET` permission never
  controlled them.

## Decision — release gate (amends ADR-0033 §1)
- `tool/release/android_permissions.txt` lists `android.permission.INTERNET  # optional Google Drive backup
  (ADR-0037); ML Kit telemetry blocked by network_security_config pins`.
- New check **1b** in `check_android.sh`. On every release APK:
  - `aapt2 dump xmltree --file AndroidManifest.xml` must show `android:networkSecurityConfig` on
    `<application>`.
  - The referenced XML must contain the domain `googleapis.com` with `includeSubdomains` true and the pin
    `AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=`. Resolve the file path with `aapt2 dump resources`,
    because resource shrinking may rename paths.
  - `INTERNET` without this block fails the gate.
- The ACCESS_NETWORK_STATE reason (ADR-0033 note) becomes: "ML Kit datatransport scheduler; uploads blocked
  by network_security_config pins (ADR-0037)".

## Decision — app behaviour
- **Android "Backup location" sheet:**
  - **Google Drive** (subtitle: "Google account · needs internet …"). Shown when Google Play services is
    available. It replaces the F1 SAF Drive entry.
  - **Folder on this phone or another app** (unchanged).
- **Network is used only** for: the account choice and consent when the user picks Drive, each backup while
  the location is Drive, and the revoke on disconnect. No other feature touches the network. Only
  `lib/core/backup/drive_backup.dart` may create an `HttpClient` (guard test). **No global "online features"
  switch:** Drive is the only online feature, it is opt-in by choosing it, and it is opt-out by choosing
  another location or "Disconnect Google Drive". A switch would duplicate the location choice.
- **Folder and file:**
  - Find the "Coffee Diary" folder that this app created: `name`, folder `mimeType`, `trashed = false`,
    oldest first. If there is none, create it in My Drive.
  - Then find `coffee-diary-backup.zip` in it, or create it. Later backups **update the same file** with a
    resumable upload, so Drive keeps older revisions for its usual period.
  - Folder and file ids are cached in the location ref. If one of them was deleted or trashed (404, or
    `trashed: true`), it is created again, so backups do not pause.
- **Offline and errors:**
  - Offline → new `BackupError.offline`. Not shown in red, `pending` stays, automatic backup stays on, and
    the next trigger (change, app hidden, resume, start) tries again. No connectivity listener.
  - 401 → clear the token, then retry once.
  - Grant gone or consent needed in the background → `unavailable`, with the copy "Google Drive access was
    removed — choose Google Drive again".
  - `storageQuotaExceeded` → new `BackupError.storageFull`.
  - 429, 5xx → `failed`, retried on the next trigger.
  - Picking Drive while offline → SnackBar, nothing changes.
  - An OAuth client missing or a wrong SHA-1 (`DEVELOPER_ERROR`) → SnackBar "Google sign-in isn't set up for
    this version of the app".
- **Persisted state:** nothing new in the DB or in the export. The location ref
  (`gdrive:<email>?folder=<id>&file=<id>`) and its label live in `backup_state.json`. That is device-local
  and is the ADR-0021 exception to golden rule 4. No token is stored anywhere by the app.
- Existing SAF Drive document refs (F1 test installs) keep backing up through the M6 document path. They are
  no longer offered as a new choice.

## Owner configuration and secrets
- Owner setup: a Google Cloud project with the Drive API enabled; a Google Auth Platform consent screen
  (External, Testing, the owner as test user, scope `drive.file`, **no logo**); one Android OAuth client per
  signing certificate (package `dev.speed224.coffeediary` + SHA-1). Step-by-step in the spec §1.
- **Nothing secret exists and nothing goes into the app or the repo.** Android clients have no client secret,
  and `AuthorizationClient` takes no client ID. Project ID, client IDs and SHA-1s are non-secret
  identifiers, recorded in 1Password ("Coffee Diary — Google Cloud") for reference only. Do not create a
  Web client or download `client_secret*.json`. If one is ever needed, it lives only in 1Password and is
  referenced through an untracked `.env` (already git-ignored).
- **Publishing status: In production** (owner answer Q1, 2026-12-01). In "Testing", grants for scopes
  other than name, email or profile expire after **7 days**, and backups would pause weekly. `drive.file` is
  non-sensitive and no logo is uploaded, so no verification is needed. "Testing" is used only during the
  first setup.
- **Network use:** uploads run on any network, mobile data included; there is no Wi-Fi-only option (owner
  answer Q2, 2026-12-01).

## Consequences
- Size: Android arm64 grows **+279,709 B** (measured F2: dex +78 KB for play-services-auth, `libapp.so`
  +192 KB for dart:io's HTTP client, previously tree-shaken), **accepted by the coordinator 2026-12-01**.
  iOS does not change.
- Account: the silent call asks for the account Play services authorized (`toGoogleSignInAccount()`), not
  Drive's `about` email (fallback only). Switching accounts: Disconnect first, then choose Google Drive again
  (Play services may otherwise reuse the granted account).
- The release app has `INTERNET` again. O16 now rests on the pin block plus gate 1b, not on the missing
  permission. PRODUCT O16 changes wording (owner approval).
- A Google Cloud project becomes part of the release setup. Every new signing key (release, Play App
  Signing) needs its Android client, or Drive sign-in fails on that build. APKs built by CI with a runner's
  own debug key cannot use Drive until M11 release signing.
- The user's own hand-made "Coffee Diary" folder is invisible to `drive.file`, so a second folder with the
  same name appears.
- Phones without Google Play services do not see the Drive option. The folder option remains.

## Notes
- 2026-12-01 (F2 spike, release arm64 APK, AVD API 36 google_apis): the broad `*.googleapis.com` pin is kept;
  no fallback needed.
  - Java `HttpURLConnection` to `firebaselogging(-pa).googleapis.com` and `www.googleapis.com` →
    `SSLHandshakeException: Pin verification failed`; an unpinned control host answered 204.
  - ML Kit's real upload job (after OCR): `CctTransportBackend: Making request to firebaselogging…` →
    `Couldn't encode request, returning with 400` + `Pin verification failed`, twice (2 min apart). Correction
    to the text above: CCT maps the failure to **400 (invalid payload)**, so the batch is **dropped locally**,
    not retried; no spin, nothing sent.
  - Dart `HttpClient` to `www.googleapis.com` (same process, pin in place) → HTTP 401 / 405: TLS unaffected.
  - Play services: `isAvailable` true; silent `authorize` → resolution (`needsUser`); interactive opened the
    GMS sign-in activity; Back → null. Real consent/token/upload needs the owner's OAuth client (device test).
- 2026-12-01 (F2 size): arm64 release 35,859,735 → 36,139,444 B (**+279,709 B**, over the spec's 150 KB):
  `classes.dex` +78 KB (play-services-auth, close to the measured 66 KB) and `libapp.so` +192 KB. Before F2
  nothing used `HttpClient`, so tree-shaking dropped dart:io's HTTP stack (0 → 41 `_Http*`/`HttpHeaders`
  symbols). Inherent to option C; still lighter than A/B.
- 2026-12-01 (F2): `REQUEST_AUTHORIZE` is **4741** (4731 belongs to PhotosChannel).

## Sources (retrieved 2026-12-01)
- Android Developers, *Authorize access to Google user data* (AuthorizationClient, `play-services-auth:22.0.0`,
  Android client = package + SHA-1, `revokeAccess`, `clearToken`, 1 h tokens):
  https://developer.android.com/identity/authorization
- Google Drive API, `about.get` scopes (includes `drive.file`):
  https://developers.google.com/workspace/drive/api/reference/rest/v3/about/get
- Google Drive API, *Choose Drive API scopes* (`drive.file` non-sensitive, recommended):
  https://developers.google.com/workspace/drive/api/guides/api-specific-auth
- Google Identity, *Using OAuth 2.0* (7-day refresh-token expiry in Testing):
  https://developers.google.com/identity/protocols/oauth2
- ML Kit Android data disclosure (no opt-out documented): https://developers.google.com/ml-kit/android-data-disclosure
- firebase-android-sdk `transport-runtime` `Uploader.java` / `MetadataBackendRegistry.java` (main branch):
  https://github.com/firebase/firebase-android-sdk/tree/main/transport/transport-runtime
