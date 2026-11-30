// Pure functions that turn Natural Earth GeoJSON into the compact world map
// asset (ADR-0027). No dart:io; see README.md for how to run the tool.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:coffee_diary/features/stats/data/world_map.dart'
    show pointInRings, worldMapMagic, worldMapVersion;

/// Grid width in units; the height follows from the latitude band.
const int gridWidth = 4096;

/// Latitude of the top and the bottom edge of the grid, in degrees.
const double topLat = 84, bottomLat = -56;

/// Douglas-Peucker tolerance in grid units.
const double simplifyTolerance = 1;

/// A grid point (y grows downwards).
typedef GridPoint = ({int x, int y});

/// A country ready to be encoded: rings are open (no repeated last point).
class EncodedCountry {
  /// Creates a country; [iso] null means "no ISO code in the source".
  const EncodedCountry({
    required this.iso,
    required this.anchorX,
    required this.anchorY,
    required this.rings,
  });

  /// ISO 3166-1 alpha-2 code, or null.
  final String? iso;

  /// Tap anchor in grid units.
  final int anchorX, anchorY;

  /// Outer rings and holes (even-odd fill).
  final List<List<GridPoint>> rings;
}

const double _a1 = 1.340264, _a2 = -0.081106, _a3 = 0.000893, _a4 = 0.003796;

/// Equal Earth projection, central meridian 0 (unit sphere, y up).
({double x, double y}) equalEarth(double lonDeg, double latDeg) {
  final lam = lonDeg * math.pi / 180, phi = latDeg * math.pi / 180;
  final theta = math.asin(math.sqrt(3) / 2 * math.sin(phi));
  final t2 = theta * theta, t6 = t2 * t2 * t2;
  final x =
      2 *
      math.sqrt(3) *
      lam *
      math.cos(theta) /
      (3 * (9 * _a4 * t2 * t6 + 7 * _a3 * t6 + 3 * _a2 * t2 + _a1));
  final y = theta * (_a1 + _a2 * t2 + t6 * (_a3 + _a4 * t2));
  return (x: x, y: y);
}

/// Douglas-Peucker; keeps the first and the last point.
List<GridPoint> simplify(List<GridPoint> ring, double tolerance) {
  if (ring.length < 3) return List.of(ring);
  final keep = List<bool>.filled(ring.length, false);
  keep[0] = keep[ring.length - 1] = true;
  final stack = <(int, int)>[(0, ring.length - 1)];
  while (stack.isNotEmpty) {
    final (a, b) = stack.removeLast();
    var worst = -1.0;
    var at = -1;
    for (var i = a + 1; i < b; i++) {
      final d = _distance(ring[i], ring[a], ring[b]);
      if (d > worst) {
        worst = d;
        at = i;
      }
    }
    if (at >= 0 && worst > tolerance) {
      keep[at] = true;
      stack
        ..add((a, at))
        ..add((at, b));
    }
  }
  return [
    for (var i = 0; i < ring.length; i++)
      if (keep[i]) ring[i],
  ];
}

double _distance(GridPoint p, GridPoint a, GridPoint b) {
  final dx = (b.x - a.x).toDouble(), dy = (b.y - a.y).toDouble();
  final len2 = dx * dx + dy * dy;
  if (len2 == 0) return math.sqrt(_sq(p.x - a.x) + _sq(p.y - a.y));
  return ((p.x - a.x) * dy - (p.y - a.y) * dx).abs() / math.sqrt(len2);
}

double _sq(num v) => (v * v).toDouble();

Int32List _flat(List<GridPoint> ring) {
  final out = Int32List(ring.length * 2);
  for (var i = 0; i < ring.length; i++) {
    out[2 * i] = ring[i].x;
    out[2 * i + 1] = ring[i].y;
  }
  return out;
}

/// Signed area of an open ring (shoelace).
double _signedArea(List<GridPoint> r) {
  var s = 0.0;
  for (var i = 0, j = r.length - 1; i < r.length; j = i++) {
    s += (r[j].x * r[i].y - r[i].x * r[j].y).toDouble();
  }
  return s / 2;
}

