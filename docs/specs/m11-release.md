# M11 — Release readiness (spec)

Owner: **Arturo** · Distribution (PRODUCT "Platforms and distribution"), N3, N4 · Branch `chore/m11-release`
(off `main` after M10 is merged) · ADR-0023 (split APKs, no `INTERNET`), ADR-0030/**ADR-0031** (brand
painter → icon, splash, store graphics), **ADR-0032** (versioning, signing, workflows, distribution order),
**ADR-0033** (Android release gates).

Assumes M1–M10 landed as specified: schema and export as of M10, M6's `appVersion` constant and
`ActionTile`, M7's manifest (`INTERNET` removed, ML Kit Gradle line, `InfoPlist.strings` with
`NSCameraUsageDescription`), M9's `NSPhotoLibraryAddUsageDescription` and `paintCoffeeMark` /
`CoffeeMarkColors.brandLight|brandDark`, M10's `registerMapLicense`.

Goal: a signed, reproducible **`1.0.0-rc.1`** built from a tag — Android split APKs (+ AAB for Play later)
on a GitHub Release with checksums, an iOS build that compiles and installs from Xcode — with the final icon
and splash, store texts ready, CI gates for privacy and size, and the **first final version test checklist**
(§9) that the owner runs once. After the owner's OK (and fixes as `rc.N`), the same pipeline publishes
**`1.0.0`**.

## 0. Decisions

### 0.1 Product decisions (owner delegated until the first final version)
Each item is a **Coordinator decision — validate at final test**.

| # | Decision |
|---|---|
| RL1 | **Version names:** the build you test is `1.0.0-rc.1`; fixes after your test are `rc.2`, `rc.3`…; your OK publishes `1.0.0`. `1.0.0` = first final version, public or not. |
| RL2 | **Android for the final test:** APK from the project's GitHub Releases page (private repo: only you can download it). Phones almost all need the `arm64-v8a` file; `armeabi-v7a` is for old 32-bit phones, `x86_64` for emulators/Chromebooks. No "universal" APK (it would be ~75 MB, ADR-0023). |
| RL3 | **iOS for the final test:** installed from the Mac (Xcode / `flutter run --release`) with a free Apple ID; the app stops opening after 7 days until reinstalled (data is kept). TestFlight needs the paid Apple Developer Program (Q3). |
| RL4 | **Icon:** the SC13 mark (ink cup with red ribbon) on warm paper; Android 13+ themed (monochrome) icon supported. **Splash:** paper background with the mark, night background in dark mode, no animation, no white flash. |
| RL5 | **Home-screen name** "Coffee Diary" in every language. |
| RL6 | **Settings → new last section "About":** Version, Privacy (a short page), Open-source licenses. |
| RL7 | **Phones are portrait only** (Android and iPhone); the iOS app targets iPhone only (iPads run it in iPhone mode). Rationale: one-hand use, the timer, and one layout to test. |
| RL8 | **The OS device backup stays on** (Android Auto Backup, iCloud device backup may restore the database on a new phone). After such a restore the automatic backup location must be chosen again (M6 E13 message). |
| RL9 | **Release page** contains the APKs, `SHA256SUMS.txt`, the AAB, debug symbols, a demo-data file (`coffee-diary-demo.json`, importable, ~200 brews) and notes from the CHANGELOG with the signing-certificate fingerprint. |
| RL10 | **Store texts** EN/IT as in §6.2; Play category Food & Drink; audience 18+; content rating questionnaire: no sensitive content (expected PEGI 3 / Everyone). |
| RL11 | **Privacy:** the app collects nothing. Play Data safety: "No data collected, no data shared"; App Store privacy: "Data Not Collected"; no encryption export declaration needed (`ITSAppUsesNonExemptEncryption = NO`). |
| RL12 | **Release notes language:** GitHub Release notes in English (from CHANGELOG); Play "What's new" in EN and IT (≤ 500 characters each). |

### 0.2 Owner questions (not decided by the coordinator; answer any time, the pipeline works either way)
| # | Question | Options and notes |
|---|---|---|
| Q1 | **Open-source license?** | (a) keep private, all rights reserved (today's default); (b) **Apache-2.0** — recommended if public: permissive, explicit patent grant, same license as Material Symbols, compatible with bundled ML Kit; (c) MIT — shortest, no patent clause; (d) GPL-3.0 — keeps forks open, but bundling proprietary ML Kit (ADR-0023) conflicts with it without an extra exception, and F-Droid rejects ML Kit anyway. Before any public switch: secret scan of the whole history (GitHub secret scanning turns on for public repos), review `docs/agents/*` and commit authorship for personal data, add `LICENSE` + README badge; ADR-0005 still forbids copying ridemountainpig/coffee-diary. |
| Q2 | **Who should be able to install it?** | Only you → private GitHub Releases is enough. Friends → make the repo public (Q1) or add them as collaborators. Anyone via Play → Play developer account (one-time fee, identity verification) and, for a new personal account, a **closed test with ≥ 12 testers for 14 days** before production. From **2027** Android requires sideloaded apps to come from a registered developer: register the package and key (free "limited distribution" account up to 20 devices, or the Play Console). |
| Q3 | **iOS beyond your own phone?** | Apple Developer Program (yearly fee) → TestFlight (new ADR for iOS signing in CI). Otherwise Xcode installs every 7 days. |
| Q4 | **Privacy policy URL and contact e-mail** for the stores | Play and the App Store ask for a privacy-policy URL. Text is ready (§6.4); it needs a public page (e.g. a public gist, GitHub Pages of a public repo, or your site) and a contact address you choose. Not needed for GitHub Releases. |
| Q5 | **Store name** | "Coffee Diary" is a common name; if the Play/App Store listing needs a distinct title: "Coffee Diary: brew journal" (the home-screen name stays "Coffee Diary"). |

### 0.3 Owner one-time actions (≈ 15 min, before tagging `rc.1`; agents never see secret values)
1. Create a password in 1Password; then on the Mac:
   `keytool -genkeypair -v -storetype PKCS12 -keystore coffee-diary-release.jks -alias coffee-diary -keyalg RSA -keysize 4096 -validity 36500 -dname "CN=Coffee Diary"`
   (the certificate is public inside every APK: no name, city or e-mail in `-dname`).
2. 1Password: a Document item "Coffee Diary — Android keystore" (the `.jks`) and a Login/Password item
   "Coffee Diary — Android release key" with password, alias `coffee-diary` and the SHA-256 fingerprint
   (`keytool -list -v -keystore coffee-diary-release.jks | grep SHA256`). Then delete the local `.jks`.
3. GitHub (from the repo folder, with `op` and `gh` signed in):
   `op document get "Coffee Diary — Android keystore" | base64 | gh secret set ANDROID_KEYSTORE_BASE64`;
   `op read "op://<vault>/Coffee Diary — Android release key/password" | gh secret set ANDROID_KEYSTORE_PASSWORD`
   (same value → `ANDROID_KEY_PASSWORD`; PKCS12 has one password); `gh secret set ANDROID_KEY_ALIAS --body coffee-diary`;
   `gh variable set ANDROID_CERT_SHA256 --body "<fingerprint, colon-separated hex>"`.
4. Losing this key = installed apps can never be updated in place. 1Password is the source of truth; an
   extra offline encrypted copy is optional.

## 1. Dependencies, permissions, platform settings
- **No new Dart, Gradle or CocoaPods dependency** (ADR-0031/0032/0033). CI uses tools already on GitHub
  runners (`aapt2`, `zipalign`, `apksigner`, `readelf`, `shellcheck`, `gh`, `sha256sum`) plus
  `actions/setup-java` (JDK 17, first-party).
- **Android permissions unchanged**; ADR-0033 makes the list a CI gate.
- `android/app/src/main/AndroidManifest.xml`: activity `android:screenOrientation="portrait"` (RL7;
  Android 16 ignores it on large screens, which is fine); remove `android:roundIcon` if present; nothing else.
- `android/app/build.gradle.kts`: release `signingConfig` per §3.2; `ndk { debugSymbolLevel = "SYMBOL_TABLE" }`
  on release (Play's native-symbols warning); R8/resource shrinking stay as the Flutter plugin sets them
  (`isMinifyEnabled = true`, `isShrinkResources = true`, picks up `android/app/proguard-rules.pro` only if it
  exists). Add that file **only** for a class the release smoke test (§8 S4) proves stripped, one rule per
  finding with a comment.
- `ios/Runner/Info.plist`: `ITSAppUsesNonExemptEncryption` = false; `UISupportedInterfaceOrientations` =
  portrait only; remove the `~ipad` key; `CFBundleDisplayName` = `Coffee Diary`. Xcode project:
  `TARGETED_DEVICE_FAMILY = 1` (Runner, all configurations).
- `ios/Runner/PrivacyInfo.xcprivacy` (added to the Runner target): `NSPrivacyTracking` false, empty
  `NSPrivacyTrackingDomains` and `NSPrivacyCollectedDataTypes`; `NSPrivacyAccessedAPITypes` from an audit of
  our Swift files (M4–M7 channels): file timestamps (`C617.1`), `UserDefaults` (`CA92.1`), disk space
  (`E174.1`), boot time (`35F9.1`) — declare only categories the grep finds, list the grep in the PR.

## 2. Brand assets (ADR-0031) — `tool/brand/` (Sergio, mark by Dario)

### 2.1 Tool
- `tool/brand/png_writer.dart`: `Uint8List encodePng(Uint8List rgba, int width, int height, {bool alpha = true})`
  — 8-bit, color type 6 (RGBA) or 2 (RGB, alpha dropped after compositing on the paper color), filter 0 per
  row, `ZLibEncoder(level: 9)`, chunks IHDR/IDAT/IEND with M6's CRC-32 (import it from `lib/core/export/`;
  no second CRC).
- `tool/brand/brand_targets.dart`: the **list of outputs as data** — `BrandTarget(path, sizePx, kind, colors)`
  with `kind ∈ {iconFull, adaptiveForeground, monochrome, splashMark, featureGraphic}` — one loop renders
  them all (no per-file code).
- `tool/brand/render_brand_test.dart`: `flutter test tool/brand` renders every target with
  `PictureRecorder` → `toImage` → `toByteData(rawRgba)` → `encodePng` → writes the file; prints a table.

### 2.2 Outputs (committed)
| Target | Files |
|---|---|
| Android adaptive foreground (108 dp, mark in the 66 dp safe zone, transparent) | `android/app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher_foreground.png` (108/162/216/324/432 px) |
| Android monochrome (same geometry, single color, alpha) | `…/mipmap-*/ic_launcher_monochrome.png` |
| Android adaptive XML (hand-written) | `mipmap-anydpi-v26/ic_launcher.xml`: `<background android:drawable="@color/ic_launcher_background"/>` + foreground + `<monochrome>`; `values/ic_launcher_background.xml` = paper `#FAF7F2` |
| Legacy icons | **delete** `mipmap-*/ic_launcher.png` (minSdk 26 always uses the adaptive icon) |
| Android splash API 26–30 | `drawable-{m…xxx}hdpi/splash_mark.png` and `drawable-night-*/splash_mark.png` (96 dp); `drawable-v21/launch_background.xml` → move to `drawable/` (minSdk 26) with paper color + centered bitmap, `drawable-night/launch_background.xml` with `#16120F` |
| Android splash API 31+ | `values-v31/styles.xml` / `values-night-v31/styles.xml`: `android:windowSplashScreenBackground` paper / night (the system shows the launcher icon) |
| iOS icon | `ios/Runner/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png` (**RGB, no alpha**) + `Contents.json` single-size universal entry; delete the old per-size PNGs |
| iOS launch | `LaunchMark.imageset` (1x/2x/3x, any + dark), `LaunchBackground.colorset` (paper / `#16120F`), `LaunchScreen.storyboard`: background = named color, centered `LaunchMark` image view; remove `LaunchImage.imageset` |
| Play | `fastlane/metadata/android/en-US/images/icon.png` (512 × 512, RGBA) and `featureGraphic.png` (1024 × 500, RGB, mark on paper, no text) |

