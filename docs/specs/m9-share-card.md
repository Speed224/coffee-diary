# M9 — Share card (spec)

Owner: **Arturo** · F9 · Branch `feat/m9-share-card` (off `main` after M8 is merged) · ADR-0005 (original
design), ADR-0019 (`coffee_diary/files`), **ADR-0030** (card = captured widget), **ADR-0031** (one brand
painter; this milestone creates it, M11 renders the icons from it).

Assumes M3–M7 landed as in their specs: `BrewEntry`/`brewEntryProvider` (M4 §2.4), `RatingEntry`/
`ratingEntryProvider` (M5 §2.2–2.3), `CoffeeView`/`coffeeViewProvider` (M2), `PhotoStore.fileOf` and
`coffees.photoPath` (M7 §2.2), `FileTransfer.share/saveAs` and `DataTransfer` with `<temp>/exports/` (M6
§2.12, §3), `runWithProgress` (M6 §5.1), `CatalogChips` (M5 §4.1), `methodIconData`/`methodLabel`/
`brewValuesSummary` (M3), `formatBrewDuration` (M4 §4.1). M8 adds nothing M9 needs.

Goal: from a brew or a coffee, the user opens a preview of a portrait image card in the "Carta" style, picks
light or dark and whether the photo and the notes appear, and shares it (system share sheet) or saves it
(system "save as"). The card is our own design (ADR-0005: the idea of ridemountainpig/coffee-diary only —
portrait card with cup, title, date, origin, flavor, note — no code, layout, icon or font copied). Offline,
localized, no new dependency, nothing persisted.

## 0. Product decisions (owner delegated until the first final version)
Each item is a **Coordinator decision — validate at final test**.

