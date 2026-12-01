# World map asset

Generates `assets/map/world_110m.bin`, the offline world map of the origins map (ADR-0027, ADR-0028).

## Source

- Natural Earth **v5.1.2**, 1:110m Admin-0 countries:
  `https://raw.githubusercontent.com/nvkelso/natural-earth-vector/v5.1.2/geojson/ne_110m_admin_0_countries.geojson`
- 838,726 bytes, SHA-256 `6866c877d39cba9c357620878839b336d569f8c662d3cfab4cb1dbe2d39c977f`
  (check with `shasum -a 256 <file>` before use).
- Licence: public domain, <https://www.naturalearthdata.com/about/terms-of-use/>.
  Credit (not required, given anyway): "Made with Natural Earth. Free vector and raster map data @
  naturalearthdata.com."
- The source is **not committed**; download it by hand into a folder outside the repository.

## Regenerate

```sh
dart run tool/world_map/build_world_map.dart \
  --source /path/to/ne_110m_admin_0_countries.geojson \
  --out assets/map/world_110m.bin
```

The output is deterministic (running it twice gives identical bytes): 176 countries, 280 rings,
7,935 points, 17,947 bytes. Regenerate only when changing the source version, in its own commit.
Exit codes: 64 bad arguments, 1 invalid source (a feature that is not a Polygon/MultiPolygon).

## What it does

Drops Antarctica; key = `ISO_A2_EH`, else `ISO_A2`, `-99` = none; Equal Earth projection; 4096-unit-wide
grid from 84 N to 56 S (height 1770); Douglas-Peucker at 1 unit; rings with fewer than 3 distinct points
are dropped except a country's largest; holes are kept (even-odd fill, e.g. Lesotho inside South Africa);
tap anchor = area centroid of the largest ring if inside the country, else the midpoint of the widest
inside span on its scanline (C-shaped countries). Countries are sorted by key, no key last.

## Format v1 (little-endian)

`"CDWM"`, `u8 version = 1`, `u16 width`, `u16 height`, `u16 count`; per country: 2 ASCII bytes ISO
(`--` = none), `u16 anchorX`, `u16 anchorY`, `varint rings`; per ring: `varint points`, then zigzag-varint
deltas of x, y (first point from 0, 0). Decoder: `lib/features/stats/data/world_map.dart`.
