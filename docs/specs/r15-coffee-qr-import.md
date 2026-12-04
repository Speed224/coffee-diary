# R15 — Share a coffee to import it, QR card, generated label (spec)

Owner: **Arturo** · Owner feedback round 15 (2026-12-04) · Target **1.0.0-rc.18** · Branch `feat/coffee-qr-import`
(off `main` 34503c6 = rc.17) · ADR-**0050** (coffee link + app links), ADR-**0051** (QR code), ADR-**0052**
(generated label + `coffees.labelColor`, schema **v18**).

Owner request (verbatim): "La condivisione delle card delle scorte consente anche di importare quel tipo di caffè
nel sistema. Inoltre sempre nella zona condivisione voglio poter generare e condividere un QR personalizzato da
scansionare/stampare per far importare quel tipo di caffè da altre persone." Additions: "l'utente può scegliere il
colore di sfondo dell'immagine generata così ha un minimo di personalizzazione ad occhio"; "il colore lo scegli in
un secondo momento così da non allungare i tempi quando importi. Puoi sempre modificarlo con tutti gli altri
dati. Procedi".

Goal: a coffee travels as an **https link** whose data sit in the URL **fragment** (never sent to any server).
The app opens it on an "Import coffee" preview (Android App Links); without the app it opens a static web page
that shows the coffee and links to the app. The coffee share card carries the link in the share text; a new **QR
card** encodes the same link with the app logo in the centre, light/dark, saved as a print-ready 5 × 5 cm label.
Coffees without a photo get a **generated label image** everywhere a photo would show, with a background colour
the user can pick in the coffee form.

Golden rules: offline (creating, sharing, scanning-with-the-app-installed and importing need no network); reuse
(one codec, one capture/deliver path, one label widget, the coffee header reused for the preview); lightweight
(one runtime package `qr`, one dev package `zxing2`, both justified in ADR-0051); exportable (`labelColor` is
exported in the same change; imports create ordinary rows); localized; one-hand; metric.

## 0. Decisions (IM1–IM20)

"Owner" = binding owner answer (2026-12-04). "CD" = **coordinator decision (to validate)**.

| # | Decision | Source |
|---|---|---|
| IM1 | Mechanism: `https://speed224.dev/coffee-diary/c/#<payload>`; the data are in the fragment only; no server stores or receives them. | Owner |
| IM2 | Content: name, roaster, origin, region, farm, altitude, process, roast level, varieties, flavour notes, and the label colour **only if the sender chose one**. Never: bags, stock, prices, ratings, brews, notes, photo. | Owner (fields: CD) |
| IM3 | Android: App Links (autoVerify) open the app on the Import preview, cold or warm, never replacing an open form. iOS: the link opens the web page until an Apple Developer account exists (§7.3, later). | Owner |
| IM4 | Import preview is **read-only**; one floating `+` (`addIcon`, tooltip "Import coffee") at the handedness position imports in one tap, then the new coffee's detail replaces the preview with a "Coffee imported" snackbar. Editing (colour included) happens later in the coffee form. No colour step. | Owner (one tap, colour later) + CD (`+`, read-only) |
| IM5 | Duplicate check: a coffee with the same folded name **and** folded roaster (blank = blank) shows "You already have {name}" + "Open yours" (`HandedAlign`); `+` still imports a second copy. | CD |
| IM6 | Catalog values: built-ins travel as keys and map to the built-in row; custom/synced values travel as labels and resolve to a built-in with that label in any app locale, else an existing custom or synced value with that folded label, else a **new custom value** ("Yours"). The preview lists the values it will add ("New in your lists: …"). | CD |
| IM7 | Invalid link → "This link isn't a Coffee Diary coffee"; newer format → "This coffee needs a newer version of Coffee Diary"; unreadable optional fields are left out with "Some details couldn't be read and were left out". | CD |
| IM8 | QR: error correction **H**, link ≤ **280 bytes** (QR version ≤ 17, 85 modules), app logo in the centre (knockout ≈ 22 % of the side, ≈ 5 % of modules); measured to decode with knockouts up to 30 % of the side (ADR-0051). | Owner (logo, high EC) + CD (numbers) |
| IM9 | Too long: per-field caps, then a fixed drop order (§1.4) until the link fits; the QR screen and the share preview say "Some details were left out to fit the code". The share-text link is the same link (one codec). | CD |
| IM10 | QR card: square, Carta light or dark (dark = dark frame around a light QR tile, so every scanner reads it), no text (name/roaster under the QR = open option, default off). | Owner (colours, no text) + CD (dark tile) |
| IM11 | QR output: one PNG **1181 × 1181 px** with a 600 dpi `pHYs` chunk = **5 × 5 cm** when printed at its native size; used for Share and Save (Gallery / Choose location), like the share card. | Owner (label) + CD (size) |
| IM12 | Entry points: "QR code" in the coffee menu (Stock card 3-dot/long-press and coffee detail menu) and a QR icon in the app bar of the **coffee** share-card preview. | CD |
| IM13 | Coffee share card: Share sends the PNG **plus a text** "{name}: add it to your Coffee Diary {link}" while the new "Import link" switch is on (default on). Save sends the image only. The brew card has no link (open option). | Owner (link in text) + CD (switch, brew card) |
| IM14 | Generated label for every coffee without a usable photo (none, or the file is missing or unreadable): coffee detail, Stock card thumbnail, share-card image band (coffee card and brew card with a bag), import preview. Drawn on the fly, never stored. | Owner |
| IM15 | Label colour: 8 Carta swatches (Paper, Latte, Ochre, Sage, Sky, Terracotta, Forest, Espresso), each with its own ink (contrast ≥ 4.5 : 1, tested) + "Automatic" (default, derived from name + roaster). Picked in the coffee form only ("Label colour" picker after the photo). | Owner (pick, form) + CD (palette, derivation) |
| IM16 | The share-card switch "Photo" becomes "Image" / "Immagine" and shows whenever the band has a photo **or** a generated label (default on). | CD |
| IM17 | Web page `/coffee-diary/c/`: static, decodes the fragment in the browser, no external request (no CDN, no fonts, no analytics), `noindex`, `no-referrer`; shows the generated label + details; buttons "Open in Coffee Diary" (Android), "Get it on Google Play" (closed-test opt-in link for now), "Download from GitHub"; EN with one IT line. | Owner + CD (details) |
| IM18 | Privacy policy (web + `docs/store/privacy-policy.html` + in-app text) gains "Coffee links and QR codes": the details sit after `#`, browsers never send that part, the server only sees a page request. Play Data safety unchanged (nothing collected). | CD |
| IM19 | An unknown built-in key (sender on a newer app) imports as a custom value named from the key ("pinkBourbon" → "Pink bourbon"); a built-in key is never invented. | CD |
| IM20 | Not in R15: scanning a QR inside the app, pasting a link, sharing several coffees, recipes/waters links, iOS universal links, name/roaster under the QR, link on the brew card. | CD |

