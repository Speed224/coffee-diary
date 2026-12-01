# ADR-0028: Origins map rendering, hit testing, and custom origins off the map

- Status: Accepted · 2026-11-30 (implemented in M10)
- Builds on ADR-0026 (painter rules), ADR-0027 (asset). Answers the open point of ADR-0008 ("M10 may add an
  optional mapping column" for custom origins).

## Context
The map must zoom and pan, stay crisp, let users tap a country (many coffee countries are 1–3 dp wide at
world scale: Rwanda, Burundi, El Salvador, Jamaica, Puerto Rico, Timor-Leste, Taiwan) and work with one hand.
Custom origins (user-added catalog values) have no ISO code.

## Options
- **Zoom/pan:** own gesture code · `InteractiveViewer` (Flutter SDK). Chosen `InteractiveViewer`
  (`minScale 1`, `maxScale 8`) + a `GestureDetector` child for tap and double-tap (one-hand zoom).
- **Repaint on zoom:** rebuild paths at each scale · build `Path`s once in grid units and scale the canvas;
  stroke widths divided by the current scale (painter `repaint:` = the `TransformationController`). Chosen.
- **Small countries:** nothing (untappable) · labels · **a dot at the anchor** for countries with data whose
  on-screen size is under 6 dp. Chosen.
- **Custom origins:** (a) add `catalog_items.isoCode` + an "On the map as…" picker (schema bump, export field,
  UI) · (b) match custom labels to country names (fragile, locale dependent) · (c) **list them separately
  under the map**. Chosen (c): smallest; built-in list already has every coffee-producing country of
  ADR-0008, so custom origins are mostly regions or blends. (a) stays possible later with its own ADR.

## Decision
- `WorldMap` (pure Dart, `lib/features/stats/data/world_map.dart`) decodes the asset and owns hit testing:
  in this order (amended 2026-12-01, see Notes; all distances in grid units, computed from the current scale):
  1. the nearest **dot** whose drawn radius + 2 dp (4 + 2 dp) contains the point;
  2. else the **country with brews** (shaded) whose rings contain the point (even-odd over all its rings);
  3. else the nearest **dot** within the dot slop (4 + 12 = 16 dp);
  4. else **any** country whose rings contain the point; else null.
  Countries without ISO are never hit.
- `WorldMapPainter` draws land, fills by class, hairline borders, dots and the selected outline, all colors
  from `ChartStyle` (theme roles; green scale for data, brown outline for selection, never red). Paths are
  cached per decoded map. Semantics: one node per country with data at its anchor (label = name + brews,
  `onTap` = select).
- Fill classes: fixed thresholds of brews in the period, `[1, 3, 10, 30, 100]` (5 green steps), legend
  "1–2 · 3–9 · 10–29 · 30–99 · 100+". Fixed thresholds keep the legend readable and stable across periods.
- Custom origins and "unknown origin" are rows in the list under the map, never on the map; no schema change.

## Consequences
- No dependency; one widget (`OriginsMap`) serves the Stats preview (static) and the full-screen page
  (interactive).
- Users who typed a custom country don't see it on the map; the list explains "not on the map".
- Hit testing is pure and unit-tested for every built-in origin's anchor.

## Notes
- 2026-12-01 (M10 review, Rita): the first rule was "the nearest dot within the 16 dp slop wins, then the
  containing country". At 1× on a 360 dp phone the slop covers whole neighbours, so tapping 14 of 47 built-in
  anchors opened the wrong country (e.g. KE → RW, CO → PA). The ordered rule above lets a tap on a shaded
  country win over a nearby dot unless the tap is on the dot itself; the wide slop only helps when the tap
  lands on an unshaded country or the sea. Amended in place because the rule had not shipped yet (same
  milestone); later changes need a superseding ADR.
- 2026-12-01 (owner feedback rc.5): the double-tap zoom is removed. A `DoubleTapGestureRecognizer` in the arena
  held every single tap for the double-tap window (~300 ms), so the outline came late; the map now answers
  `onTapUp` with no double-tap recognizer, and one-hand zoom moves to **+ / − buttons** (48 dp, handed side, ×2,
  1×–8×). Only countries with data are tappable: `originsMapHit` drops a rule-4 hit on a country without data,
  and such countries are drawn as flat land without borders. The hit order itself is unchanged.
