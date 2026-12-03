# M7 — Coffee photo + on-device OCR prefill (spec)

Owner: **Arturo** · F7 (and the F2 "photo" field) · Branch `feat/m7-photo-ocr` (off `main` after M6 is merged) ·
ADR-0008 (catalog), ADR-0010 (row JSON), ADR-0019 (files channel, FileProvider), ADR-0020 (import),
**ADR-0022** (capture/normalize channel, immutable photo files), **ADR-0023** (bundled ML Kit on Android,
Vision on iOS, no `INTERNET`), **ADR-0024** (catalog-driven label parsing + review).

Assumes M3–M6 landed as in their specs: schema **v5**, the M6 export registry (`exportTables`,
`photoColumns = []`, ZIP whitelist `^photos/[A-Za-z0-9_-]{1,64}\.(jpg|jpeg|png)$`, `maxPhotoBytes`,
`exportSteps`, `ImportReader`/`Importer`/`DataTransfer`), the photo slot of [m6 §2.5](m6-export.md#25-photos-slot-designed-now-implemented-in-m7),
M6's `runWithProgress`, `ActionTile`, `path_provider` (direct), and M3's `ChipsField`, `showPickSheet`.

Goal: the user photographs a coffee bag (or picks a photo); the photo becomes the coffee's photo; the label
is read on the device and the coffee form is prefilled — roaster, name, origin, process, roast level,
varieties, flavor notes, region, farm — after a quick review. Fully offline, no account, no new Dart
dependency.

## 0. Product decisions (owner delegated until the first final version)
Each item is a **Coordinator decision — validate at final test**.

| # | Decision |
|---|---|
| O1 | **One photo per coffee** (normally the bag front). Extra sides (back label) are used only for reading and are not kept. |
| O2 | **Entry points:** (a) Stock tab: a small camera button above "Add coffee", same handed side, "Add coffee from photo"; (b) the photo area at the top of the coffee form (new and edit). No new tab. |
| O3 | **Camera or gallery** is asked each time (sheet "Take a photo" / "Choose from gallery"). |
| O4 | **New coffee:** adding a photo reads the label and opens the review at once. **Saved coffee:** changing the photo only changes the photo; "Read the label" is in the photo menu. |
| O5 | **Review screen** ("Check the label"): one row of chips per form field, in form order. Confident values for fields still empty are preselected. Selected chips go into the form: single-value fields are replaced, multi-value fields (varieties, flavors) are added to. Nothing is saved until the form's Save. Close = keep the photo, fill nothing. |
| O6 | **Unknown values** next to a field word ("Variety: Wolisho") appear as "new value" chips (+ icon), not preselected; picking one creates the custom value when the form is filled. An unknown value on an origin line goes to Region. |
| O7 | **Up to 3 sides per reading** ("Add another side"); the first photo stays the coffee photo. |
| O8 | **"All text read"** is shown collapsed, with a switch "Add this text to the notes" (off by default). |
| O9 | **Stored photo:** long edge 1600 px, JPEG quality 85 (≈ 0.2–0.5 MB); orientation fixed; **location, camera model and date removed**. |
| O10 | **Where photos show:** coffee detail (top, tap = full screen with pinch zoom) and a small thumbnail on Stock cards. Brew screens and pickers: no photo. |
| O11 | **Brew photos are not in M7** (the design allows them later with one column). |
| O12 | **Label languages:** Latin-script labels; field words understood in EN, IT, ES, PT, FR, DE. Non-Latin scripts are not read. |
| O13 | **Android size:** offline OCR adds ≈ 6 MB to the Play download and ≈ 13 MB installed (measured, ADR-0023); it works in airplane mode and without Google Play services. iOS: no size change. |
| O14 | **Camera access denied (iOS):** a dialog explains it, with "Open Settings"; the gallery still works. |
| O15 | **Remove photo** is in the photo menu; the file is deleted after Save. |
| O16 | **No internet permission** in the Android release app (diagnostics of the OCR library can never be sent). |

## 1. Dependencies, permissions, size
- **No new Dart dependency.** `path_provider` is already direct (M6).
- **Android:** `implementation("com.google.mlkit:text-recognition:16.0.1")` in `android/app/build.gradle.kts`
  (bundled Latin model, ADR-0023). No Flutter plugin. Main manifest: `xmlns:tools` +
  `<uses-permission android:name="android.permission.INTERNET" tools:node="remove"/>`. No `CAMERA`, no
  storage/media permission. M6's `res/xml/file_paths.xml` gains `<cache-path name="captures" path="captures/"/>`.
- **iOS:** `NSCameraUsageDescription` in `Info.plist`; `CFBundleLocalizations` = `en`, `it` (if not already
  there); `ios/Runner/en.lproj/InfoPlist.strings` and `it.lproj/InfoPlist.strings` (added to the Runner target)
  with the localized camera text (§6). No photo-library key (PHPicker needs none). Frameworks: Vision,
  PhotosUI, ImageIO, AVFoundation (system).
- **Size budget (AC):** arm64 split APK grows by ≤ 14 MB and the AAB download (bundletool `get-size total`,
  arm64 device spec) by ≤ 7 MB versus `main`; iOS IPA by ≤ 0.3 MB. Over budget → stop and report.
  **Measured (S2, 2026-11-30):** arm64 release split APK **22.1 → 35.1 MB (+13.0 MB)** with bundled ML Kit —
  within budget and equal to the ADR-0023 probe. AAB download and IPA deltas: still to measure for the PR table.
  **Measured (final M7 branch, 2026-11-30):** arm64 release split APK **22,087,235 → 35,457,199 bytes
  (+13,369,964 B ≈ +13.37 MB)** versus `main`; budget 14 MB → **0.63 MB headroom**. Any further Android native
  growth in M7 must be measured against this headroom before merge.
- **Permission AC:** `aapt2 dump permissions` on the release APK lists no `INTERNET` and no `CAMERA`; the debug
  APK still has `INTERNET`. **Verified (S2):** the release APK has no `INTERNET` (only `ACCESS_NETWORK_STATE`,
  merged by ML Kit's `datatransport`); debug keeps `INTERNET`.
  **Coordinator decision (Rita M7 review, 2026-11-30):** the merged release manifest also keeps datatransport's
  `JobInfoSchedulerService` and `AlarmManagerSchedulerBroadcastReceiver`. They stay: removing scheduler
  components with `tools:node="remove"` risks crashes inside closed ML Kit code. Cost = occasional wasted
  wakeups; no data leaves the device because there is no `INTERNET` permission (ADR-0023 note, ADR-0033 §1).

## 2. Data and storage (Sergio)

### 2.1 Schema v6 — `lib/core/db/`
- `tables/coffees_table.dart`: `TextColumn get photoPath => text().nullable()();` — relative path
  `photos/<uuid>.jpg` (ADR-0022), doc comment says so.
- `app_database.dart`: `schemaVersion => 6`; `from5To6: (m, schema) async => m.addColumn(schema.coffees,
  schema.coffees.photoPath)`. Run `dart run drift_dev make-migrations`; commit `drift_schema_v6.json`, steps,
  `test/drift/**`. CI drift step unchanged.

### 2.2 Photo files — `lib/core/photos/`
```dart
// photo_store.dart
/// Photo files under `<documents>/photos/`, addressed by relative paths (ADR-0022).
class PhotoStore {
  PhotoStore(Directory documents);
  /// Same pattern as the M6 ZIP whitelist; the only accepted `photoPath` shape.
  static final RegExp pathPattern = RegExp(r'^photos/[A-Za-z0-9_-]{1,64}\.(jpg|jpeg|png)$');
  Directory get dir;
  File fileOf(String relPath);          // ArgumentError unless pathPattern
  String newPath();                     // 'photos/<newId()>.jpg' (file not created), pinned
  void unpin(String relPath);
  bool isPinned(String relPath);
  Future<bool> exists(String? relPath); // false for null / bad pattern
  Future<void> delete(String relPath);  // ignores a missing file; unpins
}
// photo_janitor.dart
/// Deletes photo files no row references (ADR-0022 §4).
class PhotoJanitor {
  PhotoJanitor(AppDatabase db, PhotoStore store, {Directory? captures});
  Future<Set<String>> referenced();     // union over photoColumns (M6 registry), one query per column
  Future<void> release(String? relPath);// after a commit: delete when unreferenced and unpinned
  Future<int> sweep();                  // unreferenced+unpinned files, photos/.staging-*/, captures/*
}
// photo_providers.dart
final photoStoreProvider = Provider<PhotoStore>((ref) => throw UnimplementedError('override in main'));
final photoJanitorProvider = Provider<PhotoJanitor>(...);   // db + store + <temp>/captures
final capturesDirProvider = Provider<Directory>(...);       // overridden in main and tests
```
- **S2 contract:** the captures directory is exactly `<getTemporaryDirectory()>/captures` (Android:
  `cacheDir/captures`, the only cache path in `file_paths.xml`; iOS: the caches directory). The Android
  channel refuses any other `dir` with `bad_args`, which Dart maps to `PhotoProblem.failed` — so
  `capturesDirProvider` must never point elsewhere (tests use the fake, not the channel).
- `main.dart`: resolve `getApplicationDocumentsDirectory()` and `getTemporaryDirectory()` before `runApp`,
  override `photoStoreProvider` and `capturesDirProvider`; after `runApp`, `unawaited(janitor.sweep())`.
- `sweep` only touches names matching `pathPattern` (and `.staging-*` folders) inside `photos/`; it never
  follows links. Errors are logged with `debugPrint` and ignored (best effort).
- Pinning is in memory only: a form's not-yet-saved photo must survive a sweep triggered by an import.

### 2.3 Coffees — `lib/features/stock/data/coffees_repository.dart`
- `CoffeeDraft` gains `final String? photoPath` (null = no photo). `_checked`: null or `PhotoStore.pathPattern`
  else `ArgumentError`.
- `CoffeesRepository(..., {PhotoJanitor? photos})` (provider passes it; tests may omit). `create` stores it;
  `update` stores it and, **after the transaction commits**, `photos.release(old)` when it changed; `delete`
  releases the coffee's photo after commit. A failed transaction deletes nothing.

### 2.4 Export / import — implements [m6 §2.5](m6-export.md#25-photos-slot-designed-now-implemented-in-m7) in `lib/core/export/`
- `export_tables.dart`: `class PhotoColumn { const PhotoColumn({required this.tableKey, required this.jsonKey}); }`;
  `const photoColumns = [PhotoColumn(tableKey: 'coffees', jsonKey: 'photoPath')]`. Resolution to SQL goes
  through `exportTables` + drift column metadata (no table/column literals elsewhere). **AC:** a test fails
  when any drift column named `photo_path` is not in `photoColumns`.
- `exportSteps[5] = _same` (a v5 row has no `photoPath` = null). `data.json.schemaVersion` = 6.
- **Writer:** gets the `PhotoStore`; for photo columns a value whose file is missing is written as `null`
  (`PhotoStore.exists`); returns the set of photo paths written. `DataTransfer.buildBackup` adds each as a
  **stored** entry `photos/<name>` (sorted by name, streamed from disk) after `data.json`.
- **Reader:** a bare `data.json` carries no photos → the normalizer sets every photo column to `null`.
  **Bare-file merge (coordinator decision, Rita M7 review, 2026-11-30):** in a **merge** of a bare `data.json`,
  a row the file wins keeps the device row's current photo columns (`photoPath`), so a merge never drops a
  device photo; rows new to the device get `null`. A **replace** from a bare file still sets every photo column
  to `null` (the sweep then removes the unreferenced files; Undo restores them). Photo columns come from
  `photoColumns` (no per-table code). In a ZIP: a non-null value
  not matching `pathPattern` → `invalidData`; no matching entry → `brokenReference`; entry larger than
  `maxPhotoBytes` → `tooLarge`. `ImportPlan` keeps the ZIP path and the referenced entry names.
- **Importer:** before the transaction, extract every referenced entry (CRC- and size-checked) into
  `<documents>/photos/.staging-<epochMs>/`; the first bytes must be JPEG `FF D8 FF` or PNG `89 50 4E 47`
  (else `invalidData`, table `photos`, row = name). Transaction as in M6. After commit: for every photo path
  of the rows written (replace: all; merge: winners), move the staged file to `photos/<name>` unless that
  file exists (immutable: same name = same photo); delete the staging folder; `janitor.sweep()` — **after
  every import**, not only replace. Any failure before commit: delete staging, DB untouched (M6 rule).
- The undo snapshot (`DataTransfer`) is a normal backup, so it contains the photos; undo restores them.
- CSV: no photo column.

## 3. Platform channels (Sergio; ADR-0022, ADR-0023)

### 3.1 Dart — `lib/core/platform/photo_capture.dart`, `lib/core/platform/text_recognizer.dart`
```dart
enum PhotoSource { camera, gallery }
/// Image sizes for stored photos and OCR input (ADR-0022, ADR-0023).
abstract final class PhotoSpec {
  static const int storedMaxEdge = 1600; static const int storedQuality = 85; static const int ocrMaxEdge = 2560;
}
enum PhotoProblem { cameraDenied, noCamera, unreadable, busy, failed }
class PhotoException implements Exception { const PhotoException(this.problem); final PhotoProblem problem; }
abstract interface class PhotoCapture {
  /// Copies the captured or picked image into [dir]; null = cancelled. Throws [PhotoException].
  Future<File?> capture(PhotoSource source, {required Directory dir});
  /// Writes [src] to [dest] upright, ≤ [maxEdge] px, JPEG [quality], without any metadata.
  Future<void> normalize(File src, File dest, {int maxEdge = PhotoSpec.storedMaxEdge, int quality = PhotoSpec.storedQuality});
  Future<void> openAppSettings();
}
class ChannelPhotoCapture implements PhotoCapture { … }   // MethodChannel('coffee_diary/photos')
final photoCaptureProvider = Provider<PhotoCapture>((ref) => const ChannelPhotoCapture());

/// One recognized line; the box is a fraction (0–1) of the upright image, origin top-left.
class OcrLine {
  const OcrLine({required this.text, required this.left, required this.top, required this.width,
    required this.height, this.confidence});
  final String text; final double left, top, width, height; final double? confidence;
  factory OcrLine.fromJson(Map<String, Object?> json); Map<String, Object?> toJson();
}
/// The lines of one image, top to bottom then left to right.
class OcrPage { const OcrPage(this.lines); final List<OcrLine> lines; /* fromJson/toJson (a JSON list) */ }
class OcrException implements Exception { const OcrException(this.code); final String code; } // unreadable | failed
abstract interface class TextRecognizer {
  Future<OcrPage> recognize(String path, {int maxEdge = PhotoSpec.ocrMaxEdge}); // throws OcrException
  Future<void> release();   // frees the engine; safe to call twice
}
class ChannelTextRecognizer implements TextRecognizer { … }  // MethodChannel('coffee_diary/ocr')
final textRecognizerProvider = Provider<TextRecognizer>((ref) => const ChannelTextRecognizer());
```
- Method names = Dart names; args `{source, dir}`, `{src, dest, maxEdge, quality}`, `{path, maxEdge}`.
  `capture` returns a path or null; `recognize` returns `{lines: [{text, left, top, width, height,
  confidence?}]}`. Error codes = `PhotoProblem` names / `unreadable`, `failed`; anything else → `failed`.
  `MissingPluginException` is not swallowed (user-visible actions, as ADR-0019).
- `OcrPage.fromJson` sorts lines by `top`, then `left`, clamps boxes to 0–1 and drops blank texts.
- **S2/S3 contract:** `OcrLine` and `OcrPage` live in `lib/core/platform/ocr_page.dart` (pure Dart, no Flutter
  import) and `text_recognizer.dart` re-exports it, so the pure parser (`features/scan/data/label_*`) imports
  `ocr_page.dart` and never `flutter/services`. Callers of the recognizer keep importing `text_recognizer.dart`.

### 3.2 Android — `MainActivity.kt` registers `PhotosChannel.kt` (~200 lines), `OcrChannel.kt` (~80), `ImageLoader.kt` (~70)
- **Activity results:** M6's `FilesChannel` already handles `onActivityResult`; route results by request
  code through one small dispatcher in `MainActivity` (extract it now — second user). One pending request
  per channel (else `busy`).
- `capture(camera)`: `ACTION_IMAGE_CAPTURE` with `EXTRA_OUTPUT` = `FileProvider` URI of
  `<dir>/<uuid>.jpg` (`dir` must canonicalize to `cacheDir/captures`, else `bad_args`; checked for camera and
  gallery), `FLAG_GRANT_WRITE_URI_PERMISSION` and `ClipData`;
  `ActivityNotFoundException` → `noCamera`; OK and non-empty file → path; else delete the file, `null`.
- `capture(gallery)`: `MediaStore.ACTION_PICK_IMAGES` when available (API 33+, or SDK extension R ≥ 2),
  else `ACTION_OPEN_DOCUMENT` + `CATEGORY_OPENABLE`, type `image/*` → copy the stream to `<dir>/<uuid>.img`
  on a background executor → path.
- `ImageLoader.loadUpright(path, maxEdge): Bitmap`: bounds-only decode → `inSampleSize` (largest power of 2
  keeping the long edge ≥ `maxEdge`) → decode → exact scale to ≤ `maxEdge` (filtered) → rotate/flip per
  `android.media.ExifInterface` orientation. Decode failure (`null` bitmap) → `unreadable`. HEIF works on
  API 28+; older devices → `unreadable`.
- `normalize`: `loadUpright` → `Bitmap.compress(JPEG, quality)` to `dest.tmp` → rename to `dest`. The output
  has **no EXIF segment** (Android writes none).
- `recognize`: lazy `TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)`;
  `InputImage.fromBitmap(loadUpright(path, maxEdge), 0)`; map every block's lines (`boundingBox` / bitmap
  size, `confidence`). `release()` closes the client. All work off the main thread; replies on the main thread.

### 3.3 iOS — `AppDelegate.swift` registers `PhotosChannel.swift` (~200 lines), `OcrChannel.swift` (~80), `ImageLoader.swift` (~40)
- Channels on `engineBridge.applicationRegistrar.messenger()` in `didInitializeImplicitFlutterEngine`;
  present from the top-most view controller (as M6).
- `capture(camera)`: `UIImagePickerController.isSourceTypeAvailable(.camera)` false → `noCamera`;
  `AVCaptureDevice.authorizationStatus(for: .video)` `.denied`/`.restricted` → `cameraDenied`; else present
  `UIImagePickerController(sourceType: .camera)`; write `info[.originalImage]` as JPEG (0.95) to
  `<dir>/<uuid>.jpg`; cancel → `nil`.
- `capture(gallery)`: `PHPickerViewController` (`.images`, `selectionLimit = 1`) →
  `loadFileRepresentation(forTypeIdentifier: UTType.image.identifier)` → copy to `<dir>/<uuid>.<ext>`.
- `ImageLoader.upright(url, maxEdge) -> CGImage`: `CGImageSourceCreateThumbnailAtIndex` with
  `kCGImageSourceCreateThumbnailFromImageAlways`, `kCGImageSourceCreateThumbnailWithTransform`,
  `kCGImageSourceThumbnailMaxPixelSize = maxEdge`. Failure → `unreadable`.
- `normalize`: `CGImageDestinationCreateWithURL(tmp, UTType.jpeg, 1)`; add the image with **only**
  `kCGImageDestinationLossyCompressionQuality` (no metadata dictionary); finalize; move to `dest`.
- `recognize`: `VNRecognizeTextRequest`, `.accurate`, `usesLanguageCorrection = true`,
  `recognitionLanguages` = the device's preferred language first, then `en-US, it-IT, es-ES, pt-BR, fr-FR,
  de-DE`, filtered by `supportedRecognitionLanguages()`; iOS 16+: `automaticallyDetectsLanguage = true`.
  `VNImageRequestHandler(cgImage: upright(path, maxEdge))` on a background queue; each observation's top
  candidate → line; box converted from Vision's bottom-left origin. `release()` is a no-op.
- `openAppSettings`: `UIApplication.openSettingsURLString` (Android: `ACTION_APPLICATION_DETAILS_SETTINGS`).

## 4. Reading the label — `lib/features/scan/data/` (pure Dart except `scan_service.dart`; ADR-0024)

### 4.1 Models — `scan_models.dart`
```dart
/// A coffee form field the scan can fill, in form order.
enum ScanField {
  roaster, name, origin(CatalogKind.origin), process(CatalogKind.process), roastLevel(CatalogKind.roastLevel),
  variety(CatalogKind.variety), flavor(CatalogKind.flavor), region, farm;
  const ScanField([this.kind]);
  final CatalogKind? kind;                      // null = text field
  bool get multiple => kind?.multiple ?? false;
}
/// One value the scan proposes. `itemId` null on a catalog field = a new custom value named [text].
class ScanSuggestion {
  const ScanSuggestion({required this.field, required this.text, this.itemId, required this.score});
  final ScanField field; final String text; final String? itemId; final double score; // 0–1
  bool get isNew => field.kind != null && itemId == null;
  String get key;                               // '<field>|<itemId or folded text>'; == / hashCode by key
}
class LabelScan {
  final List<ScanSuggestion> suggestions;       // grouped by ScanField order, best first
  final Set<String> preselected;                // keys
  final List<String> lines;                     // all text read, page order
}
/// What the coffee form passes to the review route (`extra`).
class ScanRequest {
  const ScanRequest({required this.images, this.filled = const {}});
  final List<String> images; final Set<ScanField> filled;   // images[0] = the coffee photo's source
}
class CoffeePrefill {
  final Map<ScanField, String> texts;           // roaster, name, region, farm
  final Map<CatalogKind, List<String>> itemIds; // new custom values already created
  final String? notes;                          // text to append
}
/// Single kinds: replaced when the prefill has a value; multi kinds: added, order kept, no duplicates.
Map<CatalogKind, List<String>> mergeItemIds(Map<CatalogKind, List<String>> current, CoffeePrefill p);
String appendNotes(String notes, String? extra);  // blank line between; blanks ignored
```
A test asserts every `CatalogKind` has exactly one `ScanField`.

### 4.2 Text helpers — `text_fold.dart`
- `String foldText(String s)`: lowercase; Latin-1 and Latin Extended-A letters to ASCII (table in the file:
  à→a … ß→ss, æ→ae, œ→oe, ł→l, ø→o); apostrophes and every non `[a-z0-9]` → space; collapse spaces; trim.
- `List<String> tokens(String folded)`; `int? boundedDistance(String a, String b, int max)` (Levenshtein,
  early exit, null when > max); `String displayCase(String s)`: trims and collapses spaces; when the text has
  no lowercase letter and ≥ 4 letters, each word becomes `Capitalized` except tokens with digits (`SL28`).

### 4.3 Word lists as data — `label_keywords.dart`, `label_aliases.dart` (Dario fills, Sergio's types)
```dart
/// Words that announce a field at the start of a line (any language; folded on load).
const Map<ScanField, List<String>> fieldKeywords = { /* every ScanField except name */ };
/// Lines made only of these are never names; they are not catalog matches either.
const List<String> boilerplateWords = [ /* coffee, caffe, specialty, single origin, monorigine, whole bean,
  in grani, ground, macinato, net weight, peso netto, best before, lot, lotto, altitude, harvest … */ ];
/// An origin matched on a line with one of these is penalized ("Roasted in USA").
const List<String> originNegativePhrases = [ /* roasted in, tostato in, torrefatto in, made in, prodotto in,
  packed in, confezionato, imported by, importato da … */ ];
/// Extra label words per built-in key, beyond the app's own EN/IT labels.
const Map<CatalogKind, Map<String, List<String>>> labelAliases = { … };
/// Where an unknown value on a field's line goes (default: the same field).
const Map<ScanField, ScanField> newValueTarget = {ScanField.origin: ScanField.region};
/// Kinds whose bare words are too common to trust without context ("medium", "light").
const Set<ScanField> needsContext = {ScanField.roastLevel};
```
- **S3 additions (data, same file):** `roasterWords` (words that mark a roaster line: "roasters", "roastery",
  "torrefazione", "tostadores", "Rösterei"…) and `newValueFillers` (words dropped from the start of a new
value: "notes of", "sentori di", "with"…). The
  origin and flavor alias maps live in `label_aliases_origin.dart` and `label_aliases_flavor.dart`;
  `labelAliases` in `label_aliases.dart` assembles them (file-size rule).
- Languages: EN, IT, ES, PT, FR, DE for keywords and boilerplate; aliases for **every origin key** (ES/PT/
  FR/DE names and common variants: "Ivory Coast", "DR Congo", "PNG", "East Timor", "Hawaii" → US…), every
  process key ("fully washed", "lavado", "lavé", "gewaschen", "dry process", "naturel", "miel", "red honey",
  "cereja descascado", "giling basah", "anaerobico", "maceración carbónica"…), roast levels as compound
  phrases ("light roast", "tostatura chiara", "tueste medio", "dunkle Röstung"…), the varieties people
  write differently ("geisha", "heirloom", "landrace", "SL-28", "bourbon amarelo", "bourbon rosado",
  "catuaí", "típica", "maragogype"…) and the ~30 most common flavor notes in ES/PT/FR/DE.
- **AC (test):** every alias key is a built-in key of its kind; no folded keyword of one field equals a
  folded alias of another field; lists are non-empty per language for every keyword field.

### 4.4 Lexicon — `label_lexicon.dart`, `label_lexicon_builder.dart`
```dart
// label_lexicon.dart (pure Dart)
class LexiconTerm { const LexiconTerm(this.field, this.itemId, this.text); } // roaster: itemId = its name
class LabelLexicon {
  /// Indexes [terms]; the word lists default to the §4.3 data (tests may pass their own).
  factory LabelLexicon.fromTerms(Iterable<LexiconTerm> terms, {Map<ScanField, List<String>> keywords,
    List<String> boilerplate, List<String> negatives, List<String> roasterWords, List<String> fillers,
    Set<ScanField> needsContext, Map<ScanField, ScanField> newValueTarget});
}
// label_lexicon_builder.dart (imports catalog labels, drift row types, l10n)
/// Every catalog item (built-in and custom), the built-in labels in every [l10ns] locale,
/// [aliases], and the user's [roasters].
LabelLexicon buildLabelLexicon({required List<CatalogItem> items, required List<AppLocalizations> l10ns,
  required Iterable<String> roasters, Map<CatalogKind, Map<String, List<String>>> aliases = labelAliases});
```
- **S3 contract:** the builder is the top-level `buildLabelLexicon` in its own file (not a
  `LabelLexicon.build` factory), so every `label_*` parser file stays free of Flutter, l10n and drift imports.
  A built-in label equal to its raw key (the l10n fallback, e.g. "ET") is skipped like an empty one.
- Entries: `(ScanField field, String itemId, String folded, int tokenCount, bool hasKeyword)`; `hasKeyword` =
  the alias contains one of its field's keywords ("medium roast"). Exact index `Map<String (no spaces),
  List<entry>>` and length buckets for fuzzy search. Plain data, sendable to an isolate.
- Built-in labels via `catalogBuiltInLabel(l10n, kind, key)` for each `AppLocalizations.supportedLocales`
  (`lookupAppLocalizations`); custom items by `label`. Empty labels are skipped.

### 4.5 Parser — `label_parser.dart`
```dart
class LabelParser {
  const LabelParser(this.lexicon);
  /// [pages][0] is the front (the coffee photo). [filled] fields get no preselection.
  LabelScan parse(List<OcrPage> pages, {Set<ScanField> filled = const {}});
}
/// `Isolate.run` wrapper used by the service (lexicon and pages are plain data).
Future<LabelScan> parseLabelInIsolate(LabelLexicon lexicon, List<OcrPage> pages, {Set<ScanField> filled});
/// Score constants (ADR-0024); tests pin them. S3: in `scan_scores.dart`, re-exported by `label_parser.dart`.
abstract final class ScanScores { exact = 0.6, oneEdit = 0.45, twoEdits = 0.35, context = 0.3,
  otherContext = -0.3, noContext = -0.2 /* needsContext kinds */, ambiguous = -0.15, negative = -0.4,
  lowOcr = -0.1, repeat = 0.05, repeatMax = 0.1, keep = 0.3, select = 0.6, rivalGap = 0.1, newValue = 0.5,
  keyValue = 0.7, knownRoaster = 0.9, roasterBy = 0.75, roasterLine = 0.65, roasterWeb = 0.45,
  roasterLargest = 0.5, nameBase = 0.35, nameSize = 0.35; }
```
Steps (each a private function, file ≲ 300 lines; split helpers into `label_text_fields.dart` if needed):
1. **Lines:** fold each line; `isNoise` (fewer than 3 letters; digits ≥ half of the characters; weights
   `\d+([.,]\d+)?\s?(g|gr|kg|oz|lb)`, altitudes `\d{3,4}\s?(m|masl|msnm|mslm)`, dates, URLs/e-mails/handles).
2. **Context:** a line whose first 1–4 tokens are a field keyword gets that field; `rest` = what follows
   (after `: - – |`). A keyword-only line (empty rest) also gives its field to the **next** line of the page.
3. **Catalog matches:** token windows of 1 … (longest alias + 1) tokens, keyword tokens excluded, compared
   without spaces; exact lookup, then fuzzy (≤ 1 edit from 6 letters, ≤ 2 from 11; none below 6) in the
   length buckets; non-overlapping, longest span first, then fewer edits.
4. **Score** = base (exact / one / two edits) + context (same field, or `hasKeyword`) / otherContext +
   noContext (needsContext kinds without context) + ambiguous (alias in ≥ 2 kinds, no context) + negative
   (origin on a line with a negative phrase) + lowOcr (line confidence < 0.5) + repeat (each extra line or
   page with the same item, up to repeatMax); clamp 0–1; drop below `keep`.
5. **New values:** on a context line of a catalog field, split `rest` on `, ; / & + ·` and the words `and e
   y und et`; a piece not covered by a match, 2–30 characters, ≥ 2 letters, not noise →
   `ScanSuggestion(field: newValueTarget[f] ?? f, text: displayCase(piece), score: newValue)`.
6. **Region / farm:** their context lines' `rest` → `displayCase`, `keyValue`.
7. **Roaster:** known roaster found in any line (same window/fuzzy rules on its folded name) → stored
   spelling, `knownRoaster`; roaster context with `rest` ("Roasted by: X") → `roasterBy`; a line containing a
   roaster keyword ("… Coffee Roasters", "Torrefazione …") → the line, `roasterLine`; a web domain, e-mail or
   handle → the name before the TLD, `roasterWeb`; else the largest non-noise line of the front page →
   `roasterLargest`.
8. **Name:** front page only; lines that are not noise, not context lines, not only boilerplate, 3–40
   characters, ≤ 6 words. Vertically adjacent lines (gap < one line height, heights within 20 %, horizontal
   overlap > 50 %) are also offered joined (max 3). Score = `nameBase + nameSize × height / max height`.
9. **Preselect** (never for `filled` fields or new values): text fields — the best if ≥ `select`, and the name
   never repeats the preselected roaster; multi kinds — all ≥ `select`; single kinds — the best if ≥ `select`
   and no rival within `rivalGap` that is also ≥ `select` (a blend shows both, picks none).
10. **Order / caps:** per field best first, duplicates (same item / same folded text) merged keeping the best;
    at most 4 per text field, 8 per catalog field, 12 flavors. `lines` = all original texts in page order.

**S3 contract refinements** (implemented and pinned by `label_parser_test.dart`; they narrow, never widen):
- **Name candidates (steps 7–8):** a front-page line is *eligible* only if it is not noise, has no field
  context, has no origin-negative phrase ("Roasted in USA"), is **not fully explained** by catalog matches plus
  boilerplate (e.g. a line that is only "Ethiopia · Washed"), and keeps at least one token that is neither
  boilerplate nor a bare number after weights/altitudes/dates/URLs are stripped. `roasterLargest` takes the
  largest *eligible* line (not any non-noise line). Equal scores sort longer text first ("Morning Glory"
  before "Glory").
- **New values (step 5):** a piece with no catalog match is offered whole; a partly matched piece is offered
  (only its leftover words) only when the field redirects unknown values (`newValueTarget`, origin → region).
  Leading `newValueFillers` are dropped.
- **Matching (step 3–4):** boilerplate and negative phrases are skipped for every match, field keywords only
  for fuzzy ones; when the line's context field has an entry in a span, the span's other-field entries are
  dropped (no `otherContext` duplicates).

### 4.6 Service — `scan_service.dart`
```dart
class ScanService {
  ScanService({required AppDatabase db, required CatalogRepository catalog, required TextRecognizer ocr,
    required List<AppLocalizations> l10ns});
  /// Recognizes [images] (front first; pages cached by path) and parses them in `Isolate.run`.
  Future<LabelScan> read(List<String> images, {Set<ScanField> filled = const {}}); // throws OcrException
  /// Builds the prefill; creates chosen new values with `catalog.createCustom` (returns existing ones).
  Future<CoffeePrefill> accept(Iterable<ScanSuggestion> chosen, {String? notes});
  Future<void> dispose();                       // ocr.release()
}
final scanServiceProvider = Provider.autoDispose<ScanService>(...); // l10ns = every supported locale
```
- Lexicon built once per service with `buildLabelLexicon`: catalog items of every kind
  (`catalog.watch(kind).first`) + distinct non-null `coffees.roaster` (one `selectOnly` query here); parsing
  goes through `parseLabelInIsolate`.
- Debug builds only (`assert`): `debugPrint` each page's JSON, so device runs can become fixtures.

## 5. UI

### 5.1 Kit — `lib/core/ui/` (Dario)
- `photo_field.dart`: `PhotoField({required File? file, required String addLabel, required String
  semanticLabel, required VoidCallback onTap})` — 4:3, full width, max height 220 dp, `Radii` corners; image
  `BoxFit.cover` decoded with `cacheWidth` = width × devicePixelRatio; empty (or file missing →
  `errorBuilder`): `surfaceContainerHigh`, camera icon, `addLabel`; whole area tappable (≥ 48 dp).
- `photo_thumb.dart`: `PhotoThumb({required File file, double size = 56, VoidCallback? onTap, String?
  semanticLabel})` — square, rounded, `cacheWidth`; missing file → neutral icon box.
- `photo_viewer_page.dart`: `PhotoViewerPage({required File file, String? semanticLabel})` — black
  background in both themes, `InteractiveViewer` (1×–5×, double-tap resets), close button top-start in the
  safe area.
- `chips_field.dart` (M3, extend, no copy): `bool allowNone = false` — single mode, tapping the selected chip
  calls `onChanged({})`; `iconOf` may return `null` (that chip has no avatar and keeps its checkmark).
- `photo_flow.dart` lives in `lib/core/photos/` (it shows kit dialogs, see §5.2) — not in `core/ui/`.
- DESIGN.md: photo field, thumbnail on cards, viewer, review layout, the small secondary FAB stacked above
  the shell FAB on the handed side (heroTags distinct), list bottom clearance for two FABs.

### 5.2 Shared photo flow — `lib/core/photos/photo_flow.dart` (Sergio)
```dart
class TakenPhoto { const TakenPhoto({required this.original, this.photoPath}); final File original; final String? photoPath; }
/// Sheet "Take a photo" / "Choose from gallery" (showPickSheet, icons); null = dismissed.
Future<PhotoSource?> pickPhotoSource(BuildContext context);
/// Captures from [source] (asks when null). With [keep], normalizes into the PhotoStore under
/// runWithProgress(photoSaving) and returns the pinned path. Null = cancelled. Problems are shown here.
Future<TakenPhoto?> takePhoto(BuildContext context, WidgetRef ref, {PhotoSource? source, bool keep = true});
```
- `cameraDenied` → `showConfirmDialog(photoCameraDeniedTitle, photoCameraDeniedMessage, confirm:
  photoOpenSettings)` → `openAppSettings()`; `noCamera` → SnackBar `photoNoCamera`; `unreadable` →
  `photoUnreadable`; `busy` → nothing; other `Exception` → `photoFailed`. A normalize failure deletes the
  half-written file and unpins it.

### 5.3 Coffee form — `lib/features/stock/ui/coffee_form_screen.dart` (Sergio)
- `CoffeeFormScreen({String? coffeeId, PhotoSource? startWith})`. First child: `PhotoField` (file =
  `store.fileOf(_photo)`, `addLabel: photoAdd`).
- State: `_photo` (initially the stored path), `_taken` (paths created in this session), `_original` (temp
  original of the last capture).
- Tap: no photo → `pickPhotoSource` → `_addPhoto`; photo → `showPickSheet<_PhotoAction>`: View
  (`AppRoutes.photo`), Take a photo, Choose from gallery, Read the label, Remove photo.
- `_addPhoto(source)`: `takePhoto` → set `_photo`, add to `_taken`, keep `_original`, mark dirty; **new
  coffee → `_readLabel()`** (O4). Started with `startWith` and cancelled while the form is still pristine →
  pop back to Stock.
- `_readLabel()`: `push<CoffeePrefill>(AppRoutes.scan, extra: ScanRequest(images: [_original?.path ??
  photo file], filled: <fields with a value>))` → apply: text controllers set, `_ids = mergeItemIds(...)`,
  notes `appendNotes`, mark dirty.
- Save: `CoffeeDraft.photoPath = _photo`. After success: delete `_taken` paths other than `_photo`, unpin
  `_photo`. Dispose without save: delete every `_taken` path. Always delete `_original`.
- `FormPageController` gets `bool get dirty` if it has none (for "pristine").

### 5.4 Review — `lib/features/scan/ui/scan_review_screen.dart` (Sergio; ≲ 300 lines, split widgets)
- Opened with a `ScanRequest` (§4.1; it lives in `data/`, so the stock feature never imports scan `ui/`).
- Full-screen dialog route; app bar: close (= skip, pops `null`), title `scanTitle`.
- States: reading (spinner + `scanReading`); `OcrException` → `EmptyState(scanFailedTitle,
  scanFailedMessage)`; no suggestions → `EmptyState(scanNothingTitle, scanNothingMessage)`; else a list:
  - sides row: `PhotoThumb`s (tap → viewer) + `OutlinedButton.icon(scanAddSide)` while fewer than 3 →
    `takePhoto(keep: false)` → re-read all; the user's own toggles survive a re-read when the same key is
    still offered;
  - `scanHint`;
  - one `ChipsField<ScanSuggestion>` per field that has suggestions, in `ScanField` order: label via one
    `scanFieldLabel(l10n, field)` (catalog fields → `catalogKindTitle`, text fields → existing `field*`
    keys); chip text = `catalogLabel` for items (current locale), `text` otherwise; `multiple: field.multiple`;
    `allowNone: true`; new values with `Icons.add` (semantic `scanNewValue`); `helperText` for `filled`
    fields: `scanReplaces` (single/text) or `scanAdds` (multi);
  - `ExpansionTile(scanAllText)` with `SelectableText(lines)` and `SwitchListTile(scanAddToNotes)`.
- Bottom: `HandedActionArea(FilledButton(scanFill))` → `service.accept` (errors → `commonSaveError`
  SnackBar) → pop the prefill. In the empty and failed states the sides row stays (another side may help)
  and the button reads `scanContinue` and pops `null`.
- Dispose: `service.dispose()`; delete the extra sides' originals (the first image belongs to the form).
- Scrollable at 360×640 with 12 flavor chips and the keyboard closed.

### 5.5 Other screens (Sergio)
- `app/app_shell.dart`: `_ShellAction` gains `final _ShellAction? secondary`; the shell renders it as
  `FloatingActionButton.small` above the main FAB, aligned to the same handed side. Stock: camera icon,
  tooltip `stockAddFromPhoto`, `pickPhotoSource` → `push(AppRoutes.coffeeNew, extra: source)`.
- `coffee_detail_screen.dart` / `coffee_header.dart`: when the coffee has a photo, `PhotoField` on top
  (tap → viewer). No placeholder when it has none.
- `coffee_stock_card.dart`: `PhotoThumb` as the title tile's `leading` when the coffee has a photo.

### 5.6 Routes — `lib/app/router.dart`
- `AppRoutes.scan = '/scan'` (`extra: ScanRequest`, `MaterialPage(fullscreenDialog: true)`), `AppRoutes.photo =
  '/photo'` (`extra: String` absolute path), both top level outside the shell; `/coffees/new` reads
  `extra as PhotoSource?`.

## 6. Strings (EN template + IT), Dario
- **Photo:** `photoAdd` ("Add a photo"), `photoSemantic` ("Coffee photo"), `photoSourceTitle` ("Coffee photo"),
  `photoTake` ("Take a photo"), `photoChoose` ("Choose from gallery"), `photoView` ("View photo"),
  `photoReadLabel` ("Read the label"), `photoRemove` ("Remove photo"), `photoSaving` ("Saving the photo…"),
  `photoCameraDeniedTitle` ("Camera access is off"), `photoCameraDeniedMessage` ("Allow Coffee Diary to use
  the camera in Settings, or choose a photo from the gallery."), `photoOpenSettings` ("Open Settings"),
  `photoNoCamera` ("No camera available"), `photoUnreadable` ("This image can't be opened. Try another
  one."), `photoFailed` ("Couldn't save the photo. Check the free space and try again.").
- **Stock:** `stockAddFromPhoto` ("Add coffee from photo").
- **Scan:** `scanTitle` ("Check the label"), `scanReading` ("Reading the label…"), `scanHint` ("Selected
  values go into the form. You can change everything before saving."), `scanAddSide` ("Add another side"),
  `scanFill` ("Fill the form"), `scanContinue` ("Continue"), `scanNothingTitle` ("No label text found"), `scanNothingMessage` ("Try a
  sharp photo, close to the label, in good light — or fill the form by hand."), `scanFailedTitle` ("Can't
  read this photo"), `scanFailedMessage` ("You can fill the form by hand."), `scanAllText` ("All text
  read"), `scanAddToNotes` ("Add this text to the notes"), `scanReplaces` ("Already filled: a selected value
  replaces it"), `scanAdds` ("Selected values are added"), `scanNewValue` ("New value").
- **iOS `InfoPlist.strings`** `NSCameraUsageDescription`: EN "Take a photo of a coffee bag to keep it with
  the coffee and read its label." IT by Dario.
- The word lists of §4.3 are data, not ARB strings (they must match label text in every language at once).

## 7. Deferred (not M7)
- Brew photos (one column + `photoColumns` entry + `PhotoField` in the brew form, ADR-0022), several photos
  per coffee, cropping/rotating in the app, an in-app camera preview with live text.
- Barcode/QR reading, roaster websites, non-Latin scripts, handwriting.
- Recovering a photo when Android killed the app during capture (the user retakes it).
- Incremental automatic backup that skips unchanged photos (measure first, §9).
- Photos in CSV; thumbnails in brew pickers.

## 8. Tasks (order: S1 ∥ S3 → D1 ∥ S2 → S4; Tommaso starts unit tests after S1/S3)

**S1 — Sergio: schema, photo files, export/import.** §2 and the providers/`main.dart` wiring. AC:
- Schema v6 with the drift step and snapshot; M2–M6 tests pass untouched except new parameters.
- `photoColumns` is the only list of photo columns (export, import, janitor); no table/column literal elsewhere.
- Old photo files are deleted only after a successful commit and only when unreferenced and unpinned.
- `lib/core/photos/` and `lib/core/export/` import no widget library (except `photo_flow.dart`, S4).

**S3 — Sergio: label reading.** §4 (types first, so Dario can fill §4.3 in parallel). AC:
- Pure Dart (`label_*`, `text_fold`, `scan_models`): no Flutter import, no `DateTime.now`, deterministic.
- No `switch` over catalog keys or languages in the parser; every word comes from §4.3 data or the lexicon.
- Parsing 300 lines with the full lexicon takes < 300 ms on CI (unit test).

**D1 — Dario: kit, strings, word lists.** §5.1, §6, §4.3 data, DESIGN.md. AC:
- `core/ui/` knows no entity; tokens only; dark mode checked; ≥ 48 dp targets; images decoded at display size.
- EN + IT complete; the review screen and the photo menu fit at 360 dp in IT.
- §4.3 lists cover the six languages; the alias/keyword test passes.

**S2 — Sergio: native channels.** §3, §1 manifests, Gradle, Info.plist. AC:
- Android (minSdk 26, target 36) and iOS 15 build; release APK: no `INTERNET`, no `CAMERA`
  (`aapt2 dump permissions` output in the PR); debug APK keeps `INTERNET`.
- Size table in the PR: arm64 split APK and AAB download (bundletool `get-size total`) before/after; iOS IPA
  before/after. Within §1 budget.
- Checked by hand before hand-off (Android device/emulator **without** Play services, and iOS simulator +
  device): camera, gallery (JPEG and HEIC), cancel, portrait photo comes out upright, normalized file has no
  EXIF GPS/Make/Model (checked with `exiftool` or the integration test), OCR returns lines in airplane mode.

**S4 — Sergio: screens and wiring.** §5.2–§5.6. AC:
- One capture path (`takePhoto`) for form, review and Stock; no screen talks to the channels directly.
- Primary actions handed (Stock secondary FAB, review Fill); review never saves; form Save does.
- Discarding a new coffee leaves no photo file behind (checked via `PhotoStore.dir` in a flow test).
- Phone-size smoke test of the form header (with/without photo), review (all states) and viewer.

**T1 — Tommaso: tests.** Reuse `createTestDb`, `Fixtures`, `pumpCoffeeDiary`, `usePhoneView`, M6's temp-dir
helper and `FakeFileTransfer`. Add `FakePhotoCapture` (scripted files/cancel/`PhotoException`s; `normalize`
copies bytes), `FakeTextRecognizer` (pages by path from fixtures; can throw), `tinyJpeg()` (valid 2×2 JPEG
bytes), and OCR fixtures `test/fixtures/ocr/*.json` (`OcrPage` lists, hand-written from typical bags, our own
text):
`en_specialty` (front + back, key-value back), `it_torrefazione` (Origine/Lavorazione/Varietà/Note, "Tostatura
media", "Torrefazione …"), `es_pt` (Colombia "Proceso: Lavado", "Variedad: Castillo"; Brasil "Processo:
Natural", "Variedade: Bourbon Amarelo"), `de_fr` (Herkunft/Aufbereitung/Sorte; Origine/Traitement/Notes de
dégustation), `messy` (all caps, "ETHIOPLA", "Natura1", "SL 28", name split over two lines, "Roasted in USA",
"honey" in notes and as process), `blend` (two origins), `known_roaster` (roaster with one typo),
`noise_only` (weights, dates, URL). **S3:** `de_fr` landed as two files, `de_herkunft` and `fr_origine`, plus
`pt_br` (Portuguese-only bag); shared parser test setup is `test/helpers/scan_kit.dart`.
- **Unit:**
  - `text_fold_test`: diacritics (è, ñ, ü, ß, œ, ł), apostrophes ("dell’Etiopia"), punctuation, `displayCase`
    (shouting, mixed, `SL28`), `boundedDistance` limits.
  - `label_data_test`: §4.3 AC; every `CatalogKind` has a `ScanField`; every built-in label in EN and IT
    reaches the lexicon.
  - `label_parser_test`: per fixture, the exact preselected set and "contains" for offered ones; scores pinned
    for exact / fuzzy / context / ambiguous / negative; longest match ("yellow bourbon" not "bourbon",
    "cioccolato fondente" not "cioccolato"); heading line gives context to the next line; new values (and
    origin → region); blend → no origin preselected; `filled` → no preselection; caps and dedup; custom
    catalog value and known roaster matched; empty pages → empty scan; 300-line timing.
  - `scan_models_test`: `mergeItemIds` (single replace, multi union keeps order), `appendNotes`.
  - `scan_service_test`: pages cached per path, `accept` creates a custom value once (twice → same id),
    `dispose` releases the recognizer.
  - `photo_store_test`: `newPath` shape and pinning, `fileOf` rejects `../x`, `photos/a/b.jpg`, `x.gif`;
    `exists`; `delete` of a missing file.
  - `photo_janitor_test`: `referenced` from the DB; `release` keeps referenced and pinned files; `sweep` deletes
    only unreferenced unpinned pattern files, `.staging-*` folders and captures, never other files.
  - `coffees_repository_test` (extend): photo saved; replace → old file deleted after commit; failing update →
    nothing deleted; remove; delete coffee → file deleted; bad path → `ArgumentError`.
  - Export (extend M6 tests): `Fixtures.everything()` gains a coffee with a photo; **round trip byte-identical
    including photo bytes**; missing photo file → exported `null`; ZIP has `photos/<name>` stored (method 0);
    v5 fixture → `photoPath` null; bare `data.json` with a photo path → imported as null; bare-file merge where
    the file wins a row whose device copy has a photo → device `photoPath` kept and the file not swept (new row
    → null); bare-file replace → photo columns null; bad path →
    `invalidData`; missing entry → `brokenReference`; oversize → `tooLarge`; non-image bytes → `invalidData`;
    replace extracts all and sweeps old photos; merge moves only winners' photos and keeps an existing same-name
    file; failure → staging deleted, no file added; `photoColumns` guard; `exportSteps` keys `1..5`.
  - `photo_capture_test`, `text_recognizer_test`: method names/arguments over a mocked channel; cancel → null;
    error codes → `PhotoProblem`/`OcrException`; `OcrPage.fromJson` sorts, clamps, drops blanks.
  - Migration v5 → v6 (drift generated test + data: existing coffees keep their values, `photoPath` null).
- **Widget:** `photo_field_test` (empty/photo/missing file, tap, `cacheWidth` set), `photo_thumb_test`,
  `photo_viewer_test` (zoom widget, close), `chips_field_test` (`allowNone`, null icon), `scan_review_test`
  (preselected chips per fixture, toggle, new-value icon and semantics, add side → re-read keeps toggles, max 3
  sides, failed and empty states, notes switch, Fill returns the prefill, close returns null, handed Fill in 3
  modes).
- **Flow** `features/stock/coffee_photo_flow_test.dart` (fakes): Stock secondary FAB → gallery → form opens →
  review → Fill → fields filled (origin, process, varieties, flavors, roaster, name) → Save → coffee has
  `photoPath`, file exists, detail shows it, viewer opens; cancel from Stock → stays on Stock, no file; new
  coffee discarded → no file; edit → Take a photo (no review) → Save → old file gone; Read the label in edit
  with a filled origin → origin not preselected, varieties added; Remove photo → Save → file gone; camera
  denied → dialog → Open Settings called; IT labels.
- **Phone** (360×640, EN and IT): form header both states, photo menu, review with all fields and 12 flavors,
  empty/failed states, Stock with two FABs (last card visible), detail with photo, viewer.
- **Integration** (`integration_test/`, device/emulator, real channels): a committed test image of our own
  (rendered text "Origin: Ethiopia / Process: Washed / Notes: Chocolate", EXIF orientation 6 and fake GPS
  tags) → `normalize` → upright, long edge ≤ 1600, no GPS/Make/Model tags (a small test-only JPEG segment
  reader) → `recognize` → lines contain "Ethiopia" and "Washed". The M6 happy path adds a coffee with a photo
  and the exported ZIP contains it.

## 9. Definition of done
- CI green; `flutter analyze` 0 issues; `dart format` clean; drift step passes with v6.
- No new Dart dependency; one Gradle dependency (ADR-0023); size table within §1 budget; release APK without
  `INTERNET`/`CAMERA`.
- Round trip byte-identical with photos; parser fixtures pass in all languages; phone-size tests EN + IT.
- The doc updates in §11 are applied on the branch; CHANGELOG has the M7 entry; ROADMAP shows M7 done.
- Hand-offs checked against `git diff`/`git status` by the coordinator; Rita's checklist passes.
- **Device check by the coordinator** before merge (Android emulator **without** Play services + iOS
  simulator, results in the PR; O1–O16 listed for validation by the owner at the final test, M11 §9 C, K).
  The emulator/simulator covers offline OCR, camera (virtual scene) and gallery, upright output, metadata
  stripping, size and backup with photos; **real bags, the iPhone camera prompt and HEIC from an iPhone
  gallery move to the final test** (M11 §9 C). The full list, run where the hardware allows:
  - **Real bags (final test, owner's phones, M11 §9 C):** at least 3 bags, 6 if time allows (EN, IT and one
    other language; front + back; one glossy, one curved, one dark/low light). For each: time from shutter to review, which fields were
    right / wrong / missing, and whether "Add another side" helped. Wrong or missing values the label clearly
    had → their OCR JSON (debug build log) becomes a new fixture and the word lists are fixed in the next rc
    where cheap. Before merge the coordinator runs the same check on a few printed/rendered labels.
  - **Offline:** airplane mode, fresh install → add from photo → review works (Android and iOS).
  - **Camera & gallery:** iOS first-time camera prompt; deny → dialog → Open Settings → allow → works; HEIC
    from the iPhone gallery; Android camera app returns a portrait photo upright; gallery picker.
  - **Privacy:** export a backup, open a photo from the ZIP on a computer (`exiftool`): no GPS, no camera model.
  - **Size:** Android Settings → Apps → Coffee Diary storage before/after; Play download size if on Play.
  - **Backup:** with ~20 photos, Export and the automatic backup (iOS leaving the app) still finish; report
    file size and time; import the ZIP on the other phone (merge) → photos appear.
  - Handedness (3 modes) on the Stock camera button and the review Fill button; dark mode; Italian.

## 10. What later milestones get from M7
- Brew photos: `PhotoStore`, `takePhoto`, `PhotoField`/`PhotoThumb`/viewer, `photoColumns`, the janitor — one
  column + one registry entry + one field (needs a schema bump and an `exportSteps` identity step).
- M9 share card: the coffee photo (`PhotoStore.fileOf`) as an optional background; share through M6's channel.
- M11: Play = AAB; GitHub = `--split-per-abi` APKs (no universal APK, ADR-0023); the release checklist runs
  `aapt2 dump permissions` (no `INTERNET`).

## 11. Doc updates to apply (on the M7 branch)
**Status 2026-11-30 (Arturo, `feat/m7-native`):** applied — ARCHITECTURE, CONVENTIONS, TESTING, DESIGN
non-kit notes (one-hand layout section), PRODUCT (O1–O16 under F7 as pending coordinator decisions, F2 photo
line pointing to them, E14 note), m6 §2.5 M7 details. S2/S3 contract deviations are recorded inline above
(§1 measured size and permissions, §2.2 captures dir, §3.1 `ocr_page.dart`, §4.3–§4.6 parser files and
refinements, §8 fixtures). Still open: DESIGN kit entries (Dario, D1), ROADMAP and CHANGELOG (Carlo), PRODUCT
F2/F7 final wording after the owner's final test.

- **ARCHITECTURE.md** (Arturo/Sergio)
  - Stack/planned list: remove `image_picker` and `google_mlkit_text_recognition`; add "Photos: own channel
    `coffee_diary/photos` — capture, upright + resize + strip metadata (ADR-0022)" and "OCR: own channel
    `coffee_diary/ocr` — Android bundled ML Kit Latin (`com.google.mlkit:text-recognition`, Gradle), iOS Vision
    (ADR-0023)".
  - Layout: `core/photos/  # PhotoStore, PhotoJanitor, photo flow (ADR-0022)`; `core/platform/` also holds
    `photo_capture.dart`, `text_recognizer.dart`; `features/scan/  # label reading: lexicon, parser, service
    (data/), review screen (ui/) (ADR-0024)`.
  - Data model: schema version **6**; `coffees` adds `photoPath` (relative `photos/<uuid>.jpg`, nullable);
    remove `photoPath` from the `brews` row (brew photos deferred).
  - Rules: "Photo files are immutable, uuid-named, under `<documents>/photos/`; `photoPath` is relative; a
    replaced/removed photo is deleted after commit when unreferenced; a sweep at start and after every import
    removes orphans; `photoColumns` is the one list of photo columns (ADR-0022)"; "Label reading = catalog
    lexicon + word lists as data + review; nothing is saved without the form's Save (ADR-0024)".
  - Export format: example `schemaVersion: 6`; `photos/<name>` stored entries for rows whose file exists
    (missing → `photoPath: null`); a bare `data.json` carries no photos (replace: photo paths import as null;
    merge: winning rows keep the device's photo paths).
  - Offline policy: "OCR runs on the device (ML Kit bundled / Vision). The Android release build has **no
    `INTERNET` permission** (ADR-0023); adding one needs a new ADR."
- m6-export.md §2.5 / §10 and m4-brew.md (brew photo deferred): already applied in the 2026-11-30
  consistency pass.
- **ROADMAP.md** (Carlo): M7 status; open question "OCR size: bundled (chosen) vs Play-services model —
  validate at final test (ADR-0023)"; M11 note "split-per-abi APKs".
- **CONVENTIONS.md** (Rita): Data — "a new photo column = one `photoColumns` entry"; "label words (aliases,
  keywords) are data with a test, never parser branches"; "no `INTERNET` permission without an ADR".
- **TESTING.md** (Tommaso): OCR fixtures in `test/fixtures/ocr/` (real-bag fixtures added from device runs);
  `FakePhotoCapture`, `FakeTextRecognizer`; widget tests never hit `coffee_diary/photos` / `coffee_diary/ocr`;
  native normalize/OCR are covered by the device integration test.
- **DESIGN.md** (Dario, in D1): §5.1 components, review screen, secondary FAB, photo on detail and cards.
- **PRODUCT.md** (owner approval): after the final test, record validated O-decisions under F7, and under F2
  replace "Coffee photo is not in M2: it arrives with OCR in M7" with the photo rules (one photo, 1600 px,
  metadata removed).
- **CHANGELOG.md** (Carlo): M7 entry.

## 12. Owner request 2026-12-01: recognize a coffee you already have; bag facts
Owner feedback round 2, item 6: "Add coffee" from a label photo becomes a hybrid of "new coffee" and "add a
bag" when the label is a coffee already in the diary, and the roast date / weight are prefilled when read.
- **Bag facts** (`label_bag_facts.dart`, words in `label_bag_words.dart`, ADR-0024 style): roast date only
  next to a roast heading ("tostato il", "roasted on", "roast date", "data di tostatura", "torrefatto il",
  "geröstet am", …) on the same line or on the nearest heading-only line (a stamp beside or below); formats
  dd/mm/yyyy, dd.mm.yy, yyyy-mm-dd, "23 Feb 2026", "Feb 23, 2026" (month-first numeric only when day-first is
  impossible); never in the future, at most 3 years old; dates next to an expiry heading ("best before", "da
  consumarsi", "mindestens haltbar", …) are ignored. Net weight: "250 g", "1 kg", "0,5 kg", "12 oz" → whole
  grams (oz × 28.3495); metric wins over oz; 50–5000 g (doses on a recipe are ignored). Price only with a
  currency mark. `LabelScan.bag` carries them; the review shows a "Bag" chip row (new coffee only),
  preselected unless the first-bag field is filled (`ScanRequest.bagFilled`).
- **Existing coffee** (`coffee_match.dart`): every coffee (archived too) is scored by name (0.55) and
  roaster (0.35) with folded Levenshtein similarity against the name/roaster suggestions and every line read
  (inside a longer line ×0.7); origin and variety agreement +0.05 each; a coffee without roaster counts 0.15
  for it. From 0.85 up the review shows a card at the top: one match → "You already have “X” by R. Add a
  bag?"; several within 0.1 → up to 3 chips, none picked. "Add bag" pops `ScanAddBag`; "It's a different
  coffee" hides the card. When the coffee has no photo, a switch (off) offers this photo for it.
- **Hybrid flow:** `ScanAddBag` → the new-coffee form gives way (`pushReplacement`) to the coffee's bag form
  (`/coffees/:id/lots/new`, `extra: ScanAddBag`) prefilled with roast date, grams and price; the handed-over
  photo is saved with the bag (`CoffeesRepository.addBag`, only if the coffee still has no photo) or deleted
  on discard; Save lands on the coffee detail. `CoffeePrefill.bag` → the new-coffee form's first bag.
  Nothing is saved without Save; discard rules unchanged.

## 13. Owner request 2026-12-03: known names, tolerant to OCR errors (R9, ADR-0045)
OCR improvement level 1 (logos and images out of scope).
- **Matching** (`known_names.dart`): OCR confusions folded on both sides (`rn`→m, `vv`→w, `cl`→d, 0→o,
  1/i→l, 5→s, 8→b), spaces ignored, Damerau edits on folded text within `ocrMaxEdits` (under 4 letters exact,
  4–5 confusions only, 1 edit from 6, 2 from 11); windows of 1–4 tokens; letter-spaced runs ("D A R I")
  joined first (the parser joins them on every line).
- **Bag labels:** the lexicon also holds the user's coffee names; a known roaster or name proposes its stored
  spelling as a chip (`ScanScores.known`, less per edit); a confusion-only span of a catalog label (4+ letters)
  matches as one edit. The "already have" card scores with `bestWindow` (weights unchanged).
- **Water labels** (`water_match.dart`): the user's waters (archived and synced too) by name, or the mean of
  name and brand; from 0.85 up the review proposes Name/Brand chips (preselected for one match when the form
  field is empty) and, on a new water, the shared match card: **Update this water** pops
  `WaterPrefill(waterId:)` and the new-water form gives way (`pushReplacement`) to that water's edit form,
  prefilled with the chosen values and notes; **New water** hides the card.
- No storage, no schema change, no dependency. Tests: `known_names_test`, `known_names_scan_test`,
  `water_match_test`, `water_match_flow_test`.