/// ADR-0027: the area centroid of [largestRing] if it lies inside the
/// country (the ring plus [others], even-odd), else the midpoint of the widest
/// inside span on the centroid's scanline (C-shaped countries).
GridPoint anchorOf(
  List<GridPoint> largestRing, {
  List<List<GridPoint>> others = const [],
}) {
  final all = [_flat(largestRing), for (final o in others) _flat(o)];
  bool inside(int x, int y) => pointInRings(x.toDouble(), y.toDouble(), all);

  final area = _signedArea(largestRing);
  double cx = 0, cy = 0;
  if (area == 0) {
    for (final p in largestRing) {
      cx += p.x;
      cy += p.y;
    }
    cx /= largestRing.length;
    cy /= largestRing.length;
  } else {
    for (
      var i = 0, j = largestRing.length - 1;
      i < largestRing.length;
      j = i++
    ) {
      final a = largestRing[j], b = largestRing[i];
      final cross = (a.x * b.y - b.x * a.y).toDouble();
      cx += (a.x + b.x) * cross;
      cy += (a.y + b.y) * cross;
    }
    cx /= 6 * area;
    cy /= 6 * area;
  }
  final centre = (x: cx.round(), y: cy.round());
  if (inside(centre.x, centre.y)) return centre;

  for (var off = 0; off < 4096; off++) {
    for (final y in off == 0 ? [centre.y] : [centre.y - off, centre.y + off]) {
      final xs = <double>[];
      for (final ring in all) {
        final n = ring.length ~/ 2;
        for (var i = 0, j = n - 1; i < n; j = i++) {
          final xi = ring[2 * i], yi = ring[2 * i + 1];
          final xj = ring[2 * j], yj = ring[2 * j + 1];
          if ((yi > y) != (yj > y)) {
            xs.add((xj - xi) * (y - yi) / (yj - yi) + xi);
          }
        }
      }
      xs.sort();
      GridPoint? best;
      var bestWidth = -1.0;
      for (var k = 0; k + 1 < xs.length; k += 2) {
        final w = xs[k + 1] - xs[k];
        if (w <= bestWidth) continue;
        final p = (x: ((xs[k] + xs[k + 1]) / 2).round(), y: y);
        if (inside(p.x, p.y)) {
          best = p;
          bestWidth = w;
        }
      }
      if (best != null) return best;
    }
  }
  return largestRing.first;
}

