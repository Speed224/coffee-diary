# ADR-0032: Releases — tag-driven GitHub Actions, env-var signing from 1Password, GitHub Releases first

- Status: Accepted · 2026-11-30 (to be implemented in M11). Distribution channels and license stay owner questions
  (M11 spec §0.2); this ADR fixes the mechanics so any choice works.

## Context
PRODUCT: Android via Google Play and/or APK on GitHub Releases; iOS TBD. Constraints:
- Org rule and golden rule 9: no secret in git; secrets live in 1Password, code reads env vars or an
  untracked `.env`.
- The repo is private on GitHub Free: **environment secrets and deployment protection rules are not
  available** for private repos on Free (GitHub docs, 2026-11), so CI secrets are repository secrets.
- New personal Play accounts must run a closed test with ≥ 12 testers for 14 days before production
  (Play Console help, 2026-11). Android developer verification (sideloaded apps included) is enforced in four
  countries since 2026-09-30 and **globally in 2027**: APKs from GitHub then need a registered package +
  signing key (free "limited distribution" accounts cover up to 20 devices).
- ADR-0023: no universal APK (ML Kit makes it ~75 MB); split APKs per ABI or the AAB.
- Flutter adds `1000 × ABI` to split-APK version codes unless `force-version-code-ignoring-abi=true`
  (verified in the Flutter 3.50.1 Gradle plugin).

## Decision
1. **Versioning.** `pubspec.yaml` `version: X.Y.Z[-rc.N]+B` (SemVer). `B` (build number) = Android
   `versionCode` and iOS `CFBundleVersion`; +1 for **every** tagged build, never reused. Split APKs are built
   with `--android-project-arg=force-version-code-ignoring-abi=true`, so every APK and the AAB of a release
   share `B` and a GitHub install can later be updated by Play (same signing key, see 4) and vice versa.
   `1.0.0` = the first final version signed off by the owner; release candidates are `1.0.0-rc.N`. M6's
   `appVersion` constant equals the version name. Tag `vX.Y.Z[-rc.N]` on `main`; tags are never moved.
2. **Workflows** (`.github/workflows/`):
   - `ci.yml` (existing) also gets `on: workflow_call` so the release reuses the same checks.
   - `android-build.yml` (`workflow_call`, input `signed`): codegen, `flutter build apk --release
     --split-per-abi` (arm64-v8a, armeabi-v7a, x86_64) and, when signed, `flutter build appbundle`, both
     with `--split-debug-info` (no `--obfuscate`: no crash reporting to deobfuscate for, and the code may
     become public); runs the gates of ADR-0033; uploads artifacts.
   - `android.yml`: calls `android-build.yml` unsigned on pull requests that touch `android/**`,
     `pubspec.*`, `assets/**`, `tool/release/**` or the workflows, and on every push to `main`.
   - `release.yml` on tag `v*`: version checks → `ci.yml` → `android-build.yml` signed → `ios-check`
     (`flutter build ios --release --no-codesign` on macOS) → `publish` (the only job with
     `contents: write`): `SHA256SUMS.txt`, notes from the CHANGELOG section, `gh release create`
     (prerelease when the tag has `-`). No third-party release action; third-party actions in release paths
     are pinned by commit SHA.
3. **Signing (Android).** One RSA 4096 PKCS12 keystore, created once by the owner with `keytool`, stored
   **only** in 1Password (file + password + alias + certificate SHA-256). Gradle reads env vars
   `CD_KEYSTORE_PATH`, `CD_KEYSTORE_PASSWORD`, `CD_KEY_ALIAS`, `CD_KEY_PASSWORD`; when `CD_KEYSTORE_PATH`
   is unset, release builds use the debug key (local `flutter run --release` keeps working) — the release
   workflow refuses any APK whose certificate differs from the repository **variable** `ANDROID_CERT_SHA256`
   (not secret). CI: repository secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`,
   `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`, set from 1Password with `op read … | gh secret set …` (no
   file, no shell history); the keystore is decoded to `$RUNNER_TEMP` and deleted in an `always()` step.
   Local signed builds: `op run --env-file=.env.release -- flutter build …` with an untracked `.env.release`
   holding only `op://` references (`.env.example` documents the names). `key.properties`, `*.jks`,
   `*.keystore` stay git-ignored and unused.
4. **Distribution order.** GitHub Releases first (works today; on a private repo only collaborators can
   download — the owner's final test). Google Play when the owner decides: upload the AAB built by the same
   tag, enrol in Play App Signing **with our existing key** (PEPK export) so GitHub and Play installs update
   each other, and use a separate upload key. iOS: compile check only; TestFlight needs the Apple Developer
   Program (owner question) and adds signing secrets in a later ADR.
5. **Developer verification:** register `io.github.speed224.coffeediary` and the certificate in the Play
   Console or Android Developer Console before global enforcement (2027); tracked in ROADMAP.

## Consequences
- Releasing = a version-bump PR + one tag; everything else is automated and reproducible from the tag.
- Losing the keystore means GitHub users can never get an update in place: the 1Password item is the
  single source of truth (the owner may keep an offline encrypted copy).
- If the repo becomes public, move the four secrets to a `release` environment restricted to `v*` tags.
- iOS signing, TestFlight upload and Play upload automation are deferred (new ADRs when chosen).
