# M11 — Release readiness (spec)

> **Amended 2026-12-01 (coordinator):** release files are now named with a readable prefix first: `phone-coffee-diary-<name>-arm64-v8a.apk`, `old-phone-coffee-diary-<name>-armeabi-v7a.apk`, `emulator-coffee-diary-<name>-x86_64.apk`, `google-play-coffee-diary-<name>.aab`, `debug-symbols-coffee-diary-<name>.zip`, `demo-data-coffee-diary.zip` (owner request; direct download links 404 on a private repo, so the notes name the file instead). Older names below are historical.

Owner: **Arturo** · Distribution (PRODUCT "Platforms and distribution"), N3, N4 · Branch `feat/m11-release`
(off `chore/app-id`, i.e. `main` with M0–M10, F1 and the app id `dev.speed224.coffeediary`) · ADR-0023 (split
APKs), ADR-0030/**ADR-0031** (brand painter → icon, splash, store graphics), **ADR-0032** (versioning, signing,
workflows, distribution order), **ADR-0033** (Android release gates) as amended by **ADR-0037** (F2: `INTERNET`
only with the telemetry pin, gate 1b).

Goal: a signed, reproducible **`1.0.0-rc.1`** built from a tag — Android split APKs (+ AAB for Play later)
on a GitHub Release with checksums, an iOS build that compiles and runs on the simulator — with the final icon
and splash, store texts ready, CI gates for privacy and size, and the **first final version test checklist**
(§9) that the owner runs once. After the owner's OK (and fixes as `rc.N`), the same pipeline publishes
**`1.0.0`**.

## Refresh notes (2026-12-01, before implementation)
- **App id** is `dev.speed224.coffeediary` (Android `applicationId`/`namespace`, iOS bundle id); the owner owns
  **speed224.dev**. Installs of the old id are a different app (§9 setup). Gate 4 also checks the package name.
- **F2** (PR #13, approved, waits for the owner's device test) brings `INTERNET` back for the optional Google
  Drive backup only; ML Kit telemetry is blocked by a Network Security Config pin (ADR-0037, broad
  `*.googleapis.com` pin kept after the spike). This spec now **contains F2's m11 amendments** (gate 1b,
  allowlist lines, store answers, §9 items). F2 also edits this file: when rebasing after F2 merges, resolve the
  conflict by taking this version. **M11 does not depend on the merge order:** `check_android.sh` accepts an APK
  without `INTERNET`, and requires gate 1b when `INTERNET` is present. `1.0.0-rc.1` is tagged after F2 merges.
- **Privacy is unchanged in substance (RL11):** the app collects nothing; Drive is the user's own storage, the
  upload goes straight from the phone to the user's Drive. Store answers re-checked in §6.3.
- **Q4 answered (coordinator, 2026-12-01):** the privacy-policy URL is `https://speed224.dev/coffee-diary/privacy`.
  The contact address and publishing the page are owner actions (§0.3). Q1, Q2, Q3, Q5 stay open; none blocks
  M11 or `rc.1`.
- **Owner has no iPhone** (F2 answer Q3): iOS is verified by the coordinator on the simulator; RL3 and §9 updated.
  Real-iPhone-only items go into the release notes as "unverified on a real iPhone".
- **M9/M10 assumptions verified on `chore/app-id`:** `paintCoffeeMark`, `CoffeeMarkColors.brandLight|brandDark|mono`
  and `CoffeeMark({size, colors, semanticLabel})` in `lib/core/ui/coffee_mark.dart`; `registerMapLicense()` in
  `lib/features/stats/data/world_map_license.dart`, called directly from `main.dart`; `ActionTile`;
  `appVersion = '0.1.0'` in `lib/core/export/app_version.dart`, pubspec `0.1.0+1`. **Corrections:** there is no
  test keeping pubspec and `appVersion` equal (→ static `check_version.sh` in `ci.yml`, §3.1);
  `android/app/proguard-rules.pro` **already exists** (M7 ML Kit keep rule, guarded by
  `test/tool/release_keep_rules_test.dart`); no `PrivacyInfo.xcprivacy` yet; Info.plist still allows landscape
  and has the `~ipad` key; `TARGETED_DEVICE_FAMILY = "1,2"`.
- **Share card as a store screenshot (M9 §9):** a card PNG (1080 × 1350) meets Play's screenshot rules and may be
  one of the phone screenshots when Play is chosen (Q2). App Store screenshots need device sizes: not the card.
- **Brand assets already exist** on `feat/brand` (commit `f9248ca`): `tool/brand/` and all generated PNGs and
  native wiring. That branch is based on M5, so **port only the asset paths** (§2.0), never its `lib/`, `test/` or
  `docs/` files (its `theme.dart` predates M10's map colors).
- **Lean suite** (TESTING.md, about 500 tests): M11 adds **3 tests** (§8 T); shell scripts and native config are
  covered by `shellcheck`, the gate runs and the ACs, not by Dart tests.

## 0. Decisions

### 0.1 Product decisions (owner delegated until the first final version)
Each item is a **Coordinator decision — validate at final test**.

| # | Decision |
|---|---|
| RL1 | **Version names:** the build you test is `1.0.0-rc.1`; fixes after your test are `rc.2`, `rc.3`…; your OK publishes `1.0.0`. `1.0.0` = first final version, public or not. |
| RL2 | **Android for the final test:** APK from the project's GitHub Releases page (private repo: only you can download it). Phones almost all need the `arm64-v8a` file; `armeabi-v7a` is for old 32-bit phones, `x86_64` for emulators/Chromebooks. No "universal" APK (it would be ~75 MB, ADR-0023). |
| RL3 | **iOS** *(changed 2026-12-01: no iPhone available)*: every tag proves the iOS release build compiles; the coordinator checks each rc on the iOS simulator (§9 iOS block). Camera, HEIC from a real library, iCloud/Google Drive in Files and haptics are listed as "unverified on a real iPhone" in the release notes. TestFlight needs the paid Apple Developer Program (Q3). |
| RL4 | **Icon:** the SC13 mark (ink cup with red ribbon) on warm paper; Android 13+ themed (monochrome) icon supported. **Splash:** paper background with the mark, night background in dark mode, no animation, no white flash. |
| RL5 | **Home-screen name** "Coffee Diary" in every language. |
| RL6 | **Settings → new last section "About":** Version, Privacy (a short page), Open-source licenses. |
| RL7 | **Phones are portrait only** (Android and iPhone); the iOS app targets iPhone only (iPads run it in iPhone mode). Rationale: one-hand use, the timer, and one layout to test. |
| RL8 | **The OS device backup stays on** (Android Auto Backup, iCloud device backup may restore the database on a new phone). After such a restore the automatic backup location must be chosen again (M6 E13 message). *Amended 2026-12-04 (R16, ADR-0053):* on Android `backup_state.json` is excluded from Auto Backup and device transfer (`res/xml/backup_rules.xml`, `res/xml/data_extraction_rules.xml`), so the database and photos come back but no backup location (Drive or folder): the backup shows Off, and choosing Drive again shows the connect guard instead of overwriting the Drive backup. iOS: the iCloud device backup includes Application Support, so a folder bookmark may come back and the next change writes into that folder at once; recorded under ADR-0053 Open items ("Folder locations"), fix = `isExcludedFromBackup` on `backup_state.json` (not done). |
| RL9 | **Release page** contains the APKs, `SHA256SUMS.txt`, the AAB, debug symbols, a demo backup (`coffee-diary-demo.zip`, a normal backup file, ~200 brews; *changed 2026-12-01 from `.json`: same writer as every backup*) and notes from the CHANGELOG with the signing-certificate fingerprint and the "unverified on a real iPhone" list. |
| RL10 | **Store texts** EN/IT as in §6.2; Play category Food & Drink; audience 18+; content rating questionnaire: no sensitive content (expected PEGI 3 / Everyone). |
| RL11 | **Privacy** *(re-checked for F2, 2026-12-01)*: the app collects nothing and sends nothing to us. The only network use is the optional Google Drive backup (Android) that the user turns on: the backup file goes from the phone to the user's own Drive. Play Data safety: "No data collected, no data shared"; App Store privacy: "Data Not Collected" (the iOS app has no network code); no encryption export declaration needed (`ITSAppUsesNonExemptEncryption = NO`). Privacy policy at `https://speed224.dev/coffee-diary/privacy`. |
| RL12 | **Release notes language:** GitHub Release notes in English (from CHANGELOG); Play "What's new" in EN and IT (≤ 500 characters each). |

### 0.2 Owner questions (open; the pipeline and `rc.1` work either way)
| # | Question | Options and notes | Blocks |
|---|---|---|---|
| Q1 | **Open-source license?** | (a) keep private, all rights reserved (today's default); (b) **Apache-2.0** — recommended if public: permissive, explicit patent grant, same license as Material Symbols, compatible with bundled ML Kit; (c) MIT — shortest, no patent clause; (d) GPL-3.0 — keeps forks open, but bundling proprietary ML Kit (ADR-0023) conflicts with it without an extra exception, and F-Droid rejects ML Kit anyway. Before any public switch: secret scan of the whole history, review `docs/agents/*` and commit authorship for personal data, add `LICENSE` + README badge; ADR-0005 still forbids copying ridemountainpig/coffee-diary. | Making the repo public, `LICENSE`, README license line |
| Q2 | **Who should be able to install it?** | Only you → private GitHub Releases is enough. Friends → public repo (Q1) or collaborators. Anyone via Play → Play developer account (one-time fee, identity verification; developer website can be speed224.dev) and, for a new personal account, a **closed test with ≥ 12 testers for 14 days**. From **2027** Android requires sideloaded apps to come from a registered developer: register `dev.speed224.coffeediary` and the key (free "limited distribution" account up to 20 devices, or the Play Console). | Play work (§11), developer verification |
| Q3 | **iOS beyond the simulator?** | Apple Developer Program (yearly fee) → TestFlight (new ADR for iOS signing in CI) and a real-iPhone test by someone with an iPhone. Otherwise iOS stays "builds and runs on the simulator". | TestFlight, real-iPhone checks |
| Q4 | ~~Privacy policy URL~~ **answered 2026-12-01:** `https://speed224.dev/coffee-diary/privacy`. Contact address → owner action O3. | — | — |
| Q5 | **Store name** | "Coffee Diary" is a common name; if the Play/App Store listing needs a distinct title: "Coffee Diary: brew journal" (the home-screen name stays "Coffee Diary"). | Play `title.txt` only |

### 0.3 Owner actions (agents never see secret values)
| # | Action | When / blocks |
|---|---|---|
| O1 | **Release keystore in 1Password + GitHub secrets** (≈ 15 min, steps below). | Before S3's signed dry run and before the `rc.1` tag. Implementation does not wait (debug-key fallback). |
| O2 | **Google Cloud → Clients → Create client → Android** `Android release`: package `dev.speed224.coffeediary`, SHA-1 of the release key (`keytool -list -v -keystore <file> -alias coffee-diary \| grep SHA1`, password from 1Password) (f2 §1.7). Add the SHA-1 to the "Coffee Diary — Google Cloud" 1Password item. If the F2 debug client was created for the old package id, create it again for `dev.speed224.coffeediary`. | After O1; blocks Google Drive on the release build (§9 I), not the tag. |
| O3 | **Contact address + privacy page:** choose a public contact address (suggested: an alias such as `coffee-diary@speed224.dev`, so no personal address is published), then upload `docs/store/privacy-policy.html` (Carlo fills in the address and date) to `https://speed224.dev/coffee-diary/privacy`. | Blocks store submission only (Play/App Store), not `rc.1`. |
| O4 | **Final test** §9 on the A142, then OK or changes per decision. | Blocks `1.0.0`. |
| O5 | Answer Q1, Q2, Q3, Q5 when ready. | See the "Blocks" column above. |

**O1 steps:**
1. Create a password in 1Password; then on the Mac:
   `keytool -genkeypair -v -storetype PKCS12 -keystore coffee-diary-release.jks -alias coffee-diary -keyalg RSA -keysize 4096 -validity 36500 -dname "CN=Coffee Diary"`
   (the certificate is public inside every APK: no name, city or e-mail in `-dname`).
2. 1Password: a Document item "Coffee Diary — Android keystore" (the `.jks`) and a Login/Password item
   "Coffee Diary — Android release key" with password, alias `coffee-diary` and the SHA-256 and SHA-1 fingerprints
   (`keytool -list -v -keystore coffee-diary-release.jks | grep -E 'SHA1|SHA256'`). Do O2 now (it needs the SHA-1),
   then delete the local `.jks`.
3. GitHub (from the repo folder, with `op` and `gh` signed in):
   `op document get "Coffee Diary — Android keystore" | base64 | gh secret set ANDROID_KEYSTORE_BASE64`;
   `op read "op://<vault>/Coffee Diary — Android release key/password" | gh secret set ANDROID_KEYSTORE_PASSWORD`
   (same value → `ANDROID_KEY_PASSWORD`; PKCS12 has one password); `gh secret set ANDROID_KEY_ALIAS --body coffee-diary`;
   `gh variable set ANDROID_CERT_SHA256 --body "<fingerprint, colon-separated hex>"`.
4. Losing this key = installed apps can never be updated in place. 1Password is the source of truth; an
   extra offline encrypted copy is optional.

## 1. Dependencies, permissions, platform settings (S2)
- **No new Dart, Gradle or CocoaPods dependency** (ADR-0031/0032/0033). CI uses tools already on GitHub
  runners (`aapt2`, `zipalign`, `apksigner`, `readelf`, `shellcheck`, `gh`, `sha256sum`) plus
  `actions/setup-java` (JDK 17, first-party).
- **Android permissions:** whatever is on `main` (F2 adds `INTERNET`); the list becomes a CI gate (§4.2).
- `android/app/src/main/AndroidManifest.xml`: activity `android:screenOrientation="portrait"` (RL7;
  Android 16 ignores it on large screens, which is fine); nothing else (no `roundIcon` exists).
- `android/app/build.gradle.kts`: release `signingConfig` per §3.2; `ndk { debugSymbolLevel = "SYMBOL_TABLE" }`
  on release (Play's native-symbols warning). **Keep** `proguardFiles("proguard-rules.pro")` (asserted by
  `release_keep_rules_test.dart`). Add a rule to `proguard-rules.pro` only for a class the release smoke (S4)
  proves stripped, one rule per finding with a comment.
- `ios/Runner/Info.plist`: `ITSAppUsesNonExemptEncryption` = false; `UISupportedInterfaceOrientations` =
  portrait only; remove `UISupportedInterfaceOrientations~ipad`; `CFBundleDisplayName` is already
  `Coffee Diary`. Xcode project: `TARGETED_DEVICE_FAMILY = 1` (Runner, all three configurations).
- `ios/Runner/PrivacyInfo.xcprivacy` (added to the Runner target): `NSPrivacyTracking` false, empty
  `NSPrivacyTrackingDomains` and `NSPrivacyCollectedDataTypes`; `NSPrivacyAccessedAPITypes` from an audit of
  our Swift files (`ios/Runner/*.swift`): file timestamps (`C617.1`), `UserDefaults` (`CA92.1`), disk space
  (`E174.1`), boot time (`35F9.1`) — declare only categories the grep finds, list the grep in the PR.

## 2. Brand assets (ADR-0031) — port from `feat/brand` (S1, mark review by Dario)

### 2.0 Port (do not regenerate by hand)
```
git checkout f9248ca -- tool/brand android/app/src/main/res/mipmap-anydpi-v26 \
  android/app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi} \
  android/app/src/main/res/drawable{,-night}-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi} \
  android/app/src/main/res/drawable/launch_background.xml \
  android/app/src/main/res/values/colors.xml android/app/src/main/res/values-night/colors.xml \
  android/app/src/main/res/values-v31 android/app/src/main/res/values-night-v31 \
  ios/Runner/Assets.xcassets ios/Runner/Base.lproj/LaunchScreen.storyboard fastlane/metadata/android/en-US/images
git rm android/app/src/main/res/drawable-v21/launch_background.xml android/app/src/main/res/mipmap-*/ic_launcher.png
```
Not from `feat/brand`: `lib/`, `test/`, `docs/` (stale base). Check that `drawable/ic_stat_reminder.xml` and the
`values*/styles.xml` files of `main` are untouched. Then:
- `tool/brand/png_writer.dart`: delete its own CRC table and use `Crc32` from `lib/core/export/zip.dart`
  (one CRC-32 in the codebase).
- Re-render with `flutter test tool/brand`; commit only if PNGs changed (expected: none or tiny AA diffs). The
  monochrome target uses `CoffeeMarkColors.mono` from `main`.
- Night colors: `values-night/colors.xml` and `LaunchBackground.colorset` dark = `BrandColors.nightPaper`
  (`#16120F`); any hex that differs from `theme.dart`'s `BrandColors` is fixed in the XML/JSON, not in the theme.