| # | Decision |
|---|---|
| SC1 | **Entry points:** a share icon in the app bar of the **brew detail** and of the **coffee detail** ("Share card"). Not in diary rows or lists. |
| SC2 | **Preview screen** ("Share card"): the card scaled to fit; below it **Light / Dark** (default = the app's current brightness) and switches **Photo** (only when the coffee has one, default on) and **Notes** (only when there are notes, default on). Bottom, handed: primary **Share…**, secondary **Save to…**. Choices are not remembered. |
| SC3 | **One format:** portrait 4:5, **1080 × 1350 px PNG** (fits chat previews and social feeds). |
| SC4 | **Brew card**, top to bottom: coffee photo band (optional) · method icon + method + date · coffee name (bag-less brew: the method name) with the **overall score** big on the right (rated only) · roaster · origin with **flag** + region · process · roast level · recipe chips (dose, water / yield, ratio, temperature, grinder + setting, total time) · taste details line (attributes that are set, e.g. "Aroma 8 · Body 7") · **flavor tags** of the rating (green chips) · **rating notes** · footer "Coffee Diary" mark. Brew notes (process notes), bag, price and dates other than the brew date are never shown. |
| SC5 | **Coffee card:** photo band (optional) · cup icon + roaster · coffee name · origin with flag + region + farm · process · roast level · varieties · the coffee's **flavor notes** (green chips) · coffee notes · footer. No stock, price or stats. |
| SC6 | **Flags** are the emoji flag of the built-in origin's country code; custom origins show no flag. |
| SC7 | **Unrated brew:** no score, no taste line, no tags; the card is still shareable. |
| SC8 | **Long content never breaks the card:** title ≤ 2 lines, other lines 1 line, ≤ 6 recipe chips, ≤ 6 flavor chips then "+N", notes ≤ 4 lines, all with "…"; if still too tall, the whole body shrinks slightly. The card ignores the phone's font-size setting (it is an image). |
| SC9 | **Language and formats** = the app's (EN/IT), date like "30 Nov 2026" in the locale, grams/°C as in the app. |
| SC10 | **Footer** "Coffee Diary" with the app mark is always present; no link, no user name. |
| SC11 | **File name** `coffee-diary-card-YYYYMMDD-HHmm.png` (local time, same stamp as E3). |
| SC12 | **Save to the photo gallery** happens through the share sheet (iOS "Save Image", Android "Photos"); "Save to…" is the system file picker (Files, Drive, Downloads). iOS asks once for "add to photos" permission the first time "Save Image" is used. |
| SC13 | **Brand mark** (also the future app icon, M11): an espresso-ink cup whose body is a soft pill shape, with a small cherry-red bookmark ribbon hanging from the rim ("coffee" + "diary"). The mark is the only place where red is decoration. |

## 1. Dependencies and permissions
- **No new Dart, Gradle or CocoaPods dependency** (ADR-0030). No new Android permission (AC: the ADR-0033 /
  M7 permission check is unchanged).
- **iOS:** `NSPhotoLibraryAddUsageDescription` in `Info.plist`, localized in the M7 files
  `ios/Runner/en.lproj/InfoPlist.strings` / `it.lproj/InfoPlist.strings` (§5).
- **No schema change**, no export change: nothing is persisted (golden rule 4 holds trivially).

## 2. Data — `lib/features/share/data/` (pure Dart except l10n; Sergio)

### 2.1 Model — `share_card_data.dart`
```dart
/// Everything a card shows, already localized; built by the mappers, drawn by ShareCard.
@immutable
class ShareCardData {
  const ShareCardData({required this.icon, this.eyebrow, required this.title, this.subtitle,
    this.lines = const [], this.recipe = const [], this.score, this.tasteLine,
    this.flavors = const [], this.notes, this.photoPath});
  final IconData icon;           // method icon (brew) or Icons.coffee_outlined (coffee)
  final String? eyebrow;         // "V60 · 30 Nov 2026" / roaster
  final String title;            // coffee name, or method name for a bag-less brew
  final String? subtitle;        // roaster (brew card only)
  final List<String> lines;      // origin line (flag first), process · roast, varieties — blanks skipped
  final List<String> recipe;     // chip labels
  final int? score;              // overall 1–10
  final String? tasteLine;       // "Aroma 8 · Body 7"
  final List<String> flavors;    // chip labels, wheel order
  final String? notes;
  final String? photoPath;       // relative photos/<uuid>.jpg (M7)
  bool get hasPhoto => photoPath != null;
  bool get hasNotes => notes != null;
}
/// What the user picked in the preview.
@immutable
class ShareCardOptions {
  const ShareCardOptions({required this.brightness, this.photo = true, this.notes = true});
  final Brightness brightness; final bool photo; final bool notes;
  ShareCardOptions copyWith({Brightness? brightness, bool? photo, bool? notes});
}
```

### 2.2 Mappers — `share_card_mapper.dart`
```dart
ShareCardData brewCardData(AppLocalizations l10n, String locale, BrewEntry brew, RatingEntry? rating, CoffeeView? coffee);
ShareCardData coffeeCardData(AppLocalizations l10n, String locale, CoffeeView coffee);
```
- **Reuse, no copies:** method name `methodLabel`, icon `methodIconData`, catalog labels via
  `catalog_labels.dart`, catalog order via `sortCatalog`, attribute names via M5's `ratingAttribute`
  select, time via `formatBrewDuration`, date via `DateFormat.yMMMd(locale)` on `brewedAt.toLocal()`.
- **Recipe chips:** add to `lib/core/equipment/brew_values_format.dart`
  `List<String> brewValuesParts(AppLocalizations l10n, BrewValues v, {RatioBasis? basis, String? grinderLabel})`
  holding today's logic; `brewValuesSummary` becomes `brewValuesParts(...).join(' · ')` (M3 tests pass
  untouched). The card adds the total time part when `totalTimeMs != null`. Values shown = the stored ones
  (`brew.values`), like the detail (B11/B14), not filtered by the method's current fields.
