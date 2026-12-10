# M10 — Origins map (spec)

Owner: **Arturo** · F10 · Branch `feat/m10-origins-map` (off `main` after M8 is merged; independent of M9) ·
ADR-0008 (origin keys = ISO alpha-2), ADR-0025 (stats queries), ADR-0026 (painter rules),
**ADR-0027** (asset: Natural Earth 1:110m, Equal Earth, binary, Dart build tool — supersedes ADR-0004),
**ADR-0028** (rendering, hit testing, custom origins off the map).

Assumes M3–M8 landed as in their specs, in particular M8 §8: `StatsRepository.watchGroups` with
`StatsGroup.origin`/`coffee`, `originId` and `GroupStat.coffees`, `statsPeriodProvider`, `StatsFiltersButton` (was `StatsFiltersBar`, `StatsPeriodBar`), `StatsCard`,
`ChartStyle`, `stats_format.dart`, the `/stats` tab. Schema stays **v7**.

Goal: a world map, fully offline, colours the countries the user's coffees come from by how many brews
they made in the chosen period. Tapping a country lists its coffees. Custom origins (no ISO code) and brews
without an origin are listed under the map. No new dependency, no network, no schema change; the bundled
asset is ≈ 18 KB.

## Owner feedback rc.5 (2026-12-01): map rework
Supersedes G2 (colour), G3 (period bar, now the shared filters bar), G4 (tap on a country without brews), G7 (double-tap) and §4.1/§4.3
where they differ; the rest stands.
- **Frame:** the interactive map sits in a rounded outlined frame (`Radii.card`, `outline`), with the hint
  `mapTapHint` ("Tap a coloured country") under it and **+ / − buttons** (48 dp, ×2 per press, 1×–8×) in the
  bottom corner of the handed side. Pinch zoom stays.
- **Instant tap:** no double-tap gesture any more (its arena wait delayed every tap by ~300 ms); the map
  answers `onTapUp` and the outline shows on the next frame.
- **Tappable = coloured:** countries with data get their shade and a solid 1 dp border (`mapScale.last`);
  countries without data are flat `mapLand` with no border and are not tappable (`originsMapHit` answers
  only for shaded countries). The `mapNoBrewsFrom` SnackBar remains only as a guard.
- **Size (rc.7):** the map collapses: expanded it is `mapExpandedShare` (55 %) of the page body, scrolling the
  list down shrinks it to `mapCollapsedShare` (30 %, never under `4 × 48` dp) and scrolling back over the list's
  first rows grows it again, like a pinned header; any touch on the map (tap, pan, pinch, zoom buttons)
  animates it back to expanded. Expanded it never leaves the list less than `3 × 48` dp. Zoom and pan live in a
  `MapViewController` owned by the page: on a resize the map keeps the zoom and the scene point at the centre,
  and the fit-to-data placement runs only once. 16 dp between the legend and the map, 8 dp between the map and
  the list. The map covers the frame (one side fits, the other pans), first centred on the countries with data.
- **Order:** map data caption, legend, map, list (the list scrolls; the header does not).
- **Filters** (the app bar `StatsFiltersButton`, grey or coloured with a count; a sheet, applied live):
  period (`statsPeriodProvider`, shared with the Stats tab), colour metric (`MapMetric`: brews (default), coffee
  used in g, coffees, average score; each with its own five legend steps), method, roaster, process. They
  combine; list order and colours follow the metric. State: `mapViewProvider` (memory only).
- **Queries:** `StatsRepository.watchGroups(group, range, filter: StatsFilter(originId, methodId, roaster,
  processId))` (replaces `originId:`); method uses `+b.method_id` so the range keeps `brews_brewed_at`, roaster
  compares `LOWER(c.roaster)`, process is an `EXISTS` on `coffee_catalog_items` (PK). The query-plan test
  covers the fully filtered statement. No schema change.

## 0. Product decisions (owner delegated until the first final version)
Each item is a **Coordinator decision — validate at final test**.