### 2.1 Tool (as ported)
- `tool/brand/png_writer.dart`: `encodePng(rgba, width, height, {alpha = true})` — 8-bit, RGBA (type 6) or RGB
  (type 2, composited on paper), filter 0, `ZLibEncoder(level: 9)`, IHDR/IDAT/IEND.
- `tool/brand/brand_targets.dart`: the outputs as data (`BrandTarget`, `BrandKind {iconFull, adaptiveForeground,
  monochrome, splashMark, featureGraphic}`), one loop renders all.
- `tool/brand/render_brand_test.dart`: `flutter test tool/brand` (not in CI) writes every file and prints a table.

### 2.2 Outputs (committed)
| Target | Files |
|---|---|
| Android adaptive foreground (108 dp, mark in the 66 dp safe zone, transparent) | `mipmap-{mdpi…xxxhdpi}/ic_launcher_foreground.png` (108/162/216/324/432 px) |
| Android monochrome (same geometry, single color, alpha) | `mipmap-*/ic_launcher_monochrome.png` |
| Android adaptive XML | `mipmap-anydpi-v26/ic_launcher.xml` (background `@color/ic_launcher_background` + foreground + `<monochrome>`); `values/colors.xml` paper `#FAF7F2` |
| Legacy icons | deleted (minSdk 26 always uses the adaptive icon) |
| Android splash API 26–30 | `drawable{,-night}-*dpi/splash_mark.png`; `drawable/launch_background.xml` (color + centered bitmap) with night color via `values-night/colors.xml` |
| Android splash API 31+ | `values-v31/styles.xml` / `values-night-v31/styles.xml`: `android:windowSplashScreenBackground` paper / night |
| iOS icon | `AppIcon.appiconset/AppIcon-1024.png` (**RGB, no alpha**) + single-size `Contents.json` |
| iOS launch | `LaunchMark.imageset` (1x/2x/3x, any + dark), `LaunchBackground.colorset`, `LaunchScreen.storyboard` (named color + centered image); `LaunchImage.imageset` removed |
| Play | `fastlane/metadata/android/en-US/images/icon.png` (512², RGBA) and `featureGraphic.png` (1024 × 500, RGB, mark only) |

