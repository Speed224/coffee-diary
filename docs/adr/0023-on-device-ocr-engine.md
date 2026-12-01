# ADR-0023: On-device OCR — bundled ML Kit (Android) and Apple Vision (iOS) behind our own channel

- Status: Accepted · 2026-11-30 (to be implemented in M7). No-`INTERNET` mechanism superseded by ADR-0037
- Replaces the *planned* `google_mlkit_text_recognition` entry in ARCHITECTURE (never added).
- Same pattern as ADR-0014/0017/0019/0022: a small channel of ours, `coffee_diary/ocr`.

## Context
F7: text recognition on a bag photo prefills the coffee form. Golden rule 1 (non-negotiable) and the owner
require it to work **fully offline**, from the first launch, also on phones without Google Play services
(APK from GitHub Releases). Rule 3 and the owner ask to stay light. Labels are in Latin script (EN, IT, ES,
PT, FR, DE); non-Latin scripts are out of scope. Android has no system OCR API; iOS has Vision.

## Measured size (2026-11-30, Flutter 3.50.1, empty app, minSdk 26, release, R8)
| Build | Without OCR | With `com.google.mlkit:text-recognition:16.0.1` | Delta |
|---|---|---|---|
| APK arm64-v8a (`--split-per-abi`) | 15.0 MB | 28.0 MB | **+13.0 MB** |
| APK armeabi-v7a | 12.5 MB | 21.2 MB | +8.7 MB |
| APK x86_64 | 16.3 MB | 29.8 MB | +13.5 MB |
| Universal APK (3 ABIs; Flutter already filters x86) | ≈ 41 MB (sum of the splits' libs) | 74.5 MB | ≈ +33 MB |

arm64 delta = `libmlkit_google_ocr_pipeline.so` 10.55 MB (stored uncompressed, as AGP does for minSdk ≥ 23)
+ models 1.21 MB + dex/resources ~0.6 MB. The `.so` deflates to ~4.4 MB, so a Play (AAB) download grows by
≈ **6 MB** and the installed app by ≈ **13 MB**. The unbundled variant
(`com.google.android.gms:play-services-mlkit-text-recognition`) is documented at ~260 KB per ABI.
ML Kit's transitive `datatransport` (Firelog diagnostics) merges **`INTERNET`** and `ACCESS_NETWORK_STATE`
into the release manifest; today the release app has no `INTERNET` permission.

## Options (Android)
- **A. `google_mlkit_text_recognition` plugin 1.0.x.** Android = the same bundled Latin model. On iOS it
  ships Google's ML Kit (SPM) with `-ObjC -all_load` linker flags and a resources bundle — megabytes on iOS
  for something Vision does for free — plus `google_mlkit_commons`. Rejected.
- **B. Unbundled ML Kit via Google Play services** in our channel. +~0.8 MB. The model is downloaded by
  Play services (at install with the `com.google.mlkit.vision.DEPENDENCIES` meta-data, else on first
  use; "requests before the download finishes return no results"). No OCR without Play services or
  before that download → **breaks rule 1**. Rejected as default; kept as a one-line fallback.
- **C. Bundled ML Kit Latin in our channel. (chosen)** Works offline from the first launch and without Play
  services. Costs the size above.
- **D. Tesseract (`tesseract4android` + traineddata).** Several MB native per ABI plus several MB per
  language model (not measured), clearly worse on curved, glossy, stylised bag labels, needs preprocessing. Rejected.

## Options (iOS)
- **Apple Vision `VNRecognizeTextRequest` (chosen).** System framework: no size, no permission, on-device,
  `.accurate` level, languages en/it/es/pt/fr/de (iOS 15 revision 2), automatic language detection on
  iOS 16+. ~80 lines of Swift.

## Decision
- `lib/core/platform/text_recognizer.dart`: `TextRecognizer` interface (`recognize(path, maxEdge)` →
  lines with text, optional confidence and a box normalized to the upright image; `release()`),
  `ChannelTextRecognizer` on `coffee_diary/ocr`, `textRecognizerProvider` (overridable in tests).
- Android: `implementation("com.google.mlkit:text-recognition:16.0.1")` in `android/app`, client created
  lazily and closed by `release()`; input = our own oriented bitmap (long edge ≤ 2560 px, ADR-0022
  loader). iOS: Vision on a background queue with the same loader.
- **No network for diagnostics:** the main manifest removes `INTERNET`
  (`<uses-permission android:name="android.permission.INTERNET" tools:node="remove"/>`). Debug/profile
  manifests keep theirs (Flutter tooling needs it; higher merge priority). `ACCESS_NETWORK_STATE` stays
  (normal permission; the transport's job scheduler may need it). ML Kit's queued diagnostics then fail to
  upload and expire on the device. Verified on the probe build with `aapt2 dump permissions`: release
  lists only `ACCESS_NETWORK_STATE`, debug still has `INTERNET`.
- Releases (M11): Play = AAB (per-ABI delivery); GitHub = `--split-per-abi` APKs, no universal APK. Note: a
  non-split `--target-platform android-arm64` APK still carries ML Kit's armeabi-v7a and x86_64 libraries
  (46.5 MB on the probe), so only split APKs or the AAB are acceptable.
- **Fallback if the owner rejects the size:** swap the Gradle line for the unbundled artifact (same Java
  API) and add the `DEPENDENCIES=ocr` meta-data; Dart and Kotlin unchanged; the app then reports
  "text recognition not available yet" when the model is missing. Needs a superseding ADR.

## Consequences
- Android app +6 MB download / +13 MB installed (arm64); iOS +0 (own Swift only).
- The release app has **no `INTERNET` permission**: an OS-enforced proof of the offline policy. A later
  online feature must supersede this ADR.
- ML Kit is a closed-source Google binary under the ML Kit Terms; relevant if the repo is published under
  an open-source license or submitted to F-Droid (ROADMAP open question).
- `MlKitInitProvider` runs at app start (a few ms); remove it and call `MlKit.initialize` lazily only if
  startup is measurably slower.

## Notes
- **2026-11-30 (M7 review, coordinator decision):** the merged release manifest of the real app keeps ML Kit
  datatransport's `JobInfoSchedulerService` and `AlarmManagerSchedulerBroadcastReceiver` plus
  `ACCESS_NETWORK_STATE`. **Kept on purpose:** ML Kit schedules its diagnostics upload through them, and
  removing them (`tools:node="remove"`) risks crashes inside closed ML Kit code when it schedules or fires a
  job. Cost: occasional wasted wakeups when the scheduler retries an upload that cannot happen. **No data leaves
  the device:** the release app has no `INTERNET` permission, so the OS denies every socket; queued events
  expire locally. Revisit (lazy `MlKit.initialize`, or a superseding ADR) only if battery or startup measurements
  show a real cost.
- **2026-11-30 (M7, measured on the final branch):** arm64 release split APK 22,087,235 → 35,457,199 bytes
  (+13.37 MB), within the M7 budget of 14 MB (0.63 MB headroom); same order as the probe above.
