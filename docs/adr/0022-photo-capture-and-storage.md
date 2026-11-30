# ADR-0022: Coffee photos — own capture/normalize channel, immutable files in the app's documents

- Status: Accepted · 2026-11-30 (to be implemented in M7)
- Same trade-off as ADR-0014, ADR-0017 and ADR-0019 (own platform channel over a plugin). Replaces the
  *planned* `image_picker` entry in ARCHITECTURE (never added). Implements the photo slot that M6 designed
  (spec m6 §2.5: relative `photoPath`, uuid-named immutable files, staging on import).

## Context
F7: a coffee has one photo (the bag), taken with the camera or picked from the gallery, saved the first
time and changeable at any time; the same photo is read by OCR (ADR-0023). Photos must be exported and
re-imported (golden rule 4), keep the app light (rule 3), and never leak the place where the photo was
taken. Phone photos are 12–50 MP, 3–12 MB, often HEIC on iPhone, with EXIF orientation and GPS tags.

## Options for capture
- **A. `image_picker` 1.2.x** (flutter.dev, maintained).
  - Pro: camera + gallery on both OSes, lost-data recovery on Android, no native code of ours.
  - Con: pulls `image_picker_android/ios/for_web/linux/macos/windows`, `image_picker_platform_interface`,
    `cross_file`, `http`, `file_selector_*` (via the desktop implementations) and
    `flutter_plugin_android_lifecycle`. Its resize option keeps or copies EXIF (on Android the GPS tags
    are copied to the resized file), so we would still need our own re-encode to strip location and bake
    the orientation — i.e. a native channel anyway (pure-Dart JPEG decode of a 12 MP photo with the
    `image` package takes seconds and ~100 MB of memory).
- **B. Our own `MethodChannel('coffee_diary/photos')`. (chosen)**
  - Android (Kotlin, platform APIs only, minSdk 26): `ACTION_IMAGE_CAPTURE` writing to a `FileProvider`
    URI (M6's provider, one more `cache-path`), Photo Picker (`MediaStore.ACTION_PICK_IMAGES`) when
    available else `ACTION_OPEN_DOCUMENT image/*`; decode with `BitmapFactory` (`inSampleSize`), rotate by
    `android.media.ExifInterface`, `Bitmap.compress(JPEG)`.
  - iOS (Swift, UIKit + PhotosUI + ImageIO): `UIImagePickerController(.camera)`, `PHPickerViewController`
    (no photo-library permission), `CGImageSourceCreateThumbnailAtIndex` with transform + max pixel size,
    `CGImageDestination` JPEG without a metadata dictionary.
  - Pro: no Dart dependency; **no new Android permission** (the camera intent needs none while the app does
    not declare `CAMERA`); on iOS only `NSCameraUsageDescription`. The re-encode is the same code that
    feeds OCR (one image loader per platform).
  - Con: ~250 lines Kotlin + ~220 Swift we own and test by hand; if Android kills our process while the
    camera app is open, that photo is lost (the user takes it again) — accepted.

## Decision
1. **Capture** returns a temporary original in `<temp>/captures/` (deleted after use and at app start).
2. **Normalize** on the native side into the stored photo: long edge ≤ **1600 px**, JPEG quality **85**,
   orientation applied to the pixels, **no metadata written** (no EXIF, no GPS, no camera model, no
   timestamps). Parameters are Dart constants passed over the channel. ~0.2–0.5 MB per photo.
3. **Storage:** `<app documents>/photos/<uuid>.jpg` (the documents directory also holds the drift
   database). The DB stores the **relative** path `photos/<uuid>.jpg` (`coffees.photoPath`), the same
   string the export uses. Files are **immutable**: a new or changed photo is a new file, never an
   overwrite, so merge and caches can rely on "same name = same bytes".
4. **Lifecycle:** a photo taken in a form is written to its final name at once and **pinned** in memory
   until the form saves or is discarded (discard deletes it). After a save that replaces or removes a
   photo, or deletes a coffee, the old file is deleted if no row references it. A **sweep** (app start,
   after every import) deletes unreferenced, unpinned files and leftover import staging folders. The
   referenced set is computed from one registry (`photoColumns`, M6) — no per-table code.
5. Thumbnails decode at display size (`cacheWidth`), never the full 1600 px, to keep memory low.

## Consequences
- `coffees.photoPath` (schema v6). Brew photos can reuse everything with one column + one registry entry.
- The backup ZIP grows by the photos (stored, not deflated); 100 photos ≈ 30–40 MB. Automatic backups
  rewrite them each time (ADR-0021) — measured in M7, revisit if too slow.
- Revisit (new ADR) for multiple photos per coffee, video, or a camera preview inside the app.