| # | Decision |
|---|---|
| G1 | **Where:** an "Origins" card in the Stats tab, right after Consumption: a small map (not interactive), the top 3 countries ("Ethiopia 12 · Colombia 8 · Kenya 5") and "Open map". Tapping the card opens the **map page** (full screen). No new tab. |
| G2 | **Colour = brews in the period** for each origin country, 5 shades of green with fixed steps: 1–2 · 3–9 · 10–29 · 30–99 · 100+ (legend under the map). Countries without brews are plain land. Not by number of coffees: brews say what you actually drank. |
| G3 | **Same period** as the Stats tab (1d … 12m · All, rc.7); the map page has the same app bar `StatsFiltersButton` (changed 2026-12-10, owner) (`withMetric: true`: the sheet adds "Colour by"). |
| G4 | **Tap a country** → a sheet "Ethiopia · 12 brews" listing its coffees brewed in the period (most brews first; "Name · Roaster — 5 brews · 8.4"); tap a coffee → its detail. A coffee country without brews in the period → message "No brews from Kenya in this period". Countries that are not coffee origins do nothing. |
| G5 | **List under the map** (also the accessible way to read it): "Countries" (by brews, with coffees count), "Other origins" (origins you added yourself — "not on the map"), "Unknown origin" (coffees without origin and brews without a bag). Tapping a country or other-origin row opens the same sheet. |
| G6 | **Small countries with brews show a dot** (Rwanda, Burundi, El Salvador, Jamaica, Puerto Rico, Timor-Leste, Taiwan…) so they can be seen and tapped. |
| G7 | **Zoom:** pinch and drag, 1×–8×; **double-tap zooms in** 2.5× where you tap (one hand), double-tap again when zoomed resets. The selected country is outlined in brown. |
| G8 | **Map data:** Natural Earth 1:110m (public domain), Equal Earth projection, no Antarctica. Caption under the map: "Map data: Natural Earth. Borders are approximate." Also listed in the app's licences page. |
| G9 | **Custom origins are not placed on the map** and cannot be assigned a country in M10 (ADR-0028). |

## 1. Dependencies, assets, size
- **No new Dart dependency**; the build tool uses only `dart:io`, `dart:convert`, `dart:math`.
- `pubspec.yaml` → `flutter: assets: [assets/map/world_110m.bin]`.
- **Size AC:** `assets/map/world_110m.bin` ≤ 64 KB (expected ≈ 18 KB); arm64 split APK grows ≤ 0.1 MB vs `main`.
- No permission, no network (Offline policy).

## 2. Map asset — `tool/world_map/` (Sergio; ADR-0027)
- `README.md`: source = Natural Earth **v5.1.2**
  `https://raw.githubusercontent.com/nvkelso/natural-earth-vector/v5.1.2/geojson/ne_110m_admin_0_countries.geojson`,
  838,726 bytes, SHA-256 `6866c877d39cba9c357620878839b336d569f8c662d3cfab4cb1dbe2d39c977f` (check with
  `shasum -a 256`); licence = public domain (naturalearthdata.com/about/terms-of-use), credit line; the
  command; "the source is not committed; the output is deterministic — regenerate only when changing the
  source version, in its own commit".
- `world_map_encoder.dart` (pure functions, no `dart:io`, tested):
  ```dart
  const int gridWidth = 4096; const double topLat = 84, bottomLat = -56;
  ({double x, double y}) equalEarth(double lonDeg, double latDeg); // A1 1.340264, A2 −0.081106, A3 0.000893, A4 0.003796
  List<({int x, int y})> simplify(List<({int x, int y})> ring, double tolerance); // Douglas–Peucker, keeps ends
  ({int x, int y}) anchorOf(List<({int x, int y})> largestRing);                  // ADR-0027 rule
  Uint8List encodeWorldMap(List<EncodedCountry> countries, {required int width, required int height});
  List<EncodedCountry> countriesFromGeoJson(Map<String, Object?> geojson);       // keys, projection, rings, anchors, sort
  ```
- `build_world_map.dart`: `--source`, `--out` (required); reads, runs `countriesFromGeoJson` →
  `encodeWorldMap`, writes, prints countries / rings / points / bytes; exit 64 on bad args, 1 on a feature
  that is neither Polygon nor MultiPolygon.
- Run it, commit `assets/map/world_110m.bin` (binary; `.gitattributes`: `assets/map/*.bin binary`).

## 3. Data (Sergio)