- **Origin line:** `[countryFlag(origin.builtInKey), originLabel, coffee.region, coffee.farm(coffee card only)]`
  non-null parts; flag and label joined by a space, the rest by ` · `. Varieties joined by `, `.
- **Flag:** new `lib/core/catalog/country_flag.dart`: `String? countryFlag(String? iso2)` — two ASCII letters
  (case-insensitive) → two regional indicator symbols (`0x1F1E6 + (c - 'A')`); anything else → `null`.
  If M10 already added a flag helper, reuse it instead and skip this file.
- **Caps (SC8):** `recipe` ≤ 6 parts (drop from the end), `flavors` ≤ 6 + a final `l10n.shareCardMore(n)`
  ("+N") when more, `lines` ≤ 3. Line/ellipsis caps are the widget's job.
- Bag-less brew: `title = methodLabel`, `eyebrow = date` only, no subtitle/lines/photo.
- Blank strings never reach the model (`blankToNull`).

## 3. Rendering and delivery (ADR-0030)

### 3.1 Card — `lib/features/share/ui/share_card.dart` (Dario layout, Sergio wiring)
`ShareCard({required ShareCardData data, required ShareCardOptions options, ImageProvider? photo})`:
- `const Size shareCardSize = Size(360, 450); const double shareCardPixelRatio = 3;` (1080 × 1350).
- `SizedBox.fromSize(shareCardSize)` → `Theme(data: options.brightness == Brightness.dark ? AppTheme.dark() : AppTheme.light())`
  → `MediaQuery.withNoTextScaling` → `ColoredBox(surface)` → `Padding(Spacing.l)` → `Column`:
  1. Photo band (when `options.photo && photo != null`): height 132, full width, `Radii.card` corners,
     `BoxFit.cover`, `Image(gaplessPlayback: true)`.
  2. `Expanded` → `FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.topLeft)` → `SizedBox(width: 312)`
     → body `Column(crossAxisAlignment: start, spacing: Spacing.s)`:
     - eyebrow row: 32 dp circle (`surfaceContainer`, `outlineVariant` hairline) with `data.icon` in
       `secondary` (shown only without photo band) + eyebrow `labelLarge` `onSurfaceVariant`;
     - title row: title `headlineSmall` w600 `onSurface` (2 lines) `Expanded` + score block when `score != null`
       (`displayMedium` tabular figures `onSurface` + `shareCardOutOf` "/10" `titleMedium` `onSurfaceVariant`);
     - subtitle `titleSmall` `onSurfaceVariant`; each of `lines` `bodyMedium` 1 line;
     - recipe: `Wrap(spacing: Spacing.xs)` of `StatusChip(tone: neutral)`;
     - `tasteLine` `bodySmall` `onSurfaceVariant`;
     - flavors: `Wrap` of `StatusChip(tone: positive)` (green = flavor tags, DESIGN.md);
     - notes (when `options.notes`): `Icons.format_quote` 16 dp `tertiary` + `bodyMedium` italic, 4 lines.
  3. Footer: hairline `outlineVariant`, then `Row(CoffeeMark(size: 18), appTitle labelMedium onSurfaceVariant)`.
- No colors, sizes or spacings outside theme roles and `tokens.dart` (add `Sizes.shareCardPhoto = 132` and
  the two constants above to `tokens.dart` if Dario prefers; one place only).
- Red (`primary`) does not appear on the card except inside the mark (SC13).

### 3.2 Capture — `lib/features/share/ui/share_card_capture.dart`
```dart
/// PNG bytes of the RepaintBoundary under [key], at 1080 × 1350 (ADR-0030).
Future<Uint8List> captureShareCard(GlobalKey key);
```
`await WidgetsBinding.instance.endOfFrame` → `RenderRepaintBoundary.toImage(pixelRatio: shareCardPixelRatio)`
→ `toByteData(format: ImageByteFormat.png)` → `image.dispose()` in `finally`. Null bytes → `StateError`.

