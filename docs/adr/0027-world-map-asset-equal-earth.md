# ADR-0027: World map asset — Natural Earth 1:110m, Equal Earth, compact binary built by a Dart tool

- Status: Accepted · 2026-11-30 (to be implemented in M10)
- Supersedes ADR-0004 (keeps its decision — bundled public-domain Natural Earth, `CustomPainter`, no
  network — and fixes the source version, projection, asset format and build process).

## Context
F10 shows origin countries on an offline world map. ADR-0004 chose Natural Earth 1:110m with a < 300 KB
target but left the projection, the format and how the asset is produced open.

Measured 2026-11-30 with a prototype on Natural Earth **v5.1.2** `ne_110m_admin_0_countries.geojson`
(838,726 bytes, SHA-256 `6866c877d39cba9c357620878839b336d569f8c662d3cfab4cb1dbe2d39c977f`):
177 features, 9,981 points; without Antarctica, projected to a 4096-unit-wide grid and simplified at
1 unit: 176 countries, ~8,200 points, **≈ 18 KB** as delta varints (≈ 77 KB as JSON). All 47 built-in
origin keys (ADR-0008) exist as `ISO_A2_EH`. Only N. Cyprus and Somaliland have no ISO code.
For comparison, 1:50m simplified the same way is ≈ 43 KB (241 features, smoother coasts when zoomed).

## Options
- **Projection:** Equirectangular (distorts high latitudes, Africa looks small) · Robinson (needs a lookup
  table) · **Equal Earth** (equal-area, so filled areas compare honestly; closed-form, 4 constants; designed
  for world maps). Chosen: Equal Earth, central meridian 0°.
- **When to project:** at runtime (math per point per load) · **at build time** (the app only scales). Chosen.
- **Format:** GeoJSON/JSON (~77 KB, `jsonDecode` + casts) · **own binary** (~18 KB, ~40-line decoder). Chosen
  binary: 4× smaller, decodes on the main isolate in milliseconds, no parsing ambiguity.
- **Build tool:** Python/mapshaper (new toolchain for the team) · **Dart CLI under `tool/`** using only
  `dart:io`, `dart:convert`, `dart:math`. Chosen.
- **Detail:** 1:110m (ADR-0004) · 1:50m. Chosen 1:110m; 1:50m is a one-argument change if the owner finds
  zoomed coasts too coarse at the final test.

## Decision
- Source: Natural Earth v5.1.2 1:110m Admin-0 countries (public domain), pinned by URL and SHA-256 in
  `tool/world_map/README.md`. The source file is **not** committed; the generated asset is.
- Tool `dart run tool/world_map/build_world_map.dart --source <geojson> --out assets/map/world_110m.bin`:
  drop Antarctica (`ADM0_A3 == ATA`); key = `ISO_A2_EH`, else `ISO_A2`, `-99` → none; Equal Earth; grid
  width 4096, y from 84° N (top) to 56° S, rounded to integers and clamped; per ring: drop repeated points,
  Douglas–Peucker at 1 unit, drop rings with < 4 points except a country's largest ring; holes kept;
  anchor = area centroid of the largest ring if inside it, else the midpoint of the widest inside span on
  the centroid's scanline; countries sorted by key (no key last). Output is deterministic.
- Format v1 (little-endian): `"CDWM"`, `u8 version = 1`, `u16 width`, `u16 height`, `u16 count`; per
  country: 2 ASCII bytes ISO (`--` = none), `u16 anchorX`, `u16 anchorY`, `varint rings`; per ring:
  `varint points`, then zigzag-varint deltas of x, y (first point from 0, 0).
- Attribution (not required by the license, given anyway): "Map data: Natural Earth" on the map page and a
  `LicenseRegistry` entry ("Made with Natural Earth. Free vector and raster map data @ naturalearthdata.com.").
  Borders follow Natural Earth's de facto view; the caption says they are approximate.

## Consequences
- ~18 KB asset (budget 64 KB), no runtime projection, no dependency, works offline.
- Regenerating needs the pinned source downloaded by hand; a test on the committed asset (magic, version,
  every built-in origin key present and hit-testable at its anchor) guards it.
- Country granularity only; enclaves (Lesotho) render correctly through even-odd fill of the kept holes.