- Flutter's first frame already paints `surface` (same paper/night colors), so splash → app has no flash.
- AC: `aapt2 dump badging` shows the adaptive icon; Android 13 themed icons turn on with the monochrome layer;
  `plutil -lint` passes; `sips -g hasAlpha AppIcon-1024.png` → `no`; no PNG > 100 KB except the feature graphic.

## 3. Versions and signing (ADR-0032; S2 Gradle, S3 script)

### 3.1 Versions
- `pubspec.yaml` `version: X.Y.Z[-rc.N]+B`; `lib/core/export/app_version.dart` = `X.Y.Z[-rc.N]`. `B` = 1 + the
  highest build number ever tagged (first: `1.0.0-rc.1+2`).
- `tool/release/check_version.sh [<tag>]`:
  - **Always (static; also a step in `ci.yml` on every PR):** pubspec name == `appVersion`; for every
    `fastlane/metadata/android/{en-US,it-IT}`: title ≤ 30, short ≤ 80, full ≤ 4000 characters; every
    `changelogs/*.txt` non-empty, ≤ 500 characters.
  - **With a tag:** tag matches `^v[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$` and equals `v<pubspec name>`; `B` > `B`
    of the previous `v*` tag (`git show <tag>:pubspec.yaml`, skipped when none); `CHANGELOG.md` has
    `## [<name>] - YYYY-MM-DD`; `changelogs/<B>.txt` exists in both languages; the tagged commit is an ancestor of
    `origin/main`.

### 3.2 Gradle signing — `android/app/build.gradle.kts`
```kotlin
val releaseKeystore = providers.environmentVariable("CD_KEYSTORE_PATH").orNull
android {
    signingConfigs {
        if (releaseKeystore != null) create("release") {
            storeFile = file(releaseKeystore)
            storePassword = providers.environmentVariable("CD_KEYSTORE_PASSWORD").get()
            keyAlias = providers.environmentVariable("CD_KEY_ALIAS").get()
            keyPassword = providers.environmentVariable("CD_KEY_PASSWORD").get()
        }
    }
    buildTypes { release {
        // Debug key unless CD_KEYSTORE_PATH is set (ADR-0032); the release workflow checks the certificate.
        signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        proguardFiles("proguard-rules.pro") // unchanged (ML Kit registrars, ADR-0023)
        ndk { debugSymbolLevel = "SYMBOL_TABLE" }
    } }
}
```
A set path with a missing file or variable fails the build with a clear message (`.get()` / `require`).
- `.env.example` (committed): the four `CD_*` names with `op://<vault>/…` placeholder references and a comment:
  "copy to `.env.release` (git-ignored by `.env.*`), then `op run --env-file=.env.release -- flutter build apk …`;
  `CD_KEYSTORE_PATH` points to a file outside the repo (`op document get … --out-file`)". Verify `.gitignore`
  covers `.env.*` but not `.env.example`.
- Drive note: a debug-key build uses the "Android debug" OAuth client, a release-key build the "Android release"
  client (O2); CI's unsigned builds use the runner's debug key and cannot sign in to Drive (expected, ADR-0037).