### 3.1 Decoder and hit testing — `lib/features/stats/data/world_map.dart` (pure Dart; ADR-0027/0028)
```dart
const String worldMapAsset = 'assets/map/world_110m.bin';
class MapCountry {
  final String? iso;               // null = no ISO in the source
  final int anchorX, anchorY;      // grid units
  final List<Int32List> rings;     // x0, y0, x1, y1, … in grid units (y down)
  final int minX, minY, maxX, maxY;
}
class WorldMap {
  factory WorldMap.decode(ByteData data);  // FormatException on bad magic/version/truncation/trailing bytes
  final int width, height; final List<MapCountry> countries;
  MapCountry? byIso(String iso);
  /// ADR-0028 (amended 2026-12-01), first match wins; "contains" = even-odd over all rings (bbox prefilter):
  /// 1. nearest anchor among [dots] within [dotRadius];
  /// 2. a country in [shaded] (has brews) containing (x, y);
  /// 3. nearest anchor among [dots] within [dotSlop];
  /// 4. any country containing (x, y); else null. Countries without ISO never hit.
  String? hitTest(double x, double y, {Set<String> dots = const {}, Set<String> shaded = const {},
      double dotRadius = 0, double dotSlop = 0});
}
/// Registers the Natural Earth credit with `LicenseRegistry` (called once from `main`).
void registerMapLicense();
```
`registerMapLicense` is the only Flutter import of the file (`package:flutter/foundation.dart`); keep it at the
bottom or in `world_map_license.dart` if analyze rules prefer.

### 3.2 Scale and origin rows — `lib/features/stats/data/origin_stats.dart` (pure Dart)
```dart
const List<int> mapScaleSteps = [1, 3, 10, 30, 100];
/// 0 = no brews, 1..5 = shade.
int mapScaleClass(int brews);
class OriginRows {
  final List<GroupStat> countries;   // origin built-ins (builtInKey = ISO), brews desc then label
  final List<GroupStat> custom;      // custom origin items
  final int unknownBrews;            // key == null row (coffee without origin or no bag)
  Map<String, int> get brewsByIso;   // for the painter
}
OriginRows splitOrigins(List<GroupStat> rows, Map<String, CatalogItem> originsById, String Function(GroupStat) labelOf);
```
The coffees count per country comes from the same row data: M8's `GroupStat.coffees`
(`COUNT(DISTINCT c.id)` in the grouped builder). No query change in M10.

### 3.3 Providers — `lib/features/stats/ui/stats_providers.dart` (append)
- `worldMapProvider = FutureProvider<WorldMap>((ref) async => WorldMap.decode(await rootBundle.load(worldMapAsset)))`
  (kept alive: decoded once per app run).
- Origin rows reuse `groupStatsProvider((group: StatsGroup.origin, range: r, originId: null))`; the sheet uses
  `groupStatsProvider((group: StatsGroup.coffee, range: r, originId: id))`. **No new query.**

## 4. UI

### 4.1 Painter and widget — `lib/features/stats/ui/map/` (Dario; Sergio for hit testing glue)
- `ChartStyle` (M8) gains `mapLand` = `surfaceContainerHighest`, `mapBorder` = `outlineVariant`,
  `mapScale` = 5 colours `Color.lerp(tertiaryContainer, tertiary, t)` for t = 0, .25, .5, .75, 1,
  `mapSelected` = `secondary`, `mapDotOutline` = `surface`. No hex.
- `world_map_paths.dart`: `WorldMapPaths.of(WorldMap)` — one `Path` per country (`PathFillType.evenOdd`,
  `addPolygon` per ring) built once and cached in an `Expando<WorldMapPaths>` keyed by the `WorldMap`.
- `world_map_painter.dart`: `WorldMapPainter({required WorldMap map, required WorldMapPaths paths, required Map<String, int> classes, String? selected, required ChartStyle style, required double Function() zoom, Listenable? repaint, required String Function(String iso) semanticLabel, ValueChanged<String>? onTap})`.
  - `paint`: `canvas.scale(size.width / map.width)`; fill each country (`mapScale[class − 1]` or `mapLand`);
    stroke borders `0.5 dp / (fit × zoom())`; **dots** for countries with a class whose bbox max side × fit
    × zoom < 6 dp: radius `4 dp / (fit × zoom)`, fill = its class colour, outline `mapDotOutline`; selected
    country outline `mapSelected`, 2 dp / (fit × zoom), drawn last.
  - `semanticsBuilder`: one node per country with a class: rect = 24 dp square at its anchor (widget
    coordinates), `label` = `semanticLabel(iso)`, `selected`, `onTap` → `onTap(iso)`.
  - `shouldRepaint`: map, classes, selected or style changed (zoom repaints via `repaint`).
  - `static Set<String> dotsAt(WorldMap map, Map<String, int> classes, double pxPerUnit)` — the dot rule,
    shared by paint and hit testing.