## 1. Link format v1 — `lib/core/coffee_link/coffee_link.dart` (pure Dart, Sergio)

### 1.1 Shape
```
https://speed224.dev/coffee-diary/c/#1~<name>~<roaster>~<origin>~<region>~<farm>~<altitude>~<process>~<roast>~<varieties>~<flavours>~<colour>
```
- Prefix constant `coffeeLinkBase = 'https://speed224.dev/coffee-diary/c/'` (37 bytes with `#`). Fields after `#` are
  separated by `~`; field 0 is the **format version** (`1`). Trailing empty fields are trimmed (`1~Name` is valid).
- **Text values** (name, roaster, region, farm, custom labels): UTF-8, then every byte outside `[A-Za-z0-9._-]` is
  `%XX` (upper-case hex), except space → `+`. So `~ , * + %` inside values are always escaped. The alphabet of a link
  is `A–Z a–z 0–9 . _ - ~ , * + %`, all kept by Android `Patterns.WEB_URL`, iOS data detectors and chat linkifiers.
- **Catalog values** (origin, process, roast, each variety, each flavour): a built-in **key** as stored
  (`ET`, `washed`, `ethiopianLandrace`; matches `^[A-Za-z0-9]{1,40}$`), or `*` + an encoded **label** for a
  custom/synced value (`*Geisha+1931`). Lists use `,`.
- **Altitude:** `1900` (single) or `1600-1800` (range), metres, the `Altitude` rules (`checkAltitude`).
- **Colour:** one letter, `LabelColor.code` (§5.1), only when the coffee has a chosen colour (`labelColor != null`).

Example (realistic coffee, 182 bytes, QR version 14 at H):
`https://speed224.dev/coffee-diary/c/#1~Ethiopia+Guji+Hambela~Gardelli+Specialty+Coffees~ET~Guji~Hambela+Wamena~1900-2200~washed~light~ethiopianLandrace~jasmine,bergamot,peach,honey~o`

### 1.2 Types
```dart
/// A catalog value in a link: a built-in key or a custom label (exactly one is set).
@immutable
class CoffeeLinkValue {
  const CoffeeLinkValue.builtIn(String this.key) : label = null;
  const CoffeeLinkValue.custom(String this.label) : key = null;
  final String? key; final String? label;
}

/// The coffee carried by a link (format v1).
@immutable
class CoffeeLink {
  const CoffeeLink({required this.name, this.roaster, this.origin, this.region, this.farm, this.altitude,
    this.process, this.roastLevel, this.varieties = const [], this.flavors = const [], this.labelColor});
  final String name; final String? roaster; final CoffeeLinkValue? origin; final String? region;
  final String? farm; final Altitude? altitude; final CoffeeLinkValue? process; final CoffeeLinkValue? roastLevel;
  final List<CoffeeLinkValue> varieties; final List<CoffeeLinkValue> flavors; final LabelColor? labelColor;
}

/// The link of [coffee] and whether something was cut or left out to fit (§1.4).
({String url, bool shortened}) encodeCoffeeLink(CoffeeLink coffee);

sealed class CoffeeLinkResult {}
final class CoffeeLinkOk extends CoffeeLinkResult { final CoffeeLink coffee; final bool partial; }
final class CoffeeLinkInvalid extends CoffeeLinkResult {}
final class CoffeeLinkTooNew extends CoffeeLinkResult {}

/// Reads [url]; never throws.
CoffeeLinkResult decodeCoffeeLink(String url);

const int coffeeLinkVersion = 1;
const int maxCoffeeLinkBytes = 280; // QR version 17 at level H (ADR-0051)
```
`Altitude` is `core/stock/altitude.dart`; `LabelColor` is `core/stock/label_color.dart` (§5.1). The codec imports
nothing from Flutter, drift or l10n.

### 1.3 Decode rules
- `Uri.tryParse`; scheme `https`, host `speed224.dev` (case-insensitive), path `/coffee-diary/c/` or
  `/coffee-diary/c`, a fragment present, total length ≤ 4096; else **Invalid**.
- Field 0 must be a positive integer: `> coffeeLinkVersion` → **TooNew**; not a number → **Invalid**.
- Extra fields after field 11 are ignored (a later v1 may add optional tail fields without a version bump).
- Text: `+` → space, then percent-decode as UTF-8; control characters removed, whitespace runs collapsed, trimmed,
  blank → null, longer than 200 characters → cut. A malformed escape drops **that field** (partial).
- Name blank or unreadable → **Invalid**.
- Catalog value: `*label` → custom (blank label dropped); else a key matching the pattern → built-in; else dropped
  (partial). Origin keys must be two letters (upper-cased). Lists: at most 10 entries (varieties, flavours; a further entry is dropped and sets `partial`), duplicates removed.
  Text also loses bidi overrides/isolates (U+202A-202E, U+2066-2069) and zero-width characters (U+200B-200F).
- Altitude: digits, optional `-` digits, then `checkAltitude`; anything else dropped (partial).
- Colour: a known `LabelColor.code` → that colour; unknown → null (not partial: newer palette).
- `partial` = at least one field was dropped.

### 1.4 Encode rules (fit for the QR)
1. Caps in **encoded bytes**, cut at a code-point boundary (never inside an escape): name 90, roaster 60, every
   other text and each custom label 45; at most 4 varieties and 6 flavours (the share-card cap), in the coffee's
   display order (`sortCatalog`).