/// Reads the countries of a Natural Earth Admin-0 FeatureCollection:
/// drops Antarctica, keys, projects, simplifies, anchors and sorts them.
/// Throws [FormatException] for a feature that is not a (Multi)Polygon.
List<EncodedCountry> countriesFromGeoJson(Map<String, Object?> geojson) {
  final xMax = equalEarth(180, 0).x;
  final yTop = equalEarth(0, topLat).y;
  final scale = gridWidth / (2 * xMax);
  final height = mapHeight();

  GridPoint project(List<Object?> c) {
    final lon = (c[0]! as num).toDouble(), lat = (c[1]! as num).toDouble();
    final p = equalEarth(lon, lat.clamp(bottomLat, topLat));
    return (
      x: ((p.x + xMax) * scale).round().clamp(0, gridWidth),
      y: ((yTop - p.y) * scale).round().clamp(0, height),
    );
  }

  List<GridPoint> ringOf(List<Object?> coords) {
    final out = <GridPoint>[];
    for (final c in coords) {
      final p = project(c! as List<Object?>);
      if (out.isEmpty || out.last != p) out.add(p);
    }
    return out;
  }

  final entries = <(String?, List<List<GridPoint>>)>[];
  final features = geojson['features']! as List<Object?>;
  for (final f in features) {
    final feature = f! as Map<String, Object?>;
    final props = feature['properties']! as Map<String, Object?>;
    if (props['ADM0_A3'] == 'ATA') continue;
    String? key;
    for (final name in ['ISO_A2_EH', 'ISO_A2']) {
      final v = props[name];
      if (v is String && v != '-99' && v.length == 2) {
        key = v;
        break;
      }
    }
    final geometry = feature['geometry']! as Map<String, Object?>;
    final coords = geometry['coordinates']! as List<Object?>;
    final polygons = switch (geometry['type']) {
      'Polygon' => [coords],
      'MultiPolygon' => [for (final p in coords) p! as List<Object?>],
      final t => throw FormatException('Unsupported geometry $t'),
    };
    final rings = <List<GridPoint>>[];
    for (final polygon in polygons) {
      for (final ring in polygon) {
        var r = ringOf(ring! as List<Object?>);
        if (r.length > 1 && r.first == r.last) r = r.sublist(0, r.length - 1);
        // Keep the closing point while simplifying so both ends are pinned.
        final closed = r.length < 2 ? r : [...r, r.first];
        final s = simplify(closed, simplifyTolerance);
        rings.add(s.length > 1 ? s.sublist(0, s.length - 1) : s);
      }
    }
    entries.add((key, rings));
  }

  final countries = <(int, EncodedCountry)>[];
  for (var i = 0; i < entries.length; i++) {
    final (key, all) = entries[i];
    var largest = -1;
    var largestArea = -1.0;
    for (var r = 0; r < all.length; r++) {
      final a = _signedArea(all[r]).abs();
      if (a > largestArea) {
        largestArea = a;
        largest = r;
      }
    }
    if (largest < 0) continue;
    final kept = <List<GridPoint>>[
      for (var r = 0; r < all.length; r++)
        if (r == largest || all[r].length >= 3) all[r],
    ];
    final keptLargest = kept.indexOf(all[largest]);
    final anchor = anchorOf(
      kept[keptLargest],
      others: [
        for (var r = 0; r < kept.length; r++)
          if (r != keptLargest) kept[r],
      ],
    );
    countries.add((
      i,
      EncodedCountry(
        iso: key,
        anchorX: anchor.x,
        anchorY: anchor.y,
        rings: kept,
      ),
    ));
  }
  countries.sort((a, b) {
    final ka = a.$2.iso, kb = b.$2.iso;
    if (ka == null || kb == null) {
      if (ka == kb) return a.$1.compareTo(b.$1);
      return ka == null ? 1 : -1;
    }
    final c = ka.compareTo(kb);
    return c != 0 ? c : a.$1.compareTo(b.$1);
  });
  return [for (final c in countries) c.$2];
}

/// Grid height in units for the [topLat]..[bottomLat] band.
int mapHeight() {
  final xMax = equalEarth(180, 0).x;
  final scale = gridWidth / (2 * xMax);
  return ((equalEarth(0, topLat).y - equalEarth(0, bottomLat).y) * scale)
      .round();
}

/// Encodes the v1 binary asset (ADR-0027); deterministic.
Uint8List encodeWorldMap(
  List<EncodedCountry> countries, {
  required int width,
  required int height,
}) {
  final out = BytesBuilder(copy: false)
    ..add(worldMapMagic)
    ..addByte(worldMapVersion);
  void u16(int v) {
    if (v < 0 || v > 0xFFFF) throw RangeError.range(v, 0, 0xFFFF);
    out
      ..addByte(v & 0xFF)
      ..addByte(v >> 8);
  }

  void varint(int v) {
    if (v < 0) throw RangeError.value(v, 'varint');
    while (v >= 0x80) {
      out.addByte((v & 0x7F) | 0x80);
      v >>= 7;
    }
    out.addByte(v);
  }

  void zigzag(int v) => varint((v << 1) ^ (v >> 63));

  u16(width);
  u16(height);
  u16(countries.length);
  for (final c in countries) {
    final iso = c.iso;
    if (iso == null) {
      out
        ..addByte(0x2D)
        ..addByte(0x2D);
    } else {
      if (iso.length != 2) throw ArgumentError.value(iso, 'iso');
      out
        ..addByte(iso.codeUnitAt(0))
        ..addByte(iso.codeUnitAt(1));
    }
    u16(c.anchorX);
    u16(c.anchorY);
    varint(c.rings.length);
    for (final ring in c.rings) {
      varint(ring.length);
      var px = 0, py = 0;
      for (final p in ring) {
        zigzag(p.x - px);
        zigzag(p.y - py);
        px = p.x;
        py = p.y;
      }
    }
  }
  return out.toBytes();
}
