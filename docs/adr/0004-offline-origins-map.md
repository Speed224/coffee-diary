# ADR-0004: Offline origins map from bundled public-domain geodata

- Status: Proposed · 2026-11-29 (implemented in M10)

## Context
The owner wants a map of the origins of coffees drunk. Tile-based maps (MapLibre, OSM tiles,
ridemountainpig/flightcn) need network access and add large native dependencies.

## Decision
Bundle a simplified **Natural Earth 1:110m countries** dataset (public domain), pre-processed at
build time into a compact asset (target < 300 KB). Draw it with `CustomPainter`, filling the
countries that appear in `coffees.originCountry` with a color scale by number of brews.

## Consequences
No network, no map SDK, small size. No zoom to region/farm level (country granularity only);
can be revisited later with an optional online layer.