## 4. Workflows and gates (ADR-0032, ADR-0033 + ADR-0037; S3)

### 4.1 Files — `.github/workflows/`
- `ci.yml`: add `workflow_call:` and one step `tool/release/check_version.sh` (static mode); no other change.
- `android-build.yml` (`on: workflow_call`, input `signed: boolean`, secrets inherited), `ubuntu-latest`,
  timeout 30: checkout → `actions/setup-java` (temurin 17) → `subosito/flutter-action` **pinned by commit
  SHA** (`flutter-version-file: pubspec.yaml`, cache) → `pub get --enforce-lockfile` → `gen-l10n` →
  `build_runner build` → (signed) decode `ANDROID_KEYSTORE_BASE64` to `$RUNNER_TEMP/release.jks` →
  `flutter build apk --release --split-per-abi --android-project-arg=force-version-code-ignoring-abi=true
  --split-debug-info=build/symbols` → (signed) `flutter build appbundle --release --split-debug-info=build/symbols`
  → `shellcheck tool/release/*.sh` → `tool/release/check_android.sh build/app/outputs/flutter-apk/app-*-release.apk`
  (env `CHECK_SIGNATURE=1` + `ANDROID_CERT_SHA256` from `vars` when signed) → `tool/release/collect_android.sh`
  → `actions/upload-artifact` (`android-dist`). Secrets appear only in the `env:` of the two build steps.
  Final `if: always()` step deletes the keystore.
- `android.yml`: `on: pull_request` with `paths: [android/**, pubspec.yaml, pubspec.lock, assets/**,
  tool/release/**, .github/workflows/**]` and `push: branches: [main]` → `uses:
  ./.github/workflows/android-build.yml` with `signed: false`.
- `release.yml`: `on: push: tags: ['v*']` and `workflow_dispatch` (dry run: no tag checks, no publish);
  top-level `permissions: contents: read`; `concurrency: release-${{ github.ref }}` (never cancel). Jobs:
  `version` (checkout `fetch-depth: 0`, `check_version.sh "$GITHUB_REF_NAME"`; static mode on dispatch) →
  `ci` (`uses: ./…/ci.yml`), `android` (`uses: ./…/android-build.yml`, `signed: true`, `secrets: inherit`),
  `ios-check` (`macos-latest`, timeout 40: codegen + `flutter build ios --release --no-codesign`), `demo`
  (`DEMO_OUT=build/demo/coffee-diary-demo.zip flutter test test/tool/demo_data_test.dart` → artifact) →
  `publish` (needs all; tag only; `permissions: contents: write`): download artifacts → `sha256sum * >
  SHA256SUMS.txt` → `tool/release/release_notes.sh <name>` → `gh release create "$GITHUB_REF_NAME" dist/*
  --verify-tag --title "Coffee Diary <name>" --notes-file notes.md` (+ `--prerelease` when the name contains
  `-`), `GH_TOKEN: ${{ github.token }}`.

### 4.2 Scripts and data — `tool/release/` (bash, `set -euo pipefail`, shellcheck-clean)
- `check_android.sh <apk>...` — picks the newest `$ANDROID_HOME/build-tools/*` (≥ 35 for `zipalign -P 16`);
  `APP_ID=dev.speed224.coffeediary`. Gates (ADR-0033, ADR-0037):
  1. **Permissions:** every permission from `aapt2 dump permissions` is in `android_permissions.txt` (one per
     line, `#` reason; `${applicationId}` placeholder replaced by `APP_ID`).
  1b. **Telemetry pin (only when `android.permission.INTERNET` is present):** `aapt2 dump xmltree --file
     AndroidManifest.xml` shows `android:networkSecurityConfig` on `<application>`; the referenced XML (path
     resolved with `aapt2 dump resources`, since resource shrinking may rename it) contains the domain
     `googleapis.com` with `includeSubdomains` true and the pin `AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=`,
     and no `overridePins`/`expiration`. `INTERNET` without it fails.
  2. **Size:** APK ≤ its line in `size_budget.txt` (`<abi> <max bytes>  # reason`).
  3. **16 KB pages:** `zipalign -c -P 16 4`; 64-bit `.so` `LOAD` alignment ≥ `0x4000` (`readelf -lW`).
  4. **Identity/version:** `aapt2 dump badging` → `package: name` == `APP_ID`, `versionCode` == pubspec `B`,
     `versionName` == pubspec name, on every APK.
  5. **Signature (signed builds):** `apksigner verify --print-certs` SHA-256 == `ANDROID_CERT_SHA256`.
  Writes a size table (bytes per APK and per top-level entry kind) to `$GITHUB_STEP_SUMMARY` when set.
- `android_permissions.txt` — initial list (anything else on the first build → stop, ask Arturo):
  ```
  android.permission.POST_NOTIFICATIONS  # M5 rating reminder
  android.permission.VIBRATE  # F1 timer vibration (ADR-0034)
  android.permission.INTERNET  # optional Google Drive backup (ADR-0037); ML Kit telemetry blocked by network_security_config pins
  android.permission.ACCESS_NETWORK_STATE  # ML Kit datatransport scheduler; uploads blocked by network_security_config pins (ADR-0037)
  ${applicationId}.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION  # androidx.core
  ```
- `size_budget.txt` — from the M11 PR's `android.yml` run (S4): size rounded up to the next MiB + 2 MiB per
  ABI. With F2 the arm64 APK is ≈ 36.1 MB (36,139,444 B, ADR-0037 note) → expect ≈ 37 MiB.
- `collect_android.sh` — copies to `dist/`: `coffee-diary-<name>-<abi>.apk`, `coffee-diary-<name>.aab`,
  `coffee-diary-<name>-symbols.zip` (`build/symbols/` + R8 `mapping.txt`), and `coffee-diary-demo.zip` when present.
- `release_notes.sh <name>` — the CHANGELOG section of `<name>` (up to the next `## [`), then a fixed block:
  "Install" (which APK to pick, "Verify: `sha256sum -c SHA256SUMS.txt`", certificate SHA-256 from
  `ANDROID_CERT_SHA256`), "Demo data: Settings → Backup & export → Import a backup → `coffee-diary-demo.zip`",
  and "Unverified on a real iPhone: camera, HEIC photos, iCloud Drive / Google Drive folders in Files, haptics"
  (RL3; removed once someone tests on an iPhone).
- `check_version.sh` — §3.1.

### 4.3 Demo backup — `test/tool/demo_data_test.dart` (S3; same pattern as `test/tool/stats_backup_test.dart`)
- Seeds a test DB with the existing helpers (`createTestDb`, `Fixtures`, repositories where `Fixtures` has no
  helper): 12 coffees from 10 built-in origins + 1 custom, varieties and processes, 16 bags (some finished), 3
  grinders, 2 recipes, ~200 brews over the 6 months before a fixed date on 6 methods, ~150 ratings with flavor
  tags; fixed seed. Extend `Fixtures.coffee` with an optional catalog-ids parameter if it lacks origins (no
  second fixture class; do not change `seedBulkBrews`).
- Builds the file with `TestTransfer(...).transfer.buildBackup` (the real backup writer), then **one test**:
  imports it into an empty DB and compares table counts. When `DEMO_OUT` is set, copies the ZIP there.
  It follows every schema change for free.

