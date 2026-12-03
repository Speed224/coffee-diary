# Releasing Coffee Diary

Owner guide. Versioning and gates: [ADR-0032](adr/) and [ADR-0033](adr/); the full procedure is
[docs/specs/m11-release.md](specs/m11-release.md) §7 and §9. Release names: `1.0.0-rc.N` for tests,
`1.0.0` for the first final version. Tags are never moved or reused.

## 1. One-time setup: release keystore (O1)

Do this once. Losing the key means installed apps can never be updated in place.

1. Create a strong password in 1Password. On the Mac, in a folder outside the repo (a `.jks` must never be
   inside the working tree):
   ```bash
   keytool -genkeypair -v -storetype PKCS12 -keystore coffee-diary-release.jks \
     -alias coffee-diary -keyalg RSA -keysize 4096 -validity 36500 \
     -dname "CN=Coffee Diary"
   ```
   Do not put a name, city or e-mail in `-dname`: the certificate is public inside every APK.
2. In 1Password create:
   - a Document item **"Coffee Diary - Android keystore"** with the `.jks` file;
   - a Login item **"Coffee Diary - Android release key"** with the password, the alias `coffee-diary`
     and the SHA-1 and SHA-256 fingerprints:
     ```bash
     keytool -list -v -keystore coffee-diary-release.jks | grep -E 'SHA1|SHA256'
     ```
     Copy only the hex after `SHA256:` (colon-separated) for the GitHub variable in §2.
3. Register the SHA-1 in Google Cloud for Google Drive (O2): Clients → Create client → Android, package
   `dev.speed224.coffeediary`. Store the SHA-1 in the "Coffee Diary - Google Cloud" 1Password item.
4. Delete the local `.jks` file. Keep the 1Password copy as the source of truth.

## 2. GitHub secrets and variables

The values live in 1Password and never in git, chat or files. Pipes move them from `op` to `gh`, so they
stay out of shell history. Run the commands from the repo folder, with `op` and `gh` signed in.

| Kind | Name (exact) | Value |
|---|---|---|
| secret | `ANDROID_KEYSTORE_BASE64` | the `.jks` file, base64, on one line |
| secret | `ANDROID_KEYSTORE_PASSWORD` | the keystore password |
| secret | `ANDROID_KEY_PASSWORD` | the key password (same as the keystore password: PKCS12 has one) |
| secret | `ANDROID_KEY_ALIAS` | `coffee-diary` |
| variable | `ANDROID_CERT_SHA256` | the public SHA-256 fingerprint, colon-separated hex |

The four secrets live in the protected GitHub **environment `release`** (not at repository level): only signed builds
enter it (`android-build.yml`), and only `main` and `v*` tags may deploy to it, so a workflow run from any
other branch never sees the signing key.

Step by step:

0. Create the environment once: repo Settings → Environments → New environment `release` →
   Deployment branches and tags → "Selected branches and tags" → add branch `main` and tag pattern `v*`.
1. Keystore (one line, so `base64 --decode` in `android-build.yml` reads it back):
   ```bash
   op document get "Coffee Diary - Android keystore" | base64 | tr -d '\n' | gh secret set ANDROID_KEYSTORE_BASE64 --env release
   ```
2. Passwords and alias:
   ```bash
   op read "op://<vault>/Coffee Diary - Android release key/password" | gh secret set ANDROID_KEYSTORE_PASSWORD --env release
   op read "op://<vault>/Coffee Diary - Android release key/password" | gh secret set ANDROID_KEY_PASSWORD --env release
   gh secret set ANDROID_KEY_ALIAS --env release --body coffee-diary
   ```
3. Fingerprint variable (public, not a secret; the hex from §1 step 2). It is a **repository** variable,
   because the `publish` job (outside the environment) also prints it in the release notes:
   ```bash
   gh variable set ANDROID_CERT_SHA256 --body "<SHA-256 fingerprint, colon-separated hex>"
   ```
4. Check the names: `gh secret list --env release` and `gh variable list` (secret values are never
   shown).

Web UI alternative: repo Settings → Environments → `release` → Environment secrets / Environment variables.
Paste each value from 1Password.

Local signed builds read four environment variables (`android/app/build.gradle.kts`):
`CD_KEYSTORE_PATH`, `CD_KEYSTORE_PASSWORD`, `CD_KEY_ALIAS`, `CD_KEY_PASSWORD`. Without `CD_KEYSTORE_PATH`
the build uses the debug key. Keep the `.jks` outside the repo and delete it after use:

```bash
op document get "Coffee Diary - Android keystore" --out-file "$HOME/secure/coffee-diary-release.jks"
```

Put the four names in an untracked `.env.release` (copy of `.env.example`, git-ignored by `.env.*`). The
two passwords are `op://` references (item names use a plain hyphen: `op://` accepts only letters, digits, `-`, `_`, `.` and spaces), the alias is a plain value and `CD_KEYSTORE_PATH` is a plain absolute path, because
`op run` cannot turn a document into a path. Then build:

```bash
op run --env-file=.env.release -- flutter build apk --release --split-per-abi
```

Never commit `.env.release` or the `.jks`.

## 3. Pre-release checklist

1. All milestone PRs are merged into `main` (for `1.0.0-rc.1`: M11 and F2). CI and `android.yml` are green.
2. Release PR `chore(release): <name>`: bump `pubspec.yaml` `version` and `lib/core/export/app_version.dart`;
   move the `[Unreleased]` entries in `CHANGELOG.md` to `## [<name>] - <YYYY-MM-DD>`; add
   `fastlane/metadata/android/{en-US,it-IT}/changelogs/<B>.txt`. Run `tool/release/check_version.sh`.
   Squash-merge after review.
3. Optional dry run: Actions → Release → Run workflow. It builds and signs but publishes nothing.

## 4. Tag and publish

With your OK, from an up-to-date `main`:

```bash
git tag -a v<name> -m "Coffee Diary <name>" <merge-commit>
git push origin v<name>
```

Example: `git tag -a v1.0.0-rc.1 -m "Coffee Diary 1.0.0-rc.1" <merge-commit>`.

`release.yml` then builds the signed APKs (and the iOS build), writes `SHA256SUMS.txt` and creates the
GitHub Release. The release notes contain the CHANGELOG section, the install steps and the demo data
file `demo-data-coffee-diary.zip`.

If a release fails: fix it in a new PR and tag the next build number. Do not move the old tag.

## 5. Test the release (rc and final)

1. Download the `arm64-v8a` APK from the release page (most phones). Use `armeabi-v7a` only for old 32-bit
   phones and `x86_64` for emulators or Chromebooks.
2. Check it: `sha256sum -c SHA256SUMS.txt`.
3. Install it over the previous build on a test phone (data is kept). Open every tab.
4. Run the checklist in [docs/specs/m11-release.md](specs/m11-release.md) §9.
5. iOS: run the §9 iOS block on the simulator. Real-iPhone-only items go into the release notes as
   "unverified on a real iPhone".
6. Fixes go out as `rc.2`, `rc.3`, and so on. Your OK publishes `1.0.0`.

## 6. Store and privacy page (owner actions, not blocking `rc.1`)

- Choose a public contact address (an alias is suggested) and put it in `docs/store/privacy-policy.html`
  and in the store forms.
- Publish `docs/store/privacy-policy.html` at `https://speed224.dev/coffee-diary/privacy`.
- Play and App Store texts live in `fastlane/metadata/`. Re-check the Data safety and privacy answers in
  [docs/specs/m11-release.md](specs/m11-release.md) §6.3 before each submission.
- Google Play step by step (in Italian, every Console answer): [docs/store/PLAY_CONSOLE.md](store/PLAY_CONSOLE.md).

## 7. If the repository goes public

- Done (2026-12-02): `tool/release/release_notes.sh` no longer says the repository is private; it links the phone
  APK directly (`https://github.com/Speed224/coffee-diary/releases/download/v<name>/phone-coffee-diary-<name>-arm64-v8a.apk`,
  same file name as before).
- Done (2026-12-02): `docs/**` and `docs/agents/*` reviewed for personal or internal data (emails, real names,
  private paths, vault ids, account details): none found; only placeholders (`op://<vault>`, `/Users/<you>`) and
  the app's public contact address remain.
- Run a secret scan of the whole history and review `docs/agents/*` before switching (M11 Q1).

## 8. Store screenshots

Phone screenshots for Play (`fastlane/metadata/android/{en-US,it-IT}/images/phoneScreenshots/1..8.png`,
1080×2400): Diary, brew detail (timeline and pour grams), brew form with the timer running, Stock, Stats
(dark theme), Origins map, Waters, share card. Rerun them when these screens change:

```bash
tool/store/capture_screenshots.sh
```

- Emulator only: it uses a running emulator, else boots the AVD `coffee_pixel` (override with `AVD=<name>`)
  headless and shuts it down at the end. It never talks to a physical phone.
- It builds the large demo backup (`DEMO_PROFILE=large`, `test/tool/demo_data_test.dart`), runs
  `tool/store/screenshots.dart` with `flutter drive` (the real app on an in-memory database, the backup
  imported like a user would, no debug banner) and takes each image with `adb screencap` while the status bar
  is in demo mode (9:30, full battery and Wi-Fi, no notifications).
- Store polish lives only in the script: plain region names for the demo coffees, generic water names
  ("Water A", "Acqua A": the synced waters are real brands), one V60 with pour grams as the newest brew.
- The app and the script talk over logcat (`CD_STORE …` lines) and flag files written with `run-as`; logs go
  to `build/store/`. Look at a few images before committing them.