- Flutter's first frame already paints `surface` (same paper/night colors), so splash → app has no flash.
- AC: `aapt2 dump badging` shows the adaptive icon; Android 13 themed icons turn on with the monochrome layer;
  `plutil -lint` passes; `sips -g hasAlpha AppIcon-1024.png` → `no`; no PNG > 100 KB except the feature graphic.

## 3. Versions and signing (ADR-0032; Sergio)

### 3.1 Versions
- `pubspec.yaml` `version: X.Y.Z[-rc.N]+B`; `lib/core/export/app_version.dart` = `X.Y.Z[-rc.N]` (M6 test keeps
  them equal). `B` = 1 + the highest build number ever tagged (first: `1.0.0-rc.1+2`).
- `tool/release/check_version.sh <tag>`: tag matches `^v[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$` and equals
  `v<pubspec name>`; `app_version.dart` equal; `B` > `B` of the previous `v*` tag (`git show <tag>:pubspec.yaml`,
  skipped when none); `CHANGELOG.md` has `## [<name>] - YYYY-MM-DD`;
  `fastlane/metadata/android/{en-US,it-IT}/changelogs/<B>.txt` exist, non-empty, ≤ 500 chars; the tagged
  commit is an ancestor of `origin/main`.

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
    } }
}
```
A set path with a missing file or variable fails the build with a clear message (`.get()` / `require`).
- `.env.example` (committed): the four `CD_*` names with `op://<vault>/…` placeholder references and a comment:
  "copy to `.env.release` (git-ignored by `.env.*`), then `op run --env-file=.env.release -- flutter build apk …`;
  `CD_KEYSTORE_PATH` points to a file outside the repo (`op document get … --out-file`)".