## 5. About — `lib/features/settings/ui/` (S2; strings D1)
- `settings_screen.dart`: last section `SectionHeader(settingsSectionAbout)` with a plain non-interactive
  `ListTile` `aboutVersion` (subtitle `appVersion`; an `ActionTile` without `onTap` would look disabled) and
  `ActionTile`s `aboutPrivacy` (→ `/settings/privacy`), `aboutLicenses` →
  `showLicensePage(context: context, applicationName: l10n.appTitle, applicationVersion: appVersion,
  applicationIcon: const CoffeeMark(size: 48))`.
- `privacy_screen.dart` (`/settings/privacy`, top-level route in `lib/app/router.dart`): `Scaffold` +
  `SingleChildScrollView` with `aboutPrivacyBody` split on blank lines into `Text` paragraphs (`bodyLarge`),
  padding `Spacing.m`.
- `lib/app/licenses.dart`: `void registerExtraLicenses()` called once in `main.dart`, replacing the direct
  `registerMapLicense()` call: `LicenseRegistry.addLicense` for "Google ML Kit Text Recognition" (ML Kit terms
  note; Android only, iOS uses Vision), then `registerMapLicense()` (Natural Earth, G8). Dart packages' licenses
  are already included by Flutter.
- Strings (D1, EN + IT): `settingsSectionAbout` ("About" / "Informazioni"), `aboutVersion` ("Version" /
  "Versione"), `aboutPrivacy` ("Privacy"), `aboutLicenses` ("Open-source licenses" / "Licenze open source"),
  `aboutPrivacyBody` (§6.4, paragraphs separated by a blank line).

## 6. Store and privacy material (Carlo files, Dario IT review)

### 6.1 Layout (fastlane metadata format; plain files, no fastlane dependency)
`fastlane/metadata/android/{en-US,it-IT}/{title.txt, short_description.txt, full_description.txt,
changelogs/<B>.txt}`, `en-US/images/{icon.png, featureGraphic.png}` (§2). Phone screenshots are made when Play
is chosen (Q2), from the demo backup on an emulator, 6 per language (one may be a share card PNG).
`docs/store/privacy-policy.html`: one self-contained page (no external assets), EN then IT, text of §6.4 plus
the Google API line, the contact address (O3) and the date; the owner publishes it at
`https://speed224.dev/coffee-diary/privacy`.

### 6.2 Texts (draft; validate at final test) — *updated 2026-12-01 for F2: no "no internet" claims*
- **Title:** `Coffee Diary` (EN and IT; Q5).
- **Short (EN):** Log, rate and track your coffees, bags and brews. Offline, no sign-up.
- **Short (IT):** Registra e valuta caffè, sacchetti ed estrazioni. Offline, senza registrazione.
- **Full (EN):**
  > Coffee Diary is a private notebook for home baristas. Log every brew, rate it and keep track of the coffee
  > you have left — all on your phone, with no sign-up, and everything works offline.
  > • Coffees and bags: roaster, origin, process, roast level, varieties and flavor notes, picked from lists in
  > your language. Each bag counts its remaining grams and tells you when it runs low.
  > • Read the label: photograph a bag and the app reads it on your phone to fill in the coffee for you.
  > • Brew with a timer: V60, Chemex, espresso, AeroPress, French press, moka, siphon, Hoop, cold brew or your
  > own methods. One big button marks bloom and pours; the ratio is computed for you. Save recipes you repeat.
  > • Rate: overall score, aroma, acidity, body, sweetness and aftertaste, plus flavor tags from the coffee
  > taster's flavor wheel. A gentle reminder asks how the coffee was.
  > • Statistics, and a map of the countries your coffees come from.
  > • Share a card of a brew or a coffee.
  > • Your data stays yours: export everything to a ZIP or a spreadsheet (CSV), restore it on another phone, or
  > keep an automatic backup in a folder you pick or in your own Google Drive.
  > • Made for one hand: put the main buttons on the left, centre or right.
  > • Light and dark theme, English and Italian, metric units.
  > No ads, no tracking, no analytics. The internet is used only for the optional Google Drive backup.
- **Full (IT):**
  > Coffee Diary è un quaderno privato per chi prepara il caffè a casa. Registra ogni estrazione, valutala e
  > tieni d’occhio quanto caffè ti resta — tutto sul telefono, senza registrazione, e tutto funziona offline.
  > • Caffè e sacchetti: torrefazione, origine, processo, tostatura, varietà e note aromatiche, scelti da
  > elenchi in italiano. Ogni sacchetto conta i grammi rimasti e ti avvisa quando sta per finire.
  > • Leggi l’etichetta: fotografa un sacchetto e l’app la legge sul telefono per compilare il caffè al posto tuo.
  > • Estrai con il timer: V60, Chemex, espresso, AeroPress, French press, moka, sifone, Hoop, cold brew o metodi
  > tuoi. Un solo grande pulsante segna pre-infusione e versate; il rapporto lo calcola l’app. Salva le ricette
  > che ripeti.
  > • Valuta: punteggio complessivo, aroma, acidità, corpo, dolcezza e retrogusto, più le note aromatiche della
  > ruota degli aromi del caffè. Un promemoria ti chiede com’era il caffè.
  > • Statistiche e una mappa dei paesi da cui arrivano i tuoi caffè.
  > • Condividi una card di un’estrazione o di un caffè.
  > • I tuoi dati restano tuoi: esporta tutto in un file ZIP o in un foglio di calcolo (CSV), ripristinali su un
  > altro telefono o tieni un backup automatico in una cartella a tua scelta o nel tuo Google Drive.
  > • Pensata per una mano sola: i pulsanti principali a sinistra, al centro o a destra.
  > • Tema chiaro e scuro, italiano e inglese, unità metriche.
  > Nessuna pubblicità, nessun tracciamento, nessuna statistica d’uso. Internet serve solo per il backup
  > facoltativo su Google Drive.

### 6.3 Store forms (re-checked 2026-12-01 with Drive; re-check the wording at submission)
- **Play Data safety:** "Does your app collect or share any of the required user data types?" → **No.**
  - Play defines collection as transmitting data off the device *to the developer or third parties*. Exempt
    and therefore not declared: on-device processing (OCR, stats); user-initiated transfers (share, export,
    "Save to…"); and backups that "the user chooses to upload directly to their own … cloud storage account"
    when the app "never collects or accesses the data" (Play Console Help, Data safety, "Backups"). The Drive
    backup is exactly that: phone → the user's own Drive, scope `drive.file`, no server of ours.
  - The Google account email is received from Play services and kept only on the device (`backup_state.json`):
    not collected.
  - ML Kit diagnostics: blocked in the app process by the pin (ADR-0037, gate 1b), so not collected. Play
    services' own telemetry is Google's, outside the app (ADR-0037 "out of scope").
  - Permissions to explain if asked: `POST_NOTIFICATIONS` (rating reminder), `VIBRATE` (timer), `INTERNET`
    (optional Google Drive backup), `ACCESS_NETWORK_STATE` (ML Kit scheduler; uploads blocked).
- **Play:** no ads; app access: all features without login (Drive is optional and uses the reviewer's own
  account); target audience 18+; content rating questionnaire "no" to every content category, no
  user-to-user interaction; privacy policy URL `https://speed224.dev/coffee-diary/privacy`.
- **Google Cloud consent screen (F2):** leave the Branding links empty unless the console requires them (adding
  them can start brand verification); if required, use the privacy URL above and home page
  `https://speed224.dev/coffee-diary`.
- **App Store (later, Q3):** Privacy "Data Not Collected" (the iOS app has no network code; iCloud/Drive go
  through Files); camera and photo-add usage strings exist (M7, M9); `ITSAppUsesNonExemptEncryption` = NO;
  privacy manifest §1; same privacy URL.