### 3.3 Delivery — M6 `DataTransfer` (extend, do not copy)
- Extract from M6's private export-dir code: `Future<File> newExportFile(String fileName)` (empties
  `<temp>/exports/` as today, returns the file inside it) and, in `lib/core/export/export_names.dart`,
  `String exportStamp(DateTime local)` (`yyyyMMdd-HHmm`, used by E3 names and SC11). `buildBackup` and
  `buildBrewsCsv` use them.
- Share: `file = newExportFile('coffee-diary-card-${exportStamp(now)}.png')`, write bytes,
  `DataTransfer.deliver(file, ExportDestination.share|saveAs, 'image/png')`; after a save →
  `exportSaved` SnackBar. Failures → `shareCardFailed`. The work runs in `runWithProgress(shareCardWorking)`.

## 4. UI

### 4.1 Kit — `lib/core/ui/` (Dario)
- `coffee_mark.dart` (ADR-0031): `class CoffeeMarkColors { ink, accent, paper? }` with
  `CoffeeMarkColors.of(ColorScheme)` (ink = `onSurface`, accent = `primary`, paper = null) and
  `CoffeeMarkColors.brandLight` / `brandDark` (Carta hex values from `theme.dart`, which stays the only file
  with hex values — expose them there as `static const`); `void paintCoffeeMark(Canvas c, Size s, CoffeeMarkColors k)`
  — primitives only (rounded rects, circles, arcs, one path for the ribbon), stroke widths proportional to
  `s.shortestSide`, the mark centred within 0.61 × size (Android 66/108 safe zone) when `paper != null`;
  `CoffeeMark({double size = 24, CoffeeMarkColors? colors, String? semanticLabel})` (`CustomPaint`).
  `const CoffeeMarkColors` and the painter are pure, so M11's tool can call `paintCoffeeMark` directly.
- `handed.dart`: `HandedActionPair({required Widget primary, Widget? secondary})` = the M4 timer-bar row
  (inside `HandedActionArea`, `Spacing.m` apart, secondary on the inner side: left of the primary for
  right/center, right of it for left handedness). `BrewTimerBar` switches to it with no visual change
  (second use → extract).
- DESIGN.md: card anatomy (§3.1), `CoffeeMark` and its red exception, `HandedActionPair`.