## 4. Workflows and gates (ADR-0032, ADR-0033; Sergio)

### 4.1 Files — `.github/workflows/`
- `ci.yml`: add `workflow_call:`; no other change.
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
  tool/release/**, .github/workflows/**]` (Dart-only size growth is caught on `main`) and `push: branches: [main]` → `uses:
  ./.github/workflows/android-build.yml` with `signed: false`.
- `release.yml`: `on: push: tags: ['v*']` and `workflow_dispatch` (dry run: no tag checks, no publish);
  top-level `permissions: contents: read`; `concurrency: release-${{ github.ref }}` (never cancel). Jobs:
  `version` (checkout `fetch-depth: 0`, `check_version.sh`; on dispatch only pubspec ↔ `app_version.dart`, so the
  other jobs still run) → `ci` (`uses: ./…/ci.yml`),
  `android` (`uses: ./…/android-build.yml`, `signed: true`, `secrets: inherit`), `ios-check` (`macos-latest`,
  timeout 40: codegen + `flutter build ios --release --no-codesign`), `demo` (`flutter test
  tool/release/demo_data_test.dart` → artifact) → `publish` (needs all; tag only; `permissions: contents:
  write`): download artifacts → `sha256sum * > SHA256SUMS.txt` → `tool/release/release_notes.sh <name>` →
  `gh release create "$GITHUB_REF_NAME" dist/* --verify-tag --title "Coffee Diary <name>" --notes-file
  notes.md` (+ `--prerelease` when the name contains `-`), `GH_TOKEN: ${{ github.token }}`.

### 4.2 Scripts — `tool/release/` (bash, `set -euo pipefail`, shellcheck-clean)
- `check_android.sh` — ADR-0033 gates 1–5; picks the newest `$ANDROID_HOME/build-tools/*` (must be ≥ 35 for
  `zipalign -P 16`); writes a size table to `$GITHUB_STEP_SUMMARY` when set.
- `android_permissions.txt`, `size_budget.txt` — data files (ADR-0033); budgets filled from the M11 PR's
  `android.yml` run (S4).
- `collect_android.sh` — copies to `dist/`: `coffee-diary-<name>-<abi>.apk`, `coffee-diary-<name>.aab`,
  `coffee-diary-<name>-symbols.zip` (`build/symbols/` + R8 `mapping.txt`).
- `release_notes.sh <name>` — the CHANGELOG section of `<name>` (up to the next `## [`), then a fixed
  "Install" block (which APK to pick, "Verify: `sha256sum -c SHA256SUMS.txt`", certificate SHA-256 from
  `ANDROID_CERT_SHA256`, "Demo data: Settings → Backup & export → Import a backup").
- `check_version.sh` — §3.1.
- `demo_data_test.dart` — seeds an in-memory `AppDatabase` **through the repositories** (12 coffees from 10
  built-in origins + 1 custom, 16 bags, 3 grinders, 2 recipes, ~200 brews over 6 months on 6 methods, 150
  ratings with tags, a fixed seed and clock) and writes `build/demo/coffee-diary-demo.json` with M6's
  `ExportWriter` (a bare `data.json` is importable, E5). It follows every schema change for free.

## 5. About — `lib/features/settings/ui/` (Sergio; strings Dario)
- `settings_screen.dart`: last section `SectionHeader(settingsSectionAbout)` with a plain non-interactive
  `ListTile` `aboutVersion` (subtitle `appVersion`; an `ActionTile` without `onTap` would look disabled) and
  `ActionTile`s `aboutPrivacy` (navigates → `/settings/privacy`), `aboutLicenses` →
  `showLicensePage(context: context, applicationName: l10n.appTitle, applicationVersion: appVersion,
  applicationIcon: const CoffeeMark(size: 48))`.
- `privacy_screen.dart` (`/settings/privacy`, top-level route): `Scaffold` + `SingleChildScrollView` with
  `aboutPrivacyBody` split on blank lines into `Text` paragraphs (`bodyLarge`), padding `Spacing.m`.
- `lib/app/licenses.dart`: `void registerExtraLicenses()` called once in `main.dart`:
  `LicenseRegistry.addLicense` for "Google ML Kit Text Recognition" (ML Kit terms note; Android only, iOS uses
  Vision). It also calls M10's `registerMapLicense()` (Natural Earth, G8) and replaces M10's direct call, so
  `main.dart` has one licenses call. Dart packages' licenses are already included by Flutter.
- Strings (Dario, EN + IT): `settingsSectionAbout` ("About" / "Informazioni"), `aboutVersion` ("Version" /
  "Versione"), `aboutPrivacy` ("Privacy"), `aboutLicenses` ("Open-source licenses" / "Licenze open source"),
  `aboutPrivacyBody` (§6.4, paragraphs separated by a blank line).

## 6. Store and privacy material (Carlo files, Dario IT review)

### 6.1 Layout (fastlane metadata format; plain files, no fastlane dependency)
`fastlane/metadata/android/{en-US,it-IT}/{title.txt, short_description.txt, full_description.txt,
changelogs/<B>.txt}`, `en-US/images/{icon.png, featureGraphic.png}` (§2.2). Phone screenshots are made when
Play is chosen (Q2), from the demo data on an emulator, 6 per language. `check_version.sh` also enforces
title ≤ 30, short ≤ 80, full ≤ 4000 and changelog ≤ 500 characters.

### 6.2 Texts (draft; validate at final test)
- **Title:** `Coffee Diary` (EN and IT).
- **Short (EN):** Log, rate and track your coffees, bags and brews. Offline, no account.
- **Short (IT):** Registra e valuta caffè, sacchetti ed estrazioni. Offline, senza account.
- **Full (EN):**
  > Coffee Diary is a private notebook for home baristas. Log every brew, rate it and keep track of the coffee
  > you have left — all on your phone, without an account and without internet.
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
  > keep an automatic backup in iCloud Drive or Google Drive.
  > • Made for one hand: put the main buttons on the left, centre or right.
  > • Light and dark theme, English and Italian, metric units.
  > No ads, no tracking, no internet permission.
- **Full (IT):**
  > Coffee Diary è un quaderno privato per chi prepara il caffè a casa. Registra ogni estrazione, valutala e
  > tieni d’occhio quanto caffè ti resta — tutto sul telefono, senza account e senza internet.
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
  > altro telefono o tieni un backup automatico su iCloud Drive o Google Drive.
  > • Pensata per una mano sola: i pulsanti principali a sinistra, al centro o a destra.
  > • Tema chiaro e scuro, italiano e inglese, unità metriche.
  > Nessuna pubblicità, nessun tracciamento, nessun permesso internet.

### 6.3 Store forms (notes for whoever fills them; re-check the wording at submission)
- **Play Data safety:** collects no data, shares no data. Reasoning: OCR runs on the device; export, share and
  backup are user-initiated transfers to apps/places the user picks; no SDK sends anything (`INTERNET` absent,
  ADR-0033 gate). Permissions to explain if asked: `POST_NOTIFICATIONS` (rating reminder),
  `ACCESS_NETWORK_STATE` (from the OCR library; the app has no internet access).
- **Play:** no ads; app access: all features without login; target audience 18+; content rating questionnaire
  "no" to every content category, no user-to-user interaction.
- **App Store (later):** Privacy "Data Not Collected"; camera and photo-add usage strings exist (M7, M9);
  `ITSAppUsesNonExemptEncryption` = NO; privacy manifest §1.

### 6.4 Privacy text (in-app `aboutPrivacyBody` and the store policy page)
EN: "Coffee Diary keeps all your data on this device. There is no account, no advertising, no analytics and no
internet access: the app cannot send anything anywhere.\n\nLabel photos are read on the device and stored without
location or camera details.\n\nYour data leaves the device only when you choose to: when you share a card or an
export, save a file, or turn on the automatic backup to a place you pick (for example iCloud Drive or Google
Drive). Those services' own terms then apply.\n\nYour phone's own device backup may include the app's data.
Uninstalling the app deletes its data from the phone." IT: same meaning (Dario). Store page adds the contact
e-mail (Q4) and the date.

## 7. Release procedure → `docs/RELEASING.md` (Carlo writes it from this section)
1. All milestone PRs merged; `main` green (CI + `android.yml`).
2. Release PR `chore(release): <name>` by Carlo: pubspec `version`, `app_version.dart`, CHANGELOG: move
   `[Unreleased]` entries to `## [<name>] - <date>` (for `1.0.0`: a short "first final version" summary plus
   the changes since the last rc), Play `changelogs/<B>.txt` EN + IT. Rita reviews; squash-merge.
3. **With the owner's OK**, the coordinator tags the merge commit: `git tag -a v<name> -m "Coffee Diary <name>"`
   and `git push origin v<name>`. Never move or reuse a tag; a failed release = fix PR + next build number.
4. `release.yml` publishes; the coordinator downloads the arm64 APK, checks `sha256sum -c`, installs it over the
   previous release on a test device (data kept), opens each tab.
5. Optional dry run any time: Actions → Release → Run workflow (builds and signs, publishes nothing).

## 8. Tasks (order: D1 ∥ S1 → S2 → S3 → S4; Tommaso after S1/S2; Carlo in parallel)

**D1 — Dario:** final `CoffeeMark` geometry at icon sizes (16–1024 px; legible at 48 px; monochrome silhouette
readable), the splash-mark size, About/privacy strings EN + IT, IT review of §6.2, DESIGN.md "App icon and
splash" section. AC: renders from the tool reviewed by the coordinator; no hex outside `theme.dart`.

**S1 — Sergio (brand assets):** §2 tool and all outputs, native wiring, old icons removed. AC: §2.2 ACs; app
installs and shows the new icon/splash on an Android 8 emulator, an Android 14 emulator (themed icon on) and the
iOS simulator, light and dark.

**S2 — Sergio (app + platform settings):** §1 manifest/Info.plist/Xcode/privacy manifest, §3 versions and
signing, `.env.example`, §5 About + privacy page + licenses. AC: `flutter run --release` works locally without
any `CD_*` variable (debug key); with a throwaway keystore via env vars the APK is signed with it
(`apksigner verify --print-certs`).

**S3 — Sergio (CI):** §4 workflows and scripts. AC: a PR touching `android/` runs `android.yml` green and its
summary shows the size table; removing M7's `tools:node="remove"` line for `INTERNET` on a scratch branch fails the gate (record the run link in the PR, do not
merge it); `workflow_dispatch` dry run of `release.yml` green **after** the owner set the secrets (0.3).

**S4 — Sergio (first measurement + smoke):** fill `size_budget.txt` and `android_permissions.txt` from the
`android.yml` run (any permission beyond the initial list → stop, ask Arturo). Initial list = ADR-0033's plus
`VIBRATE  # F1 timer vibration (ADR-0034)` (F1 merged before `tool/release/` existed). Release-build smoke on a
real Android phone and the iOS simulator: every platform channel once (files: share/save/open/backup; photos:
camera + gallery; OCR; reminders; keep-awake; share card) — a `MissingPluginException`/`ClassNotFoundException`
means R8 stripped something → a `proguard-rules.pro` rule (§1). Results table in the PR.

**C — Carlo:** `fastlane/metadata/**` texts, `docs/RELEASING.md` (§7), ROADMAP/CHANGELOG, then the release
PR for `1.0.0-rc.1` after M11 merges.

**T — Tommaso:**
- `test/tool/png_writer_test.dart`: RGB and RGBA outputs decode with `instantiateImageCodec` to the same
  pixels; RGB has color type 2; CRC of IHDR correct.
- `test/core/ui/coffee_mark_test.dart` (exists from M9): add the brand targets' sizes from `brand_targets.dart`.
- `test/features/settings/about_test.dart`: About rows in EN/IT; version text = `appVersion`; privacy page
  scrolls at 360 × 640 with text scale 2; licenses page opens and contains "ML Kit".
- `test/app/orientation_test.dart` is **not** needed (native setting); instead `tool/release/check_android.sh`
  is exercised by S3's scratch-branch run.
- Demo data: `demo_data_test.dart` itself asserts the counts and that `Importer` accepts the file (merge into
  an empty DB → same counts).

## 9. First final version test (owner) — `v1.0.0-rc.1`
The coordinator copies this section into a GitHub issue "Final test — 1.0.0-rc.1". Tick what works; write
**OK** or what to change next to each decision. Expect 2–3 hours; it can be split over days.

**Setup**
- [ ] If an older test build is installed: Settings → Backup & export → Export backup (save it to Files/Drive),
  then uninstall it (a test build can't be updated by the release build). Import that backup later (step I).
- [ ] Android: open the GitHub Release on the phone (signed in to GitHub), download `…-arm64-v8a.apk`, allow
  "install unknown apps" for the browser, install. iPhone: the coordinator installs it from the Mac (RL3).
- [ ] Part A–H with **airplane mode on** (sharing and backup in I need it off).

**A. First launch, look and settings (M1, F1, M11)**
- [ ] Home-screen icon and name look right (also Android themed icons on, if your phone has them). Splash:
  no white flash in dark mode.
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
- [ ] Camera: a portrait photo comes out upright; iPhone: deny the camera once → dialog → Open Settings →
  allow → works; a HEIC photo from the iPhone gallery works.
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

**F. Share card (M9)** — airplane mode off for the last two checks
- [ ] Brew card (rated, with coffee photo), unrated brew card, bag-less brew card, coffee card: content,
  flags, Italian text, light and dark.
- [ ] Share to a chat app and (iPhone) "Save Image"; "Save to…" Files/Drive. The image is sharp (1080 × 1350).

**G. Statistics (M8)** — again after importing the demo data (step I) for enough history
- [ ] Stats tab: periods 12 weeks / 12 months / All; summary tiles; consumption (grams/brews, tap a bar);
  average score by coffee/method/origin/roaster; brew times; spending. Spot-check one coffee's brew count and
  average by hand. Log or delete a brew: the tab updates at once.

**H. Origins map (M10)**
- [ ] Origins card in Stats → map page: brewed countries in green shades, small countries as dots, pinch and
  double-tap zoom, tap a country → its coffees; custom origins listed under the map; works offline.
  Coastlines look acceptable when zoomed in (if not: more detailed map data, ADR-0027).

**I. Data (M6)** — airplane mode off
- [ ] Export backup → Share and Save to…; export CSV → open in Numbers/Sheets/Excel (accents, notes with
  commas stay in one cell).
- [ ] Import your old backup (setup) with Merge. Then download `coffee-diary-demo.json` from the Release,
  import it with **Replace**, look at Stats and Map (G, H), then **Undo the last import** — your data is back.
- [ ] Automatic backup (F1, ADR-0036): iPhone — pick a folder (iCloud Drive), a "Coffee Diary" folder appears
  inside; Android — the Google Drive option (one file) and the Folder option (a "Coffee Diary" folder); log a brew →
  the backup updates within minutes; delete the backup file/folder → red "Can't reach" status → choose again.
- [ ] Cross-phone (if both): export on one, Merge on the other.

**J. Privacy, size, robustness**
- [ ] Android: Settings → Apps → Coffee Diary → Permissions: only Notifications (and nothing about network;
  vibration is a no-prompt permission, F1);
  storage size reasonable (expect ~40–60 MB installed with data).
- [ ] Large system font size: Diary, brew form, rating, settings stay usable (the share card ignores it by design).
- [ ] Optional: TalkBack/VoiceOver reads the Stats tiles and the map's country list.
- [ ] With ~200 demo brews: app start under ~2 s, diary scroll smooth.
- [ ] Kill the app (swipe away) while the timer runs: known limitation B17 (the timer is lost) — acceptable?
- [ ] Restart the phone with a pending reminder → it still arrives (Android: after opening the app, R15).
- [ ] Install the next rc over this one (when it comes): data kept.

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
- F1 (`f1-owner-feedback.md` §0, §10 — already verified once on the A142 before the F1 merge; re-check only
  what changed since): OF1 nav order by handedness · OF2–OF5 grinder clicks/RPM and sliders · OF6 origin order ·
  OF7 sheets apply on dismiss · OF8 price per kg · OF9 edit-times order and splits · OF10 timeline strip ·
  OF11 timer sound/vibration with touch sounds off, muted in silent mode · OF13 backup location.
- M6 (`m6-export.md` §0): E1 Settings → Backup & export · E2 Share/Save first · E3 file names · E4 CSV format ·
  E5 import sheet · E6 merge rules · E7 replace incl. settings · E8 all-or-nothing · E9 undo · E10 backup off by
  default, location · E11 when · E12 one rolling file · E13 location lost · E14 photos in backup (now included).
- M7 (`m7-photo-ocr.md` §0): O1 one photo · O2 entry points · O3 camera/gallery asked · O4 new vs saved coffee ·
  O5 review chips · O6 new values · O7 up to 3 sides · O8 all text collapsed · O9 1600 px, no location ·
  O10 where photos show · O11 no brew photos · O12 label languages · O13 Android size (+6 MB download) ·
  O14 camera denied · O15 remove photo · O16 no internet permission.
- M8 (`m8-stats.md` §0): ST1 Stats = 4th tab · ST2 period bar at the bottom · ST3 local calendar, week start ·
  ST4 summary tiles · ST5 consumption chart · ST6 average-score groups · ST7 brew-time rows · ST8 spending, no
  currency · ST9 empty states · ST10 units (kg from 1,000 g) · ST11 live updates · ST12 what is left out (diary
  search later).
- M9 (`m9-share-card.md` §0): SC1 entry points · SC2 preview options · SC3 4:5 format · SC4 brew card content ·
  SC5 coffee card content · SC6 emoji flags · SC7 unrated card · SC8 long text · SC9 language · SC10 footer ·
  SC11 file name · SC12 gallery via share sheet · SC13 brand mark.
- M10 (`m10-origins-map.md` §0): G1 Origins card in Stats · G2 colour = brews, 5 steps · G3 same period ·
  G4 tap a country · G5 list under the map · G6 dots for small countries · G7 zoom gestures · G8 map data credit ·
  G9 custom origins not on the map.
- M11 (§0.1): RL1 version names · RL2 Android install · RL3 iOS install · RL4 icon/splash · RL5 name · RL6 About ·
  RL7 portrait only · RL8 OS backup on · RL9 release files · RL10 store texts/category/audience · RL11 privacy ·
  RL12 notes language.
- Owner questions Q1–Q5 (§0.2): answer when ready.

**After the test:** the coordinator turns every "change" into a fix PR (or, for a decision, a spec/ADR update by
Arturo), validated decisions are recorded in PRODUCT.md with your approval, `rc.N+1` is released, and you
re-check only the changed items. Then `1.0.0`.

## 10. Definition of done
- CI green; `flutter analyze` 0; `dart format` clean; `android.yml` green with gates; release dry run green.
- No new dependency; permissions unchanged; arm64 APK within budget; 16 KB check passes; `targetSdkVersion` in
  `aapt2 dump badging` ≥ Play's current minimum (record both numbers in the PR).
- Icon/splash verified on Android 8, Android 14 and iOS simulator (screenshots in the PR, light + dark).
- S4 smoke table complete; no secret, keystore or `.env.release` in `git status` / history of the branch.
- The doc updates in §12 are applied on the branch; CHANGELOG has the M11 entry; ROADMAP shows M11 done.
- Rita's checklist passes. Then: owner one-time actions (0.3) → release PR → tag `v1.0.0-rc.1` → §9 issue.

## 11. Deferred (not M11)
- Play upload automation, screenshots, Play App Signing enrolment, developer verification registration (Q2).
- iOS signing in CI and TestFlight (Q3, new ADR); iPad layouts.
- F-Droid / IzzyOnDroid (ML Kit is non-free; would need the OCR behind a build flavor).
- In-app "What's new"; crash reporting (never without an ADR: it needs `INTERNET`).

## 12. Doc updates to apply (on the M11 branch)
- **ARCHITECTURE.md** (Arturo/Sergio): new section "Build and release": versioning `X.Y.Z[-rc.N]+B` (B = versionCode
  for every APK/AAB, ADR-0032), signing via `CD_*` env vars (1Password → CI secrets), workflows
  (`ci.yml`, `android.yml`, `android-build.yml`, `release.yml`), gates (ADR-0033), brand assets from
  `paintCoffeeMark` via `tool/brand` (ADR-0031). Layout: `tool/brand/`, `tool/release/`, `fastlane/metadata/`.
  Offline policy: "The Android release build's permissions are an allowlist checked in CI; `INTERNET` is never
  allowed (ADR-0033)."
- **AGENTS.md**: map table gets `docs/RELEASING.md` (owner Carlo).
- **CONVENTIONS.md** (Rita), Git: replace "`0.x` until first public release" with "`1.0.0` = first final version
  signed off by the owner; pre-releases `-rc.N`; build number +1 per tag, never reused (ADR-0032)"; "tags are
  created by the coordinator with the owner's OK and never moved"; "a new Android permission or a size-budget
  raise needs a reason in the PR (ADR-0033)"; "third-party actions in release workflows are pinned by SHA".
- **TESTING.md** (Tommaso): "release smoke on a device with a release build before each tag (R8)"; "the final-test
  checklist lives in `docs/specs/m11-release.md` §9; later releases reuse its sections for changed areas".
- **DESIGN.md** (Dario, in D1): "App icon and splash" (mark, safe zone, monochrome, splash colors, portrait only).
- **PRODUCT.md** (owner approval): after the final test, "Platforms and distribution" gets the chosen channels
  (Q2, Q3), the license (Q1), portrait/iPhone-only (RL7) and the validated RL-decisions.
- **ROADMAP.md** (Carlo): M11 status; open questions → Q1–Q5; "Release signing keys stored in 1Password" →
  done once 0.3 is complete; add "Android developer verification registration before 2027 (ADR-0032)".
- **README.md** (Carlo): "Install" (Releases page, which APK, checksum), "Releasing" → `docs/RELEASING.md`;
  license line after Q1.
- **CHANGELOG.md** (Carlo): M11 entry; then the `1.0.0-rc.1` section in the release PR.