### 6.4 Privacy text (in-app `aboutPrivacyBody` and the store policy page) — *rewritten 2026-12-01 for F2*
EN:
"Coffee Diary keeps all your data on this device. There is no sign-up, no advertising, no analytics and no
tracking, and nothing is ever sent to us.\n\nLabel photos are read on the device and stored without location
or camera details. Usage diagnostics of the text-recognition library are blocked inside the app.\n\nYour data
leaves the device only when you choose to: when you share a card or an export, save a file, or turn on the
automatic backup to a place you pick. On Android you can pick Google Drive: the app then asks Google for access
to the files it creates in your Drive (nothing else), uploads the backup file there over the internet, and keeps
your account name on this device to show where the backup goes. "Disconnect Google Drive" removes that access.
The terms of the service you pick (for example iCloud Drive or Google Drive) apply to the copies stored
there.\n\nYour phone's own device backup may include the app's data. Uninstalling the app deletes its data from
the phone."
IT: same meaning (Dario). The store page adds: "Coffee Diary's use of information received from Google APIs
adheres to the Google API Services User Data Policy." (IT translated), the contact address (O3) and the date.

## 7. Release procedure → `docs/RELEASING.md` (Carlo writes it from this section)
1. All milestone PRs merged (for `rc.1`: M11 and F2); `main` green (CI + `android.yml`).
2. Release PR `chore(release): <name>` by Carlo: pubspec `version`, `app_version.dart`, CHANGELOG: move
   `[Unreleased]` entries to `## [<name>] - <date>` (for `1.0.0`: a short "first final version" summary plus
   the changes since the last rc), Play `changelogs/<B>.txt` EN + IT. Rita reviews; squash-merge.
