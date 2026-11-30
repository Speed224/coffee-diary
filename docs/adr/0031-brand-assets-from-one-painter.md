# ADR-0031: App icon, splash and store graphics rendered from one Dart painter by our own tool

- Status: Accepted · 2026-11-30 (painter in M9, assets in M11)

## Context
M11 needs an app icon (Android adaptive + themed/monochrome, iOS), a launch screen on both platforms (light
and dark, no white flash), and store graphics (Play 512 px icon, 1024 × 500 feature graphic). The same mark
appears inside the app (share card footer, M9; About, M11). Rule 3: no heavy dependencies; rule 2: one
source for the mark.

## Options
- **A. `flutter_launcher_icons` + `flutter_native_splash` (dev dependencies).** Popular, but they pull
  `image`, `xml`, `html`, `universal_io`, `args`, `yaml` and friends into the lockfile, need a source PNG
  drawn elsewhere (a second source of the mark), and `flutter_native_splash` rewrites native files on every
  run.
- **B. Hand-drawn PNGs from a design tool**, committed. No tool, but the mark lives outside the code: the
  in-app mark and the icon drift apart, and every change is manual at ~20 sizes.
- **C. One painter in the app, rendered to PNG by a tool of ours. (chosen)**
  - `lib/core/ui/coffee_mark.dart`: `paintCoffeeMark(Canvas, Size, CoffeeMarkColors)` (geometry from simple
    primitives) used by the `CoffeeMark` widget in the app.
  - `tool/brand/render_brand_test.dart`, run on demand with `flutter test tool/brand`: paints the mark with
    `PictureRecorder`, reads RGBA with `toByteData(rawRgba)` and writes every file. `flutter test` on CI
    does not run `tool/` (only `test/`).
  - `tool/brand/png_writer.dart` (~50 lines): writes **RGB or RGBA** PNGs with `dart:io` `ZLibEncoder` and
    M6's CRC-32 (ADR-0018). Needed because Flutter's PNG output is always RGBA and the App Store rejects an
    icon with an alpha channel.
  - Native wiring is hand-written once: `mipmap-anydpi-v26/ic_launcher.xml` (background color +
    foreground + monochrome PNG layers), `launch_background.xml` (day/night), Android 12+ splash style
    attributes, iOS `LaunchScreen.storyboard` (named color + centered image), `Contents.json` files.

## Decision
Option C. Generated PNGs are **committed** (native builds need them); the tool is re-run only when the mark
changes and the diff is reviewed as images. CI does not re-render (anti-aliasing differs by platform), but a
test in `test/` paints the mark at icon sizes without errors.

Platform rules the tool encodes:
- Android minSdk 26 → only adaptive icons (`mipmap-anydpi-v26`); legacy `ic_launcher.png` files are
  deleted. Foreground and monochrome are 108 dp layers with the mark inside the 66 dp safe zone.
- Android 12+ splash = window background color + the launcher icon (system behaviour); API 26–30 =
  `launch_background.xml` with color + centered `splash_mark` bitmap; `-night` variants for both.
- iOS: one 1024 × 1024 RGB icon (single-size app icon), launch image with any/dark appearances, launch
  background as a named color with a dark appearance.

## Consequences
- No new dependency; ~150 lines of tool code; the mark has one source.
- Changing the mark = edit the painter, run the tool, review the images, commit.
- Text in store graphics is not rendered by the tool (tests use the Ahem font); the feature graphic is
  mark-only, or composed by hand later if the owner wants a wordmark.