2. While the URL is longer than `maxCoffeeLinkBytes`, drop in this order, one step at a time: the last flavour
   (repeat), the last variety (repeat), farm, region.
3. Still too long: name → 60 bytes, roaster → 40, custom origin/process/roast labels → 20 each (one step).
   Proven to fit: a test with every field at its cap in 4-byte characters stays ≤ 280.
- `shortened` = any cut or drop happened. Encoding is deterministic (same coffee → same link).
- Built-in values always travel as keys (language-neutral), even when the sender's app is in Italian.

### 1.5 Measurements (ADR-0051)
| Coffee | Link bytes | QR at H | Modules |
|---|---|---|---|
| Minimal (name, roaster, origin, process, roast) | ~82 | v8 | 49 |
| Realistic (example above) | 182 | v14 | 73 |
| Rich (accents, en dash, 3 customs, 6 flavours, colour) | 278 | v17 | 85 |
| Cap | 280 | v17 | 85 |
The text form beats base64 JSON (272 → v17) and deflate + base64 (222 → v16) on the realistic coffee, and the web
page needs no decompressor.

## 2. Android App Links and launch handling (ADR-0050; Sergio)

### 2.1 Manifest (`android/app/src/main/AndroidManifest.xml`)
- Rename `ShortcutTrampolineActivity` → **`LaunchTrampolineActivity`** (class, manifest, `res/xml/shortcuts.xml`
  `targetClass`). It stays **not exported** (shortcuts are started by the launcher as the app).
- Add an exported **`activity-alias`** `.CoffeeLinkActivity` → `targetActivity=".LaunchTrampolineActivity"` with:
  ```xml
  <intent-filter android:autoVerify="true">
      <action android:name="android.intent.action.VIEW" />
      <category android:name="android.intent.category.DEFAULT" />
      <category android:name="android.intent.category.BROWSABLE" />
      <data android:scheme="https" android:host="speed224.dev" android:path="/coffee-diary/c/" />
      <data android:scheme="https" android:host="speed224.dev" android:path="/coffee-diary/c" />
  </intent-filter>
  ```
  The alias inherits the trampoline's no-UI theme, `noHistory`, `excludeFromRecents`, empty `taskAffinity`.
- On `MainActivity`: `<meta-data android:name="flutter_deeplinking_enabled" android:value="false" />` (Flutter's
  own deep linking would `go` to the path and drop the stack; ADR-0050).
- No new permission (the release allowlist is unchanged).