- `origins_map.dart`: `OriginsMap({required WorldMap map, required Map<String, int> brewsByIso, String? selected, bool interactive = false, ValueChanged<String>? onCountryTap, required String Function(String iso) semanticLabel})`.
  - `AspectRatio(map.width / map.height)`, `RepaintBoundary`, classes via `mapScaleClass`.
  - `interactive: false` → plain `CustomPaint` wrapped in `ExcludeSemantics` (the card provides one label).
  - `interactive: true` → `InteractiveViewer(transformationController, minScale: 1, maxScale: 8, clipBehavior: Clip.hardEdge)`
    around a `GestureDetector(onTapUp, onDoubleTapDown/onDoubleTap)` around the `CustomPaint`.
    Tap: `localPosition` (already in child coordinates) ÷ fit → top-level `originsMapHit(map, classes, x, y,
    pxPerUnit = fit × zoom)` = `map.hitTest(x, y, dots: dotsAt(…), shaded: classes.keys, dotRadius:
    (mapDotRadius 4 + mapDotTouch 2) dp ÷ pxPerUnit, dotSlop: (4 + mapDotSlop 12) dp ÷ pxPerUnit)` →
    `onCountryTap(iso)` when non-null (the helper is unit-tested without widgets). Rule order per ADR-0028 (changed 2026-12-01 after review: "dots win
    within the slop" opened the wrong country for 14 of 47 anchors at 1× on a 360 dp phone, e.g. KE → RW,
    CO → PA). Double-tap: zoom 1 → 2.5× centred on
    the tap point (clamped by the viewer); zoom > 1 → identity. `zoom()` reads the controller's max scale
    on axis.
- `map_legend.dart`: `MapLegend()` — caption `mapLegendTitle` + 5 swatches with ranges built from
  `mapScaleSteps` (`1–2`, …, `100+`, numbers via `NumberFormat`), one semantics label `mapLegendSemantics`.

### 4.2 Stats card — `lib/features/stats/ui/widgets/origins_card.dart` (Sergio)
`StatsCard(title: mapTitle)` with: `OriginsMap(interactive: false)`, the top 3 countries line
(`mapTopLine`), `TextButton(mapOpen)`; the whole card is an `InkWell` → `context.push(AppRoutes.statsOrigins)`
with `Semantics(button: true, label: mapPreviewSemantics(top line))`. No country/custom rows in the period →
`emptyHint: mapNoOrigins`. `worldMapProvider` error → `commonLoadError`. Inserted in `StatsScreen` after
`ConsumptionCard`.

### 4.3 Map page — `lib/features/stats/ui/origins_map_screen.dart` (Sergio; ≤ 300 lines)
`OriginsMapScreen()` — top-level route (outside the shell, like other full-screen pages):
`Scaffold(appBar: AppBar(title: Text(mapTitle)), body: …, actions: [StatsFiltersButton(withMetric: true)])`.
- Body `CustomScrollView`: map (`interactive: true`, `selected` = state) → `MapLegend` + `mapAttribution`
  (`bodySmall`, `onSurfaceVariant`) → `SectionHeader(mapCountries)` rows (`ListTile`: country label,
  subtitle `statsBrewCount · mapCoffeeCount`, trailing scale swatch) → `SectionHeader(mapOtherOrigins)` +
  hint `mapOtherOriginsHint` rows → `ListTile(mapUnknownOrigin, statsBrewCount)` (not tappable). Empty
  period → `statsPeriodEmpty`.
- `_select(String originItemId)` (map tap → origin item id `CatalogRepository.builtInId(origin, iso)`; rows
  pass their id): set `selected` (ISO for built-ins), then `showPickSheet<GroupStat>(title:
  mapSheetTitle(label, brews), options: coffees of that origin (provider read once), labelOf:
  mapCoffeeLabel)` → picked → `context.push(AppRoutes.coffee(id))`. No brews for that origin in the period
  → SnackBar `mapNoBrewsFrom(label)`. A map tap on an ISO not in `CatalogKind.origin.builtInKeys` → ignored.