### 4.2 Preview — `lib/features/share/ui/share_card_screen.dart` (Sergio, ≲ 300 lines)
```dart
sealed class ShareTarget { const ShareTarget(); }
final class ShareBrew extends ShareTarget { const ShareBrew(this.brewId); final String brewId; }
final class ShareCoffee extends ShareTarget { const ShareCoffee(this.coffeeId); final String coffeeId; }
class ShareCardScreen extends ConsumerStatefulWidget { const ShareCardScreen({required this.target, super.key}); }
```
- Loads once (like M5's rating screen): brew → `brewEntryProvider` + `ratingEntryProvider` +
  `coffeeViewProvider(coffee.id)` when the brew has a bag; coffee → `coffeeViewProvider`. Loading =
  `Scaffold(appBar: AppBar())` + spinner; missing → pop + SnackBar (`brewMissing` / reuse M2's
  coffee-missing text if any, else `commonLoadError`).
- Body: `Column` → `Expanded(Center(FittedBox(contain) → RepaintBoundary(key) → ShareCard))` with
  `Semantics(image: true, label: shareCardSemantics(title))` around an `ExcludeSemantics`; under it the
  options: `SegmentedButton<Brightness>` (`settingsThemeLight` / `settingsThemeDark`), `SwitchListTile`
  `shareCardPhoto` (only `data.hasPhoto`), `shareCardNotes` (only `data.hasNotes`).
- Bottom: `HandedActionPair(primary: FilledButton.icon(share, exportShare), secondary:
  FilledButton.tonalIcon(save, exportSaveAs))`, both disabled while the photo is precaching or a capture
  runs. Photo provider: `ResizeImage(FileImage(store.fileOf(path)), width: 1080)`, precached in
  `didChangeDependencies`; a missing/undecodable file → card without photo and no Photo switch.
- Fits 360 × 640 with no scrolling (card area flexible); landscape: the card shrinks, options stay usable.

### 4.3 Entry points (Sergio)
- `brew_detail_screen.dart` and `coffee_detail_screen.dart`: an `IconButton(Icons.share_outlined, tooltip:
  shareCardAction)` before the existing app-bar menu → `context.push(AppRoutes.brewShare(id) / coffeeShare(id))`.
  The features import only `AppRoutes` (no `share/ui` import).

### 4.4 Routes — `lib/app/router.dart`
Top level, outside the shell: `/brews/:brewId/share` → `ShareCardScreen(target: ShareBrew(id))`
(`AppRoutes.brewShare`), `/coffees/:coffeeId/share` → `ShareCardScreen(target: ShareCoffee(id))`
(`AppRoutes.coffeeShare`); declared after the existing `/brews/:brewId/...` and `/coffees/:coffeeId/...` routes.

## 5. Strings (EN template + IT), Dario
Reused: `appTitle`, `settingsThemeLight`, `settingsThemeDark`, `exportShare`, `exportSaveAs`, `exportSaved`,
`brewMissing`, `commonLoadError`, `ratingAttribute`, `brewRatioValue`, units.
New: `shareCardAction` ("Share card"), `shareCardTitle` ("Share card"), `shareCardPhoto` ("Photo"),
`shareCardNotes` ("Notes"), `shareCardOutOf` ("/10"), `shareCardMore` (`{count}` int: "+{count}"),
`shareCardWorking` ("Preparing the image…"), `shareCardFailed` ("Couldn't create the image. Try again."),
`shareCardSemantics` (`{title}`: "Card preview: {title}"). IT: "Condividi card", "Foto", "Note", "Preparo
l’immagine…", "Impossibile creare l’immagine. Riprova.", "Anteprima della card: {title}".
iOS `InfoPlist.strings`: `NSPhotoLibraryAddUsageDescription` = "Saves the cards you choose to your photo
library." / "Salva nella libreria foto le card che scegli."

## 6. Deferred (not M9)
- Share from a list without preview (ADR-0030 option B); story format 9:16; more themes or a photo
  full-bleed variant; remembering options (would be a setting → export).
- Coffee card stats ("12 brews · avg 7.8") — one mapper line over M8's per-coffee aggregate, after the owner
  test if wanted. Brew photos (M7 deferred).
- Bundled brand font (whole app, DESIGN.md).

## 7. Tasks (order: S1 ∥ D1 → S2; Tommaso after S1)

**S1 — Sergio (data + delivery):** §2 model and mappers; `brewValuesParts`; `countryFlag`; §3.3
`newExportFile`/`exportStamp` extraction in M6 code; iOS Info.plist key + strings.
AC: `flutter analyze` 0; M3/M6 tests unchanged and green; mappers have no widget import except `IconData`.

**D1 — Dario (kit + card):** `coffee_mark.dart`, `HandedActionPair` (+ `BrewTimerBar` switched),
`share_card.dart` layout (§3.1), ARB keys EN + IT, DESIGN.md section.
AC: the card at 360 × 450 renders the "worst case" fixture (§8) without overflow in EN and IT, light and
dark; no hex value outside `theme.dart`.

**S2 — Sergio (screen):** capture, preview screen, entry points, routes.
AC: share and save run through `FileTransfer` with `image/png` and a file in `<temp>/exports/`; buttons
disabled while busy; handed in 3 modes.

**T — Tommaso:**
- `share_card_mapper_test`: rated brew (all parts, order, ≤ 6 chips + "+N"); unrated (no score/taste/tags);
  bag-less (method title, date-only eyebrow, no lines); custom origin (no flag); stored value of a field the
  method no longer lists is shown; coffee card (varieties, farm, coffee flavors, notes); IT locale date.
- `country_flag_test`: `IT`/`it` → 🇮🇹, `ET` → 🇪🇹, `''`, `I`, `ITA`, `1T`, null → null.
- `brew_values_format_test`: `brewValuesParts` parts; summary unchanged.
- `share_card_test` (widget): worst-case fixture (60-char name, 40-char roaster, 3 long lines, 6 recipe chips,
  9 flavors, 600-char notes, score 10) and minimal fixture, EN + IT, light + dark, with
  `textScaler: TextScaler.linear(2)` on the outer `MediaQuery`: no exception, size exactly 360 × 450,
  "+3" chip present, notes switch off removes the notes text.
- `share_card_capture_test` (`tester.runAsync`): PNG signature, IHDR width 1080, height 1350.
- `share_card_screen_test`: Share → `FakeFileTransfer.share` once with `image/png` and a `.png` under the
  fake temp `exports/`; Save to → `saveAs` → `exportSaved`; Photo switch only with a photo (fake file),
  Notes switch only with notes; missing brew pops; buttons on the handed side (3 modes); 360 × 640 no overflow.
- `handed_action_pair_test`: inner-side placement for the 3 modes; `brew_timer_bar_test` unchanged.
- `coffee_mark_test`: paints at 16, 108 and 1024 px without throwing.

## 8. Definition of done
- CI green; `flutter analyze` 0 issues; `dart format` clean; no schema change; no new dependency.
- EN and IT complete; every new screen has a phone-size test.
- The doc updates in §10 are applied on the branch; CHANGELOG has the M9 entry; ROADMAP shows M9 done.
- Hand-offs checked against `git diff`/`git status` by the coordinator; Rita's checklist passes.
- **Device check by the coordinator** (Android emulator + iOS simulator, results in the PR): share to a
  chat/Files, Save to…, iOS "Save Image" (permission prompt, no crash), flags visible, dark card, a coffee
  with photo. The **owner validates SC1–SC13 at the final test** (M11 §9).

## 9. What M11 gets from M9
`paintCoffeeMark` + `CoffeeMarkColors.brandLight/brandDark` (icon, splash, store graphics, About);
`HandedActionPair`; the card as a store screenshot.

## 10. Doc updates to apply (on the M9 branch)
- **ARCHITECTURE.md** (Arturo/Sergio)
  - Stack: "Share card: widget captured with `RepaintBoundary.toImage` → PNG, shared via `coffee_diary/files`
    (ADR-0030)"; remove any remaining `share_plus` mention.
  - Layout: `features/share/  # share card: data (model, mappers), ui (card, capture, preview) (ADR-0030)`;
    `core/ui/` also holds `coffee_mark.dart` (brand mark, ADR-0031); `core/catalog/` also `country_flag.dart`.
  - Rules: "Images we generate are widgets captured at a fixed logical size with no text scaling; nothing about
    them is persisted (ADR-0030)."
- **DESIGN.md** (Dario, in D1): card anatomy, `CoffeeMark` (the only decorative red), `HandedActionPair`,
  `brewValuesParts`.
- **m6-export.md §2.12** (Arturo): add `newExportFile(String)` and `exportStamp` (`export_names.dart`) to the
  `DataTransfer` contract; "exports dir is shared with the share card".
- **m4-brew.md §4.3** (Arturo): "`BrewTimerBar` uses the kit's `HandedActionPair`".
- **TESTING.md** (Tommaso): "Generated images: test content, size, PNG header and no-overflow; no goldens in CI
  (platform fonts)."
- **PRODUCT.md** (owner approval): after the final test, record validated SC-decisions under F9.
- **ROADMAP.md / CHANGELOG.md** (Carlo): M9 status and entry.