### 2.2 Trampoline (`LaunchTrampolineActivity.kt`)
- `ACTION_NEW_BREW` → extra `coffee_diary.launchAction = "newBrew"` (unchanged).
- `ACTION_VIEW` with `data.scheme == "https"`, host `speed224.dev`, path starting `/coffee-diary/c`: the link =
  `data.toString()`; when the data has no fragment and the intent has the string extra
  **`coffee_diary.fragment`** (set by the web page's `intent:` URL, §7.1), link = `"$data#$fragment"`. Links
  longer than 4096 characters are ignored. Forward with `coffee_diary.launchAction = "openLink"` and
  **`coffee_diary.launchLink`** = link; same flags as today (`NEW_TASK | SINGLE_TOP | REORDER_TO_FRONT`, no data
  URI on the MainActivity intent).
- Anything else: `finish()` only.

### 2.3 Channel `coffee_diary/launch` (ADR-0045 extended)
- Native `LaunchChannel.kt`: the pending value becomes a map `{"action": String, "link": String?}`; `read` takes
  both extras and removes them; `take` returns the map (or null). iOS `LaunchChannel.swift` keeps returning the
  plain string `"newBrew"` (no links on iOS yet); Dart accepts both shapes.
- Dart `core/platform/launch_actions.dart`:
  ```dart
  enum LaunchAction { newBrew, openLink }
  typedef LaunchRequest = ({LaunchAction action, String? link});
  abstract interface class LaunchActions { Future<LaunchRequest?> take(); Stream<void> get launched; }
  ```
  `openLink` without a link, an unknown name or a wrong shape → null (best effort, as today).
- `app/launch_action_host.dart`: `launchActionRoute` stays the one switch (`openLink` → `AppRoutes.coffeeImport`).
  For `openLink` the link goes as `extra`. If the route on top is already `coffeeImport`, `pushReplacement`
  (a second link replaces the first preview, never stacks); otherwise `push` (an open form, a running timer or
  any screen stays underneath). `newBrew` keeps its "skip if on top" rule.

### 2.4 Route (`lib/app/router.dart`)
`AppRoutes.coffeeImport = '/coffees/import'`, declared **before** `/coffees/:coffeeId`; `redirect` to the diary
when `extra` is not a `String` (restored state); builder `CoffeeImportScreen(link: state.extra as String)`.
Also `AppRoutes.coffeeQr(id) = '/coffees/$id/qr'` → `QrCardScreen(coffeeId: id)` (§4).

## 3. Import — `lib/features/stock/` (Sergio)

### 3.1 Importer — `data/coffee_link_import.dart`
```dart
/// What an import would do; nothing is written to build it.
class CoffeeImportPlan {
  final CoffeeLink coffee; final bool partial;
  final CoffeeView preview;          // unsaved row (id '') + resolved/transient CatalogItems, for CoffeeHeader
  final List<String> newValues;      // labels that will become custom values, in field order
  final String? existingCoffeeId;    // IM5 match
}
class CoffeeLinkImporter {
  CoffeeLinkImporter(this._db, this._coffees, this._catalog, this._builtInIndex, {DateTime Function()? now});
  Future<CoffeeImportPlan> plan(CoffeeLink coffee);
  /// Resolves the values (creating customs) and creates the coffee in ONE transaction; returns its id.
  Future<String> apply(CoffeeLink coffee);
}
```
- **Resolution (IM6)**, one function used by `plan` (read-only) and `apply` (creates):
  1. built-in key known for the kind → id `<kind>:<key>` (`CatalogRepository.builtInId`); unknown key → custom
     label from the key (IM19: split before capitals and digits, first letter upper-case, rest lower-case);
  2. label → `builtInIndex[kind][syncNameKey(label)]` (built-in labels in **every** app locale) → built-in;
  3. label → existing non-built-in value of the kind with the same `foldForSearch` label (custom or synced) → it;
  4. else a new custom value via `CatalogRepository.createCustom` (apply only; listed in `newValues` by plan).
- `builtInIndex`: new `lib/core/catalog/catalog_label_index.dart`,
  `Map<CatalogKind, Map<String, String>> builtInLabelIndex(List<AppLocalizations> l10ns)` (name key → builtInKey)
  + provider `builtInLabelIndexProvider`. `syncBuiltInLabelsProvider` is rewritten on top of it (its sets = the
  maps' keys), so there is one place that lists built-in labels in every locale.
- `apply`: `_db.transaction` → resolve → `CoffeesRepository.create(CoffeeDraft(...))` (nested transaction =
  savepoint in drift; verify with the test). Single kinds keep one value; lists keep order, duplicates removed.
  `labelColor` from the link (null = Automatic). No lot, no photo, no notes.
- Duplicate check (IM5): `foldForSearch(name)` and `foldForSearch(roaster ?? '')` against every coffee; first
  match by `createdAt`.
- Provider `coffeeLinkImporterProvider` in `data/coffees_providers.dart`.

### 3.2 Screen — `ui/coffee_import_screen.dart` (≲ 200 lines)
- `CoffeeImportScreen({required String link})`: `decodeCoffeeLink` once; `Ok` → a `FutureProvider` builds the plan.
- **Invalid / TooNew:** `Scaffold(AppBar(title: coffeeImportTitle))` + `EmptyState` with the message (IM7). Back
  leaves (no FAB).
- **Ok:** `FloatingActionScaffold` (handedness) with app bar `coffeeImportTitle` and a `HelpButton` ("?" →
  `coffeeImportHelp`: what is and is not imported). Body (scrollable):
  1. `CoffeeHeader(view: plan.preview)` — reused as is: the generated label in the photo slot (§5), name, the rows,
     flavour chips. The header must accept an unsaved view (no provider lookups by id).
  2. Hints (`bodySmall`, `onSurfaceVariant`): `coffeeImportPartial` when partial;
     `coffeeImportNewValues(values)` when `newValues` is non-empty.
  3. When `existingCoffeeId != null`: `coffeeImportExists(name)` + `HandedAlign(TextButton(coffeeImportOpen))` →
     `context.pushReplacement(AppRoutes.coffee(id))`.
  4. Bottom padding for the FAB.
- FAB: `IconFab(icon: addIcon, label: coffeeImportAction, onPressed: busy ? null : _import)`. `_import` →
  `apply` → `pushReplacement(AppRoutes.coffee(id))` + `snack(coffeeImportDone)`. A failure → `commonLoadError`
  snackbar, the FAB comes back.
- Nothing is written before the tap. The screen uses no colour picker (IM4).

## 4. QR card and sharing — `lib/features/share/` (Dario kit, Sergio wiring)

### 4.1 Link from a coffee — `data/coffee_link_mapper.dart`
`CoffeeLink coffeeLinkOf(CoffeeView view)`: built-ins → keys, customs and synced values → labels, varieties and
flavours in display order (`sortCatalog` needs `AppLocalizations`: pass it), `labelColor` = the stored name parsed
by `LabelColor.tryParse` (unknown → null). Used by the share card text and the QR card.

### 4.2 QR painter — `lib/core/ui/qr_code_view.dart` (Dario, kit, pure)
```dart
class QrCodeView extends StatelessWidget {
  const QrCodeView({required this.data, required this.ink, required this.paper,
    this.markColors, this.snapRatio, this.semanticLabel, super.key});
  final String data; final Color ink; final Color paper; final CoffeeMarkColors? markColors;
  final double? snapRatio; final String? semanticLabel;
}
```
- `QrImage(QrCode(payload: QrPayload.fromString(data), errorCorrectLevel: QrErrorCorrectLevel.high))` built once
  per `data` (memoised in a small `StatefulWidget` or by `data` equality).
- Paints a quiet zone of **4 modules** in `paper`, dark modules in `ink` as **one `Path`** with
  `isAntiAlias = false` (no seams); with `snapRatio`, the module size is floored to whole physical pixels at that
  ratio and the symbol is centred.
- Logo knockout: a centred square of `k` modules, `k` = the odd number ≥ `0.22 × moduleCount`, filled with
  `paper`, never covering a finder pattern (only possible for tiny versions; assert); inside it
  `paintCoffeeMark` at 80 % of the knockout with `markColors ?? CoffeeMarkColors.brandLight` minus its paper.
- No text, no colours outside the arguments.

### 4.3 QR card — `ui/qr_card.dart`
- `const Size qrCardSize = Size(360, 360); const int qrCardPixels = 1181; const int qrCardDpi = 600;`
  `double get qrCardPixelRatio => qrCardPixels / qrCardSize.width;` (≈ 3.2806, 5.00 cm at 600 dpi).
- `QrCard({required String link, required Brightness brightness})`: own `Theme` (`AppTheme.light()/dark()`),
  `ColoredBox(surface)` with `Radii.card` corners, transparent outside (ADR-0030 amendment);
  padding `Spacing.m`; a **paper tile** (`BrandColors.paper`, `Radii.field`) holding `QrCodeView(ink:
  BrandColors.ink, paper: BrandColors.paper, snapRatio: qrCardPixelRatio)`. Light: the tile = the surface (no
  visible edge). Dark: night-paper frame around the light tile (IM10).
- No text (IM10). Semantics `coffeeQrSemantics(name)` on the preview.

### 4.4 One preview/delivery for both images
Extract the capture → file → Share / Save (Gallery or Choose location) machinery of `share_card_preview.dart`
into `ui/image_share_actions.dart` (one implementation; the share card and the QR card use it):
- generalise `captureShareCard(key, {background, pixelRatio = shareCardPixelRatio})`;
- `FileTransfer.share(File, {required String mimeType, String? text})` and `DataTransfer.deliver(..., {String?
  text})`: Android `Intent.EXTRA_TEXT` next to `EXTRA_STREAM`; iOS the string as a second activity item. Per
  platform (IM13): WhatsApp/Telegram/Messages put the text as caption or a second message, Mail in the body,
  Instagram and "Save Image" ignore it (fine: the image still works).
- After capture, the QR PNG goes through `withPngDensity(png, dpi: qrCardDpi)` (new
  `lib/core/export/png_density.dart`: inserts or replaces a `pHYs` chunk right after `IHDR`, unit metre,
  `round(dpi / 0.0254)` = 23622 px/m, CRC with `Crc32` from `zip.dart`).
- File names in `core/export/export_names.dart`: `qrCardFileName(DateTime now)` →
  `coffee-diary-qr-YYYYMMDD-HHmm.png`.
- Existing share-card tests pass unchanged (except the IM16 string).

### 4.5 QR screen — `ui/qr_card_screen.dart`
- `QrCardScreen({required String coffeeId})`: watches `coffeeViewProvider`; missing → pop + `commonLoadError`
  (as the share screen). Link = `encodeCoffeeLink(coffeeLinkOf(view))`.
- Body: the card scaled to fit (`FittedBox` → frame → `RepaintBoundary`), then the light/dark `IconButton`
  (same control as the share card, hand side), a `HelpHint` line `coffeeQrPrintHint` ("Saved as a 5 × 5 cm
  label for printing") and, when `shortened`, `coffeeQrShortened`.
- Bottom `HandedActionPair`: Share (image + `coffeeShareText(name, link)`) and Save (Gallery / Choose location).

### 4.6 Share card changes
- `ShareCardData` gains `CoffeeLabelData? label` (§5.2) and `String? link` (coffee card only);
  `hasImage = photoPath != null || label != null`; the band draws the photo, or `CoffeeLabelArt` when there is no
  usable photo. Brew card: the band of the brew's coffee (photo or label); bag-less brew: no band (unchanged).
- `ShareCardOptions.link` (default true); the switch "Import link" shows for the coffee card only; the "Photo"
  switch becomes "Image" and shows when `hasImage` (IM16).
- Coffee target: an app-bar `IconButton(Icons.qr_code_2, tooltip: coffeeQrAction)` → `AppRoutes.coffeeQr(id)`.
- `coffeeActions` (`features/stock/ui/stock_actions.dart`): new `EntityAction(Icons.qr_code_2, coffeeQrAction)`
  right after "Share card" (always shown, also on the detail menu).

## 5. Generated label and label colour (ADR-0052)

### 5.1 Colour — `lib/core/stock/label_color.dart` (pure Dart, Sergio)
```dart
enum LabelColor {
  paper('p'), latte('l'), ochre('o'), sage('s'), sky('k'), terracotta('t'), forest('f'), espresso('e');
  const LabelColor(this.code);
  final String code;                                  // link letter (§1.1), never changes
  static LabelColor? tryParse(String? name);          // stored name → value; unknown → null
  static LabelColor? fromCode(String code);
}
/// The Automatic colour: FNV-1a 32-bit over UTF-8 of
/// `foldForSearch(name) + '\n' + foldForSearch(roaster ?? '')`, modulo 8, in enum order.
LabelColor defaultLabelColor(String name, String? roaster);
LabelColor effectiveLabelColor(Coffee coffee); // tryParse(coffee.labelColor) ?? default
```
Swatch colours live **only in `theme.dart`** (`LabelSwatch {Color background, Color ink}`,
`labelSwatchOf(LabelColor)`); proposed values (Dario may tune; the contrast test is the rule):

| Swatch | Background | Ink | Contrast |
|---|---|---|---|
| Paper / Carta | `#F3EADB` | Carta ink `#2B1E18` | 13.5 |
| Latte / Latte | `#E3CBA8` | ink | 10.3 |
| Ochre / Ocra | `#D9A441` | ink | 7.2 |
| Sage / Salvia | `#BCC9A8` | ink | 9.3 |
| Sky / Cielo | `#BCCFD8` | ink | 10.0 |
| Terracotta / Terracotta | `#9E4F37` | paper `#FAF7F2` | 5.4 |
| Forest / Bosco | `#4D6B3F` | paper | 5.6 |
| Espresso / Espresso | `#2B1E18` | night ink `#F1E9E2` | 15.1 |

The label keeps its colours in light and dark app themes (like a photo).

### 5.2 Label widget — `lib/core/ui/coffee_label_art.dart` (Dario, kit, pure)
```dart
@immutable
class CoffeeLabelData {               // built by coffeeLabelData() in core/stock/coffee_label.dart (Sergio)
  final String name; final String? roaster; final String? origin; // origin = flag emoji + label, or label
  final LabelColor color;
}
class CoffeeLabelArt extends StatelessWidget {
  const CoffeeLabelArt({required this.data, this.semanticLabel, super.key});
}
```
- One widget, layout by size (`LayoutBuilder`), never overflowing, no text scaling inside (it is a picture):
  **compact** (shortest side < 96 dp: Stock thumbnail): swatch + up to two initials of the name, centred;
  **band** (aspect > 1.8: share-card band): name (≤ 2 lines) + roaster + origin on the left, the coffee mark on the
  right; **full** (otherwise: detail header, import preview): origin line, name (≤ 3 lines, scale-down), roaster,
  a hairline inner frame like a paper label, a small coffee mark in a corner.
- Colours: swatch background and ink only (ink at reduced alpha for secondary lines and the mark; the mark's
  ribbon keeps the ink colour, no red). Platform font, theme text styles with fixed sizes.
- `coffeeLabelData(AppLocalizations l10n, CoffeeView view)`: name, roaster, origin with `countryFlag`, the
  effective colour. Unsaved previews (import) use the same function.

### 5.3 Where it shows (IM14) — no per-screen copies
- `PhotoField` and `PhotoThumb` gain `Widget? fallback`: shown instead of the empty/broken state when the file is
  null or fails to decode; `PhotoThumb.file` becomes nullable. The coffee form passes no fallback (it keeps
  "Add photo").
- `CoffeeHeader`: always a `PhotoField`; `fallback: CoffeeLabelArt(...)`; tap opens the viewer only for a real
  photo. `CoffeeStockCard`: `leading` is always a `PhotoThumb` with the label fallback.
- Share card band and import preview: §4.6, §3.2.

### 5.4 Coffee form
"Label colour" / "Colore etichetta" `PickerField` right after the photo, leading = a 24 dp swatch dot, value
"Automatic (Sage)" or the swatch name; opens `showChoiceSheet<LabelColor?>` (Automatic first, then the 8 swatches,
each with its dot; tap picks and closes). `CoffeeDraft.labelColor` (String?, the enum name) is written by
`create`/`update`. The coffee detail has no picker (owner: "modificarlo con tutti gli altri dati").

### 5.5 Schema v18 and export (golden rule 4)
- `coffees.labelColor` TEXT nullable (null = Automatic). `latestSchemaVersion = 18`; step `from17To18`:
  `m.addColumn(schema.coffees, schema.coffees.labelColor)`; `make-migrations` snapshot `drift_schema_v18.json`.
- Export: `coffees[].labelColor` (string or null). `exportSteps[17]` = identity (absent in v17 = null); fixture
  `test/fixtures/export/v17.json`. Import check: null or a string of 1–32 characters (`invalidData` otherwise);
  unknown names are **kept** (a newer palette) and drawn as Automatic. CSV unchanged.
- Sync: coffees are not a sync target (ADR-0043: roasters and coffees are never synced), so nothing changes there.
  Values created by an import are ordinary customs → "Yours".
- Local reset, merge, replace: plain column, no special case.

## 6. Strings (EN template + IT; Dario)
New keys (EN / IT):
- `coffeeImportTitle` "Import coffee" / "Importa caffè"; `coffeeImportAction` "Import coffee" / "Importa caffè"
- `coffeeImportDone` "Coffee imported" / "Caffè importato"
- `coffeeImportExists` "You already have {name}." / "Hai già {name}."; `coffeeImportOpen` "Open yours" / "Apri il tuo"
- `coffeeImportNewValues` "New in your lists: {values}" / "Nuovi nelle tue liste: {values}"
- `coffeeImportPartial` "Some details couldn't be read and were left out." / "Alcuni dettagli non erano leggibili e sono stati omessi."
- `coffeeImportInvalid` "This link isn't a Coffee Diary coffee." / "Questo link non è un caffè di Coffee Diary."
- `coffeeImportTooNew` "This coffee needs a newer version of Coffee Diary." / "Per questo caffè serve una versione più recente di Coffee Diary."
- `coffeeImportHelp` "Imports the coffee's details: name, roaster, origin, region, farm, altitude, process, roast,
  varieties and flavour notes. Bags, prices, ratings, brews, notes and the photo stay with the sender. You can
  edit everything after importing." / IT equivalent.
- `coffeeQrAction` / `coffeeQrTitle` "QR code" / "Codice QR"; `coffeeQrSemantics` "QR code to import {name}" /
  "Codice QR per importare {name}"
- `coffeeQrPrintHint` "Saved as a 5 × 5 cm label for printing." / "Salvato come etichetta di 5 × 5 cm da stampare."
- `coffeeQrShortened` "Some details were left out to fit the code." / "Alcuni dettagli sono stati omessi per stare nel codice."
- `coffeeShareText` "{name}: add it to your Coffee Diary {link}" / "{name}: aggiungilo al tuo Coffee Diary {link}"
- `shareCardLink` "Import link" / "Link per importare"
- `labelColorField` "Label colour" / "Colore etichetta"; `labelColorAuto` "Automatic ({color})" / "Automatico ({color})";
  `labelColorName` select `paper|latte|ochre|sage|sky|terracotta|forest|espresso` → Paper, Latte, Ochre, Sage, Sky,
  Terracotta, Forest, Espresso / Carta, Latte, Ocra, Salvia, Cielo, Terracotta, Bosco, Espresso
- `coffeeLabelSemantics` "Label of {name}" / "Etichetta di {name}"
- Changed: `shareCardPhoto` "Photo" → "Image" / "Foto" → "Immagine" (IM16).
- `aboutPrivacyBody` gains one paragraph (IM18): "Shared coffee links carry the coffee's details after the # sign,
  which browsers never send to a server. Opening one in the app needs no internet." / IT.
- Android `values/strings.xml` / `values-it/`: nothing new (the alias has no label).

## 7. Web part — Portfolio repo (`~/Desktop/progetti/Portfolio`, branch `master`, Workers Builds on merge)

### 7.1 Page `src/pages/coffee-diary/c/index.astro` → `/coffee-diary/c/`
- Static (prerendered). Uses `Layout` with a new prop **`cdn={false}`** (`src/layouts/Layout.astro`: the Font
  Awesome and devicon `<link>`s render only when `cdn` is true, default true): **no external request** (icons as
  inline SVG; local CSS and background only).
- `<meta name="robots" content="noindex">`, `<meta name="referrer" content="no-referrer">`, static Open Graph
  tags ("A coffee for your Coffee Diary", the app icon) so chat previews work without the fragment.
- Inline script imports `src/lib/coffee-link.js` (plain ES module, no dependency): the same v1 decoder as §1.3
  (version, separators, `+`, percent-decoding, `*` customs, partial/too-new/invalid) and the label colours (same
  hex as `theme.dart`, same FNV-1a default as `defaultLabelColor`).
- Labels of built-in keys: `src/data/coffee-diary-catalog.json` (EN + IT label per kind and key), **generated in
  the app repo** by `flutter test tool/web` (`tool/web/catalog_labels_test.dart`, writes
  `build/web/coffee-diary-catalog.json` from the ARB through `catalogBuiltInLabel`) and copied by hand when built-ins
  change. Unknown key → humanised key (IM19). Page language = `navigator.language` starts with `it` ? IT : EN.
- Content: the generated label (HTML/CSS replica of the **full** layout: swatch, origin line with flag emoji, name,
  roaster, frame), then the details list and flavour chips; the "Some details…" line when partial; an error card
  for invalid / too-new links.
- Buttons:
  - **Open in Coffee Diary** (Android only, detected by user agent): `location.href =
    'intent://speed224.dev/coffee-diary/c/#Intent;scheme=https;package=dev.speed224.coffeediary;S.coffee_diary.fragment='
    + encodeURIComponent(fragment) + ';S.browser_fallback_url=' + encodeURIComponent(PLAY_URL) + ';end'`
    (works even when the link opened in the browser: in-app browsers, unverified links).
  - **Get it on Google Play**: `PLAY_URL` = the closed-test opt-in `https://play.google.com/apps/testing/dev.speed224.coffeediary`
    now; switch to `https://play.google.com/store/apps/details?id=dev.speed224.coffeediary` at public launch (one constant).
  - **Download from GitHub**: `https://github.com/Speed224/coffee-diary/releases/latest`.
  - iPhone: "Coming to iPhone later" line instead of the Open button.
- Text EN with one IT line under each paragraph (like the app page).
- `src/lib/coffee-link.test.mjs` (`node --test`, built-in runner): runs `test/fixtures/coffee_link/vectors.json`
  copied from the app repo (§9) through the JS decoder.

### 7.2 `public/.well-known/assetlinks.json`
```json
[{"relation":["delegate_permission/common.handle_all_urls"],
  "target":{"namespace":"android_app","package_name":"dev.speed224.coffeediary",
    "sha256_cert_fingerprints":["EF:ED:42:FF:A3:45:47:B9:55:74:E0:85:DD:96:FB:0E:32:DF:7B:7E:4A:FA:59:ED:25:05:27:48:BA:5B:1E:4F"]}}]
```
Acceptance after deploy: `curl -sI https://speed224.dev/.well-known/assetlinks.json` → `200`, `content-type:
application/json`, **no redirect**; Google's checker
`https://digitalassetlinks.googleapis.com/v1/statements:list?source.web.site=https://speed224.dev&relation=delegate_permission/common.handle_all_urls`
lists the statement. If Workers static assets skip the dot-folder (to verify: Astro copies `public/` as is,
Cloudflare docs do not say), fallback = `src/pages/.well-known/assetlinks.json.ts` with `prerender = true`
returning the same JSON. If Play App Signing ever re-signs with another key, add that fingerprint (Play Console ›
App integrity) to the array.

### 7.3 Privacy page `src/pages/coffee-diary/privacy.astro` (+ `docs/store/privacy-policy.html` in the app repo)
New section in EN and IT, "Coffee links and QR codes": what the link contains; the part after `#` never leaves the
browser; the server (Cloudflare) only sees a page request (IP address, like any visit); the page makes no other
request and stores nothing; opening a link in the app needs no internet. Bump `LAST_UPDATED`.

### 7.4 iOS later (not R15)
With an Apple Developer account: `public/.well-known/apple-app-site-association` (`applinks.details[].appIDs =
["<TEAMID>.dev.speed224.coffeediary"]`, `components: [{"/": "/coffee-diary/c/*"}, {"/": "/coffee-diary/c/"}]`),
entitlement `com.apple.developer.associated-domains = applinks:speed224.dev`, and `LaunchChannel.swift` handling
`NSUserActivityTypeBrowsingWeb` in `scene(_:willConnectTo:)` (cold) and `scene(_:continue:)` (warm) → the same
`{"action":"openLink","link":…}` map. The Dart side needs no change.

## 8. Dependencies
- Runtime: **`qr: ^4.0.1`** (kevmoo.com, BSD-3-Clause, pure Dart, depends only on `meta`, already in the lockfile).
  AOT probe: +96 KB (macOS arm64 snapshot); the PR records the real arm64 APK delta (ADR-0033 size gate).
- Dev: **`zxing2: ^0.2.4`** (pure Dart port of ZXing; deps `charcode`, `collection`, `fixnum`, `meta`) for one test
  that decodes our painted QR back to the link. Not shipped.
- Licences page: `qr` is listed by `LicenseRegistry` automatically (pub package); nothing to add by hand.
- No Android/iOS library, no permission.

## 9. Tests (lean, real behaviour; Tommaso)
- `test/core/coffee_link/coffee_link_test.dart`: round trip of a full coffee (accents, emoji, `~ , + * %` in values,
  customs, altitude single/range, colour); the realistic example encodes to exactly the §1.1 string; caps and
  drop order (§1.4), `shortened`; worst case (every field at cap in 4-byte characters) ≤ 280 bytes; decode:
  wrong host/scheme/path, no fragment, version `2` → TooNew, `x` → Invalid, blank name → Invalid, extra tail field
  ignored, bad escape / bad altitude / bad key → partial with the rest kept, unknown colour → null.
  The same cases are written to `test/fixtures/coffee_link/vectors.json` (`{url, result}`), read by this test, and
  copied to the Portfolio for `coffee-link.test.mjs` (one source of truth for both decoders).
- `test/core/ui/qr_code_view_test.dart`: paint `QrCodeView` (realistic and 280-byte links) into an image at the
  QR card capture size, read RGBA, decode with `zxing2` → equals the link; the knockout covers ≤ 6 % of modules and
  no finder pattern.
- `test/core/export/png_density_test.dart`: `pHYs` right after `IHDR`, 23622 px/m both axes, unit 1, valid CRC;
  an existing `pHYs` is replaced, not duplicated.
- `test/features/stock/coffee_link_import_test.dart` (in-memory DB): built-in keys → built-in ids; an IT built-in
  label (`*Lavato`) → `process:washed`; an existing custom/synced label → reused (no new row); unknown → one new
  custom; `plan` writes nothing (row counts unchanged); `apply` creates exactly one coffee, no lot; duplicate match
  by folded name + roaster; `labelColor` stored from the link, null without.
- `test/app/launch_action_host_test.dart` (extend): `openLink` cold and warm push the import route with the link;
  a second link replaces an import on top; an open form stays underneath; map without link → nothing.
- `test/features/stock/coffee_import_screen_test.dart`: Ok shows name, rows, chips, "New in your lists", the `+`
  at the handed side (3 modes); tap → detail of the new coffee + snackbar; existing coffee → notice + Open yours;
  invalid and too-new messages; 360 × 640 no overflow.
- `test/features/share/qr_card_screen_test.dart`: Share → `FakeFileTransfer.share` once with `image/png`, a
  `coffee-diary-qr-*.png` of 1181 × 1181 with `pHYs`, and `text` containing the link; shortened hint shown for a
  long coffee.
- Share card (extend existing): coffee card Share passes the link text when "Import link" is on, no text when off;
  a coffee without photo has the band with the label and the "Image" switch.
- `test/core/stock/label_color_test.dart`: every swatch ink/background contrast ≥ 4.5 (WCAG formula); fixed
  `defaultLabelColor` vectors (same as the web script); codes unique and stable.
- `test/core/ui/coffee_label_art_test.dart`: 56 × 56, 312 × 132 and 360 × 270 with the worst-case texts (EN, IT,
  text scale 2): no exception, compact shows initials.
- DB/export: `migration_v17_v18_test` (column added, rows kept); fixture `v17.json`; round trip includes
  `labelColor`; import rejects a 33-character colour.
- Network guard unchanged (no new network file). No goldens.

## 10. Task split

| Task | Owner | Files (no overlap between parallel tasks) | Can start |
|---|---|---|---|
| **D1 kit** | Dario | `core/ui/qr_code_view.dart`, `core/ui/coffee_label_art.dart`, `core/ui/theme.dart` (swatches), `core/ui/photo_field.dart` + `photo_thumb.dart` (`fallback`), `features/share/ui/qr_card.dart`, share-card band in `features/share/ui/share_card*.dart` (layout only), ARB EN + IT (§6), `docs/DESIGN.md` (QR card, label art, palette, contrast rule) | now (needs `LabelColor` enum: Dario may create `core/stock/label_color.dart` with the enum only; S1 adds the functions) |
| **S1 core** | Sergio | `core/coffee_link/coffee_link.dart`, `core/stock/label_color.dart` (functions), `core/stock/coffee_label.dart`, `core/catalog/catalog_label_index.dart` + sync provider rewrite, schema v18 (`coffees_table.dart`, `app_database.dart`, steps, `drift_schemas/`), export step + check + fixture, `CoffeeDraft`/`CoffeesRepository`, `core/export/png_density.dart`, `export_names.dart`, `pubspec.yaml` (`qr`, dev `zxing2`), `test/fixtures/coffee_link/vectors.json` | now, parallel with D1 |
| **S2 native + launch** | Sergio | `AndroidManifest.xml`, `LaunchTrampolineActivity.kt` (rename), `LaunchChannel.kt`, `res/xml/shortcuts.xml`, `FilesChannel.kt` + `FilesChannel.swift` (share text), `core/platform/launch_actions.dart`, `core/platform/file_transfer.dart`, `app/launch_action_host.dart`, `app/router.dart` | parallel with D1 and S1 |
| **S3 features** | Sergio | `features/stock/data/coffee_link_import.dart`, `coffees_providers.dart`, `features/stock/ui/coffee_import_screen.dart`, `coffee_form_screen.dart` (colour picker), `widgets/coffee_header.dart`, `widgets/coffee_stock_card.dart`, `stock_actions.dart`, `features/share/data/*`, `features/share/ui/image_share_actions.dart`, `qr_card_screen.dart`, `share_card_screen.dart`/`share_card_preview.dart` wiring, `core/export/data_transfer.dart` | after S1 + S2 + D1 |
| **W web** | Sergio (or coordinator) | Portfolio: `src/pages/coffee-diary/c/index.astro`, `src/lib/coffee-link.js`, `src/lib/coffee-link.test.mjs`, `src/data/coffee-diary-catalog.json`, `src/layouts/Layout.astro` (`cdn` prop), `public/.well-known/assetlinks.json`, `src/pages/coffee-diary/privacy.astro`; app repo: `tool/web/catalog_labels_test.dart`, `docs/store/privacy-policy.html`, `aboutPrivacyBody` (with D1's ARB pass) | after S1 (vectors, codec); assetlinks.json can ship **now** (independent PR on the Portfolio) |
| **T tests** | Tommaso | §9 files | codec/colour/png tests after S1; the rest after S3 |
| **C docs** | Carlo | CHANGELOG (rc.18), ROADMAP | after T |

Parallel: **D1 ∥ S1 ∥ S2 ∥ W-assetlinks** (no shared files; D1 owns ARB, S1 does not touch it; the
`LabelColor` enum is created once by whoever starts first, the other rebases). S3 joins them.

**Acceptance (all):** `flutter analyze` 0; area tests during work, full suite once before review; `dart format`
clean; `make-migrations` diff clean; `flutter build apk --debug` (manifest + Kotlin changed); iOS simulator build
(Swift share change); arm64 release APK delta recorded in the PR (`qr`).

## 11. Definition of done
- Link round trip app ↔ web identical on the shared vectors; realistic coffee QR ≤ v14, every link ≤ 280 bytes.
- Coordinator device check (Android emulator; owner phone for App Links verification): `adb shell pm get-app-links
  dev.speed224.coffeediary` shows `speed224.dev: verified` after the web deploy; a link from a chat opens the
  preview **cold** and **warm** with an unsaved brew form underneath still intact; camera-app QR scan of the saved
  label (screen and a print at 5 cm) opens the preview; import → coffee with the same label colour (if chosen);
  web page in Chrome without the app shows the coffee and opens Play; "Open in Coffee Diary" opens the app.
- iOS simulator: link opens Safari page; share text + QR save work; no crash.
- Docs applied (§12); CHANGELOG rc.18; IM1–IM20 listed in PRODUCT as pending owner validation.

## 12. Doc updates (on this branch)
- ARCHITECTURE.md: stack rows (`qr`, coffee links / App Links on `coffee_diary/launch`), layout (`core/coffee_link/`,
  `catalog_label_index.dart`, `label_color.dart`, `coffee_label.dart`, `qr_code_view.dart`, `coffee_label_art.dart`,
  `png_density.dart`), data model `coffees.labelColor` and schema v18, rules (coffee link, generated label), export
  format v18, offline policy line (links need no network; the web page is the only server part and gets no data).
  **Done in the R15 docs commit.**
- PRODUCT.md: R15 section IM1–IM20 (pending owner validation). **Done.**
- OWNER_DECISIONS.md: "Import and QR (R15, 2026-12-04)". **Done.**
- DESIGN.md (Dario, D1), TESTING.md (Tommaso: zxing2 decode test, shared vectors), CONVENTIONS.md (Rita, if needed:
  "web decoder parity via shared vectors"), ROADMAP/CHANGELOG (Carlo).