- The scale swatch next to a country row reuses `MapLegend`'s swatch widget (one widget).

### 4.4 Routes and wiring
- `router.dart`: `AppRoutes.statsOrigins = '/stats/origins'` → `OriginsMapScreen()`, top level.
- `main.dart`: `registerMapLicense()` before `runApp`.

## 5. Strings (EN template + IT), Dario
- `mapTitle` (Origins / Origini), `mapOpen` (Open map / Apri mappa), `mapTopItem` ({country} {count}; the
  card joins up to 3 items with ` · ` — this is the "top line"), `mapPreviewSemantics` (Map of origins.
  {top}. Opens the map / Mappa delle origini. {top}. Apre la mappa), `mapNoOrigins` (No origins in this
  period / Nessuna origine in questo periodo), `mapLegendTitle` (Brews / Estrazioni), `mapLegendSemantics`
  (Colour scale: lighter 1 brew, darker 100 or more / Scala colori: più chiaro 1 estrazione, più scuro 100 o
  più), `mapAttribution` (Map data: Natural Earth. Borders are approximate. / Dati cartografici: Natural
  Earth. Confini approssimativi.), `mapCountries` (Countries / Paesi), `mapCoffeeCount` (plural: 1 coffee /
  {count} coffees; 1 caffè / {count} caffè), `mapOtherOrigins` (Other origins / Altre origini),
  `mapOtherOriginsHint` (Added by you, not on the map / Aggiunte da te, non sulla mappa),
  `mapUnknownOrigin` (Unknown origin / Origine sconosciuta), `mapSheetTitle` ({country} · {brews}),
  `mapCoffeeLabel` ({name} — {brews} · {score}; same pattern in IT) and `mapCoffeeLabelUnrated` ({name} —
  {brews}) — `name` includes " · roaster" when set, `brews` = `statsBrewCount`, `score` = `formatScore`;
  `mapNoBrewsFrom` (No brews from {country} in this period / Nessuna estrazione da
  {country} in questo periodo), `mapCountrySemantics` ({country}, {brews}).
- Country names reuse `catalogOrigin` (built-ins) and the custom label; brews use `statsBrewCount`.

## 6. Deferred (not M10)
Assigning a country to a custom origin (ADR-0028 option a); regions/farms on the map; 1:50m data
(ADR-0027, one argument); map in the share card (M9 may reuse `OriginsMap` with `interactive: false` later);
colouring by coffees instead of brews.

## 7. Tasks (order: S1 → D1 ∥ T1 → S2 → T2)
- **S1 Sergio — asset + data.** §2 (tool, README, generated asset, `.gitattributes`), §3 (decoder, hit test,
  licence, `origin_stats.dart`, provider), `pubspec.yaml` asset. AC: asset ≤ 64 KB;
  script output byte-identical on a second run; `flutter analyze` clean (tool included).
- **D1 Dario — map visuals + strings.** §4.1 (`ChartStyle` map roles, paths, painter, `OriginsMap`,
  `MapLegend`), §5 strings EN + IT, DESIGN.md (map colours, dots, legend, double-tap zoom, attribution).
- **T1 Tommaso — data tests** (after S1):
  - `test/tool/world_map_encoder_test.dart` (relative import of `tool/world_map/world_map_encoder.dart`):
    `equalEarth(0,0) = (0,0)`, `equalEarth(180,0).x ≈ 2.70663`, `equalEarth(0,90).y ≈ 1.31736`, symmetry;
    simplify keeps ends and removes collinear points; anchor inside a C-shaped ring (centroid outside);
    encode → `WorldMap.decode` round trip of a 2-country fixture incl. a hole and a no-ISO country; varint
    edge values (0, ±1, ±63, ±64, ±8191).
  - `test/features/stats/data/world_map_test.dart` on the **committed asset** (read with `File`): magic,
    version 1, width 4096, height 1770 ± 2; every `CatalogKind.origin.builtInKeys` present exactly once with
    ≥ 1 ring; `hitTest(anchor)` returns that ISO for every built-in origin; a point in the Atlantic → null;
    a point in Lesotho → `LS`, not `ZA` (hole); hit rule order (ADR-0028): a tap on the Rwanda dot (within
    `dotRadius`) → `RW` even over shaded DR Congo/Uganda, a tap inside the slop but outside `dotRadius` on a
    shaded neighbour → the neighbour, the same tap on an unshaded neighbour → `RW`; with every built-in
    origin shaded and dots at 1× for a 360 dp-wide map, `hitTest(anchor)` returns that ISO for all of them
    (KE not RW, CO not PA); truncated/garbled bytes → `FormatException`.
  - `origin_stats_test`: `mapScaleClass` at 0, 1, 2, 3, 9, 10, 29, 30, 99, 100, 1000; `splitOrigins` with
    built-in, custom and null rows (coffee counts carried through).