3. **With the owner's OK** (and O1 done), the coordinator tags the merge commit: `git tag -a v<name> -m
   "Coffee Diary <name>"` and `git push origin v<name>`. Never move or reuse a tag; a failed release = fix PR +
   next build number.
4. `release.yml` publishes; the coordinator downloads the arm64 APK, checks `sha256sum -c`, installs it over the
   previous release on a test device (data kept), opens each tab; runs the §9 iOS block on the simulator.
5. Optional dry run any time: Actions → Release → Run workflow (builds and signs, publishes nothing).

## 8. Task split (parallel agents)
Each agent commits **only its own paths** (listed) on `feat/m11-release`; run only the tests of the touched area.

**Wave 1 — in parallel**

| Task | Agent | Paths | Content | AC |
|---|---|---|---|---|
| **D1** | Dario | `lib/core/l10n/app_{en,it}.arb`, `docs/DESIGN.md`, review of Carlo's IT files | §5 strings EN + IT (commit first: S2 compiles against them); DESIGN "App icon and splash" (port the section from `f9248ca`, check it matches §2.2, portrait only); IT review of §6.2/§6.4. | gen-l10n clean; IT complete; no hex outside `theme.dart`. |
| **S1** | Sergio A | `tool/brand/**`, `android/app/src/main/res/**` (except `xml/`), `ios/Runner/Assets.xcassets/**`, `ios/Runner/Base.lproj/LaunchScreen.storyboard`, `fastlane/metadata/android/en-US/images/**` | §2 port, CRC reuse, re-render. | §2.2 ACs; new icon and splash on an Android 8 and an Android 14 emulator (themed icon on) and the iOS simulator, light + dark (screenshots in the PR). |
| **S2** | Sergio B | `AndroidManifest.xml`, `android/app/build.gradle.kts`, `ios/Runner/Info.plist`, `ios/Runner/PrivacyInfo.xcprivacy`, `ios/Runner.xcodeproj/project.pbxproj`, `.env.example`, `lib/app/{licenses,router}.dart`, `lib/main.dart`, `lib/features/settings/ui/{settings_screen,privacy_screen}.dart` | §1, §3.2, §5. | `flutter run --release` works without `CD_*` (debug key); with a throwaway keystore via env vars the APK is signed with it (`apksigner verify --print-certs`); portrait locked on both platforms. |
| **S3** | Sergio C | `.github/workflows/**`, `tool/release/**`, `test/tool/demo_data_test.dart`, `test/helpers/fixtures.dart` (optional param only) | §3.1, §4, §4.3. | `shellcheck` clean; a PR touching `android/` runs `android.yml` green with the size table; on a scratch branch, removing `android:networkSecurityConfig` (with F2) **or** adding an unlisted permission fails the gate (run link in the PR, not merged); signed `release.yml` dry run green after O1. |
| **C** | Carlo | `fastlane/metadata/android/{en-US,it-IT}/*.txt` (+ `changelogs/2.txt`), `docs/store/privacy-policy.html`, `docs/RELEASING.md`, `README.md` | §6.1–6.4 texts verbatim, §7, README "Install" + "Releasing". | `check_version.sh` static mode passes. |

**Wave 2 — after wave 1 is on the branch**
- **T — Tommaso (lean: +3 tests).** Run `flutter test test/tool test/features/settings`.
  1. `test/tool/png_writer_test.dart` (1 test): a 3 × 2 RGBA image encoded with `alpha: true` and `false`
     decodes (`instantiateImageCodec`) to the expected pixels; color-type byte 6 / 2.
  2. `test/features/settings/about_test.dart` (1 test, EN, light): About shows `appVersion`; Privacy opens and
     shows the first paragraph; the licenses page lists "ML Kit" and "Natural Earth".
  3. Review S3's `demo_data_test.dart` (1 test: import into an empty DB → same counts).
  Not added: orientation, Gradle signing, icon pixels, shell scripts (covered by ACs, `shellcheck` and gate
  runs). Existing guards stay: `coffee_mark_test`, `release_keep_rules_test`, F2's `network_security_config_test`.
- **S4 — Sergio (one instance), after F2 is on `main` and the branch is rebased:** fill `size_budget.txt` from the
  `android.yml` run and confirm the allowlist (§4.2; a permission beyond it → stop, ask Arturo). Release-build
  smoke on the Android emulator (Play image) and the iOS simulator: every platform channel once (files:
  share/save/open/backup folder; Drive: picker opens, `notSetUp` SnackBar with a non-registered key is fine;
  photos: camera + gallery; OCR; reminders; keep-awake; timer cues; share card). A
  `MissingPluginException`/`ClassNotFoundException` = R8 stripped something → one `proguard-rules.pro` rule.
  Results table in the PR.
- **Docs (§12)**, then **Rita** one round, then **Carlo** CHANGELOG/ROADMAP.

## 9. First final version test (owner) — `v1.0.0-rc.1`
The coordinator copies this section into a GitHub issue "Final test — 1.0.0-rc.1". Tick what works; write
**OK** or what to change next to each decision. Expect 2–3 hours; it can be split over days. Phone: A142.

**Setup**
- [ ] Older test builds: those with the old id (`io.github.speed224.coffeediary`) are a **separate app**; a
  debug build with the new id can't be updated by the release build. In the old build: Settings → Backup &
  export → Export backup (save it to Files/Drive). Uninstall the old builds after step I.
- [ ] Open the GitHub Release on the phone (signed in to GitHub), download `…-arm64-v8a.apk`, allow "install
  unknown apps" for the browser, install.
- [ ] Part A–H with **airplane mode on** (sharing and backup in I need it off).

**A. First launch, look and settings (M1, F1, M11)**
- [ ] Home-screen icon and name look right (also with themed icons on). Splash: no white flash in dark mode.
- [ ] Theme light / dark / system; language system / English / Italiano — no English left in Italian screens.
- [ ] Handedness left / centre / right moves every main button (Stock add, New brew, Save, timer, Share card,
  import Merge).
- [ ] Low-stock threshold, auto-archive, reminder delay, timer vibration / sound / keep screen on all take effect.
- [ ] Settings → About: version `1.0.0-rc.1`, privacy text readable, licenses open.
- [ ] Rotate the phone: the app stays portrait (RL7).

**B. Equipment (M3)**
- [ ] Brew methods: built-ins in fixed order; edit V60's fields, icon, ratio; hide/show; reset to defaults.
- [ ] Add a custom method; delete it (recipes count in the confirm).
- [ ] Grinders: add, archive, a grinder used by a recipe can't be deleted. Recipes: add, use, delete.
- [ ] Coffee lists: add/rename/delete a custom process; delete one in use → replace or remove from coffees.

**C. Coffees and stock (M2, M7)**
- [ ] Add a coffee **from a photo** of a real bag: the label review proposes sensible values; the photo stays.
  Try 3 bags (one Italian, one English, one other); note wrong/missing fields.
- [ ] Add a coffee by hand with a custom origin and a new variety; add a bag (weight, roast date, price).
- [ ] Coffee detail: photo full screen with zoom; change / remove photo; edit; archive / unarchive a bag.
- [ ] Camera: a portrait photo comes out upright.
- [ ] Stock search and "In stock / All" filter; low / finished / overdrawn badges look right.

**D. Brewing (M4)**
- [ ] New brew: method and bag preselected sensibly; recipe fills the values; ratio shown.
- [ ] Timer with bloom and pours: start → end bloom → pours → stop → resume → stop → save. Double taps
  never skip a step; sound/vibration as set; screen stays on. Lock the phone for 30 s mid-brew: the time is
  still right.
- [ ] Edit times afterwards (add/remove a pour); manual time for a cold brew (e.g. `12:00:00`).
- [ ] Log a brew without the timer and without a bag. The bag's grams go down; going below zero warns but
  saves; a bag reaching zero is archived or you're asked (per setting), with Undo.
- [ ] Diary: grouped by day; delete a brew → grams come back.

**E. Rating and reminder (M5)** — set the reminder to a short delay first
- [ ] Rate from the detail, from the diary star, and from the notification (app in background) and the in-app
  prompt (app open). Overall required; taste details; flavor tags by wheel group; add a custom tag.
- [ ] Notification permission asked at the right time; "Notifications are off" row works.
- [ ] Swipe the app away before the reminder: tapping the notification opens the rating, Back goes to the Diary.
- [ ] Remove a rating; delete a rated brew.

**F. Share card (M9)** — airplane mode off for the last check
- [ ] Brew card (rated, with coffee photo), unrated brew card, bag-less brew card, coffee card: content,
  flags, Italian text, light and dark.
- [ ] Share to a chat app and "Save to…" Files/Drive. The image is sharp (1080 × 1350).

**G. Statistics (M8)** — again after importing the demo backup (step I) for enough history
- [ ] Stats tab: periods 12 weeks / 12 months / All; summary tiles; consumption (grams/brews, tap a bar);
  average score by coffee/method/origin/roaster; brew times; spending. Spot-check one coffee's brew count and
  average by hand. Log or delete a brew: the tab updates at once.

**H. Origins map (M10)**
- [ ] Origins card in Stats → map page: brewed countries in green shades, small countries as dots, pinch and
  double-tap zoom, tap a country → its coffees; custom origins listed under the map; works offline.
  Coastlines look acceptable when zoomed in (if not: more detailed map data, ADR-0027).

**I. Data (M6, F2)** — airplane mode off
- [ ] Export backup → Share and Save to…; export CSV → open in Sheets/Excel (accents, notes with commas stay in
  one cell).
- [ ] Import your old backup (setup) with Merge. Then download `coffee-diary-demo.zip` from the Release, import
  it with **Replace**, look at Stats and Map (G, H), then **Undo the last import** — your data is back.
- [ ] Automatic backup, Folder option: pick a folder → a "Coffee Diary" folder appears inside; log a brew → the
  backup updates within minutes; delete the folder → red "Can't reach" → choose again.
- [ ] Automatic backup, **Google Drive** (needs O2; if F2's own device test already passed, only these): choose
  Google Drive → account → allow → "Coffee Diary/coffee-diary-backup.zip" appears in Drive; airplane mode +
  a change → "Waiting for internet", not red; back online + reopen → uploaded; Disconnect → the file stays in
  Drive. (Full list: f2 §11.)

**J. Privacy, size, robustness**
- [ ] Android: Settings → Apps → Coffee Diary → Permissions: only Notifications (vibration and internet are
  no-prompt permissions; internet is for the Drive backup only); storage size reasonable (expect ~40–60 MB
  installed with data).
- [ ] Large system font size: Diary, brew form, rating, settings stay usable (the share card ignores it by design).
- [ ] Optional: TalkBack reads the Stats tiles and the map's country list.
- [ ] With ~200 demo brews: app start under ~2 s, diary scroll smooth.
- [ ] Kill the app (swipe away) while the timer runs: known limitation B17 (the timer is lost) — acceptable?
- [ ] Restart the phone with a pending reminder → it still arrives (after opening the app, R15).
- [ ] Install the next rc over this one (when it comes): data kept.

**iOS (coordinator, simulator, every rc; RL3)** — not for the owner
- [ ] Icon, name and launch screen light/dark; portrait only; About version.
- [ ] Gallery photo (HEIC dragged into the simulator's Photos) on a coffee; OCR on a label image.
- [ ] Camera denied path → dialog → Open Settings (camera itself: unverified, no simulator camera).
- [ ] Share card "Save Image" and "Save to Files"; export/import; automatic backup to a folder in "On My
  iPhone" → "Coffee Diary" folder created.
- [ ] Release notes list the "unverified on a real iPhone" items (§4.2).

**K. Decisions to validate** (one word each: OK / change …; details in the spec tables)
- M2 / F2: negative stock allowed with a warning · low-stock threshold default + per bag · auto-archive vs prompt ·
  origin list + add on the spot · process/roast/variety lists + custom.
- M3 (PRODUCT F3): P1 equipment in Settings · P2 built-ins editable not deletable · P3 no reordering, recent first ·
  P4 dose always · P5 bloom/pours as phases · P6 ratio from water or yield · P7 new-method defaults ·
  P8 built-in defaults · P9 recipe fields · P10 delete rules · P11 recipes no archive · P12 grinders on the spot ·
  P13 coffee lists custom only · P14 units/decimals.
- M4 (`m4-brew.md` §0): B1 one screen · B2 defaults · B3 bag optional · B4 recipe overwrite · B5 big pill + Stop ·
  B6 500 ms guard, reversible Stop · B7 pill becomes Save · B8 Edit-times page · B9 brew time = start ·
  B10 method locked while running · B11 edit never drops data · B12 feedback · B13 diary rows · B14 detail ·
  B15 limits 48 h / 30 pours · B16 one SnackBar for several bags · B17 no timer recovery.
- M5 (`m5-rating.md` §0): R1 own screen · R2 overall required · R3 10-segment bar · R4 taste details collapsed ·
  R5 one flavor list · R6 SCA vocabulary · R7 separate notes · R8 score chip in diary · R9 detail actions ·
  R10 reminder time · R11 in-app vs notification · R12 permission timing · R13 delay change · R14 cancel rules ·
  R15 inexact Android timing · R16 no half points.
- F1 (`f1-owner-feedback.md` §0, §10 — already verified once on the A142; re-check only what changed since):
  OF1 nav order by handedness · OF2–OF5 grinder clicks/RPM and sliders · OF6 origin order · OF7 sheets apply on
  dismiss · OF8 price per kg · OF9 edit-times order and splits · OF10 timeline strip · OF11 timer sound/vibration
  with touch sounds off, muted in silent mode · OF13 backup location (Android Drive option replaced by F2).
- F2 (`f2-drive-backup.md` §0; skip if validated in F2's device test): GD1–GD13.
- M6 (`m6-export.md` §0): E1 Settings → Backup & export · E2 Share/Save first · E3 file names · E4 CSV format ·
  E5 import sheet · E6 merge rules · E7 replace incl. settings · E8 all-or-nothing · E9 undo · E10 backup off by
  default, location · E11 when · E12 one rolling file · E13 location lost · E14 photos in backup (now included).
- M7 (`m7-photo-ocr.md` §0): O1 one photo · O2 entry points · O3 camera/gallery asked · O4 new vs saved coffee ·
  O5 review chips · O6 new values · O7 up to 3 sides · O8 all text collapsed · O9 1600 px, no location ·
  O10 where photos show · O11 no brew photos · O12 label languages · O13 Android size (+6 MB download) ·
  O14 camera denied · O15 remove photo · O16 OCR diagnostics never sent (now by the pin, ADR-0037).
- M8 (`m8-stats.md` §0): ST1 Stats = 4th tab · ST2 filters bar at the bottom (was period bar) · ST3 local calendar, week start ·
  ST4 summary tiles · ST5 consumption chart · ST6 average-score groups · ST7 brew-time rows · ST8 spending, no
  currency · ST9 empty states · ST10 units (kg from 1,000 g) · ST11 live updates · ST12 what is left out (diary
  search later).
- M9 (`m9-share-card.md` §0): SC1 entry points · SC2 preview options · SC3 4:5 format · SC4 brew card content ·
  SC5 coffee card content · SC6 emoji flags · SC7 unrated card · SC8 long text · SC9 language · SC10 footer ·
  SC11 file name · SC12 gallery via share sheet · SC13 brand mark.
- M10 (`m10-origins-map.md` §0): G1 Origins card in Stats · G2 colour = brews, 5 steps · G3 same period ·
  G4 tap a country · G5 list under the map · G6 dots for small countries · G7 zoom gestures · G8 map data credit ·
  G9 custom origins not on the map.
- M11 (§0.1): RL1 version names · RL2 Android install · RL3 iOS (simulator only) · RL4 icon/splash · RL5 name ·
  RL6 About · RL7 portrait only · RL8 OS backup on · RL9 release files · RL10 store texts/category/audience ·
  RL11 privacy · RL12 notes language.
- Owner questions Q1, Q2, Q3, Q5 (§0.2): answer when ready.

**After the test:** the coordinator turns every "change" into a fix PR (or, for a decision, a spec/ADR update by
Arturo), validated decisions are recorded in PRODUCT.md with your approval, `rc.N+1` is released, and you
re-check only the changed items. Then `1.0.0`.

## 10. Definition of done
- CI green; `flutter analyze` 0; `dart format` clean; `android.yml` green with gates; signed release dry run
  green (after O1).
- No new dependency; permissions = allowlist; gate 1b passes when `INTERNET` is present; arm64 APK within budget;
  16 KB check passes; `targetSdkVersion` in `aapt2 dump badging` ≥ Play's current minimum (record both numbers
  in the PR).
- Icon/splash verified on Android 8, Android 14 and the iOS simulator (screenshots in the PR, light + dark).
- S4 smoke table complete; no secret, keystore or `.env.release` in `git status` / history of the branch.
- Test count grows by about 3; full suite run once before review.
- The doc updates in §12 are applied on the branch; CHANGELOG has the M11 entry; ROADMAP shows M11 done.
- Rita's checklist passes. Then: O1 (+ O2) → release PR → tag `v1.0.0-rc.1` → §9 issue.

## 11. Deferred (not M11)
- Play upload automation, screenshots, Play App Signing enrolment (+ its OAuth client, f2 §1.7), developer
  verification registration (Q2).
- iOS signing in CI and TestFlight (Q3, new ADR); iPad layouts; Google sign-in on iOS (ADR-0037 option A).
- F-Droid / IzzyOnDroid (ML Kit is non-free; would need the OCR behind a build flavor).
- In-app "What's new"; crash reporting (never without an ADR; it would be a second online feature).

## 12. Doc updates to apply (on the M11 branch)
- **ARCHITECTURE.md** (Arturo/Sergio): new section "Build and release": versioning `X.Y.Z[-rc.N]+B` (B = versionCode
  for every APK/AAB, ADR-0032), signing via `CD_*` env vars (1Password → CI secrets), workflows
  (`ci.yml`, `android.yml`, `android-build.yml`, `release.yml`), gates (ADR-0033 + 1b, ADR-0037), brand assets from
  `paintCoffeeMark` via `tool/brand` (ADR-0031), demo backup from `test/tool/demo_data_test.dart`. Layout:
  `tool/brand/`, `tool/release/`, `fastlane/metadata/`, `docs/store/`. Offline policy: keep F2's wording and add
  "The Android release build's permissions are an allowlist checked in CI; `INTERNET` is allowed only together
  with the ML Kit telemetry pin (gate 1b)." (do not rewrite F2's paragraph).
- **AGENTS.md**: map table gets `docs/RELEASING.md` (owner Carlo).
- **CONVENTIONS.md** (Rita), Git: replace "`0.x` until first public release" with "`1.0.0` = first final version
  signed off by the owner; pre-releases `-rc.N`; build number +1 per tag, never reused (ADR-0032)"; "tags are
  created by the coordinator with the owner's OK and never moved"; "a new Android permission or a size-budget
  raise needs a reason in the PR (ADR-0033)"; "third-party actions in release workflows are pinned by SHA";
  "the app id `dev.speed224.coffeediary` never changes (updates, OAuth clients and developer verification
  depend on it)".
- **TESTING.md** (Tommaso): "release smoke on a device with a release build before each tag (R8)"; "the final-test
  checklist lives in `docs/specs/m11-release.md` §9; later releases reuse its sections for changed areas";
  `DEMO_OUT` for the demo backup next to `STATS_BACKUP_OUT`.
- **DESIGN.md** (Dario, in D1): "App icon and splash" (mark, safe zone, monochrome, splash colors, portrait only).
- **PRODUCT.md** (owner approval): after the final test, "Platforms and distribution" gets the chosen channels
  (Q2, Q3), the license (Q1), portrait/iPhone-only (RL7), the privacy URL and the validated RL-decisions.
- **ROADMAP.md** (Carlo): M11 status; open questions → Q1, Q2, Q3, Q5; "Release signing keys stored in
  1Password" → done once O1 is complete; add "Android developer verification registration before 2027
  (ADR-0032)" and "privacy page published (O3)".
- **README.md** (Carlo): "Install" (Releases page, which APK, checksum), "Releasing" → `docs/RELEASING.md`;
  license line after Q1.
- **CHANGELOG.md** (Carlo): M11 entry; then the `1.0.0-rc.1` section in the release PR.
