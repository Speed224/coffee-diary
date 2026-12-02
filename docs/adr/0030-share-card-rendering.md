# ADR-0030: Share card = a widget captured with `RepaintBoundary.toImage`, shared through `coffee_diary/files`

- Status: Accepted · 2026-11-30 (to be implemented in M9)
- Builds on ADR-0005 (original design, nothing copied) and ADR-0019 (our files channel).
- Replaces the *planned* `share_plus` entry for the share card (never added; ADR-0019 already removed it).

## Context
F9: the user shares an image card of a brew or a coffee (chat, social, saved to photos). Requirements:
offline, no new dependency (rule 3), localized (rule 5), the "Carta" look (DESIGN.md), the same card on
screen and in the file, no overflow with long names or large system font sizes, Android 8+ and iOS 15+.

## Options
- **A. Build the card as a normal widget, show it in the preview, capture it with
  `RenderRepaintBoundary.toImage(pixelRatio)` → `toByteData(png)`. (chosen)**
  - Pro: reuses the kit (`StatusChip`, theme roles, l10n, method icons); what you see is the file; ~20 lines
    of capture code; `toImage` ignores ancestor transforms, so the preview can be scaled with `FittedBox`
    while the file is always 1080 × 1350.
  - Con: the card must be on screen (it always is: sharing goes through a preview); the photo must be
    decoded before capture.
- **B. Headless pipeline** (own `PipelineOwner` + `RenderView` + `BuildOwner`, no preview). Only needed to
  share without a preview; ~100 lines of framework plumbing that changes between Flutter versions.
- **C. Paint by hand** with `PictureRecorder` + `TextPainter`. A second layout of chips and text next to
  the widgets: violates rule 2.
- **D. `screenshot` / `widgets_to_image` packages.** Thin wrappers over A; a dependency for 20 lines.

## Decision
1. **Layout:** `ShareCard` is a fixed **360 × 450** logical box (4:5), captured at `pixelRatio: 3` →
   **1080 × 1350 px PNG**. Inside it: its own `Theme` (`AppTheme.light()`/`dark()`, the variant the user
   picked), `MediaQuery.withNoTextScaling` (the image must not depend on the device font size), and a body
   wrapped in `FittedBox(fit: BoxFit.scaleDown)` so worst-case content shrinks instead of overflowing. Hard
   caps (lines, chip counts) keep normal content at full size.
2. **Fonts:** the platform font (as the app, DESIGN.md). No bundled font: Roboto/SF differ slightly between
   platforms, which is acceptable for a shared image. Country flags are **emoji** built from the ISO 3166-1
   code (regional indicators); the platform emoji font draws them. Custom origins have no flag.
3. **Capture:** after the last option change, `await WidgetsBinding.instance.endOfFrame`, then capture;
   the photo is precached (`precacheImage(ResizeImage(FileImage(..), width: 1080))`) before Share is enabled.
   The `ui.Image` is disposed after encoding. PNG only (`toByteData` has no JPEG; an encoder would be a
   dependency or native code).
4. **Delivery:** the PNG goes to `<temp>/exports/` (the FileProvider path of ADR-0019) through M6's
   `DataTransfer.newExportFile`, then `FileTransfer.share(file, mimeType: 'image/png')` or `saveAs`. Saving
   to the photo library is offered by the OS share sheet (iOS "Save Image", Android Photos); no gallery API
   of ours, no storage permission.
5. **iOS:** `NSPhotoLibraryAddUsageDescription` (localized EN/IT in `InfoPlist.strings`), because the share
   sheet's "Save Image" action terminates apps that lack it. Android: no change.
6. Nothing is persisted (options are not remembered), so there is nothing to export.

## Consequences
- The share card adds no dependency and no Android permission; iOS adds one add-only photo usage string.
- Visual checks are on devices (owner test); CI checks content, size, PNG header and no-overflow, not pixels
  (no goldens: platform fonts differ between macOS and the Linux runner).
- Sharing without a preview (e.g. a diary row action) would need option B: new ADR.
- A bundled brand font, if ever chosen, applies to the whole app (DESIGN.md) and the card follows it.

## Amendment 2026-12-02: transparent surround
The card fills the whole 360 x 450 box (no backdrop, no margin, no shadow in the capture) and the area outside
its rounded corners is fully transparent, so chats and galleries show the card on their own background. The
output stays a 1080 x 1350 PNG (`image/png`): `RenderRepaintBoundary.toImage` keeps alpha when nothing paints
behind the card, and PNG stores it. The on-screen preview frame (outline + elevation) is outside the
`RepaintBoundary` and is unchanged. Cropping to a different aspect ratio was rejected: 4:5 is the contract.