- **S2 Sergio — screens.** §4.2–4.4. AC: no map logic in screens beyond calling `hitTest`/providers; the
  sheet is `showPickSheet` (no new sheet).
- **T2 Tommaso — widget tests** (`usePhoneView`, EN + IT, light + dark): card shows top line and opens
  the page; painter semantics nodes = countries with brews, labels localized; tapping the ET anchor (scene →
  screen via fit) opens the sheet with Ethiopian coffees and a coffee opens its detail; tapping a coffee
  country with no brews shows the SnackBar; custom origin row opens its sheet; unknown row not tappable;
  double-tap zooms (controller scale 2.5) and double-tap again resets; period change on the map page updates
  the list; no overflow at text scale 1.3; `LicenseRegistry` contains Natural Earth.
- **Rita** review; **Carlo** CHANGELOG/ROADMAP.

## 8. Definition of done
- CI green; analyze 0 issues; format clean; no schema change (v7); no new dependency; asset ≤ 64 KB.
- The doc updates in §9 are applied; CHANGELOG has the M10 entry; ROADMAP shows M10 done.
- **Device check by the coordinator** before merge (Android emulator + iOS simulator, results in the PR;
  G1–G9 listed for validation by the owner at the final test, M11 §9 H, K): airplane mode; map page opens
  < 300 ms after the first time; pinch, pan and double-tap zoom; Rwanda/Jamaica dots tappable at 1×;
  dark mode colours; TalkBack/VoiceOver reach countries via the list and map nodes; Italian. Whether
  coastlines are acceptable at 4–8× (else 1:50m, ADR-0027) and one-hand zoom on a real phone are judged by
  the owner at the final test.

## 9. Doc updates to apply (on the M10 branch)
Status 2026-12-01: applied by Arturo (ARCHITECTURE, TESTING, PRODUCT G1–G9 pending, ADR-0027/0028 status,
CONVENTIONS line, m2-stock deferred item); DESIGN by Dario; ROADMAP/CHANGELOG pending (Carlo).
- **ARCHITECTURE.md** (Arturo/Sergio)
  - Layout: `assets/map/world_110m.bin  # generated by tool/world_map (ADR-0027)`; `tool/world_map/  # map
    asset build script + README (source, SHA-256, licence)`; `features/stats/` also holds the origins map
    (`data/world_map.dart`, `ui/map/`).
  - Data model: `catalog_items` origin note — "custom origins have no ISO code and are listed beside the
    map, not on it (ADR-0028)". No schema change.
  - Offline policy: replace "The map uses bundled geodata (ADR-0004)" with "The origins map uses a bundled
    Natural Earth 1:110m asset (public domain, Equal Earth, ~18 KB) built by `tool/world_map` (ADR-0027)".
- **docs/adr/0004-offline-origins-map.md**: status line → "Superseded by ADR-0027 · 2026-11-30" (status
  change only).
- **DESIGN.md** (Dario, in D1): map colours (green scale from `tertiaryContainer` to `tertiary`, brown
  selection, land/borders roles), dots for small countries, legend, attribution caption, double-tap zoom.
- **CONVENTIONS.md** (Rita): "Generated data assets are committed with their build script under `tool/`,
  a README with source version + SHA-256 + licence, and a test on the committed file."
- **TESTING.md** (Tommaso): tool tests under `test/tool/`; the committed map asset is tested (all origins
  hit-testable); map interactions tested through semantics and controller state, no goldens.
- **m2-stock.md §5 "Deferred"** list: "Mapping custom origins to an ISO code (M10)" → "(deferred, ADR-0028)".
- **PRODUCT.md** (owner approval): after the final test, record validated G-decisions under F10.
- **ROADMAP.md / CHANGELOG.md** (Carlo): M10 status and entry; M11 note "credit Natural Earth in the store
  listing/About if one exists (not required by the licence)".
