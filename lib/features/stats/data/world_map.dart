import 'dart:typed_data';

/// Bundled asset path of the world map (ADR-0027).
const String worldMapAsset = 'assets/map/world_110m.bin';

/// Magic bytes ("CDWM") that start every map asset.
const List<int> worldMapMagic = [0x43, 0x44, 0x57, 0x4D];

/// Binary format version understood by [WorldMap.decode].
const int worldMapVersion = 1;

/// One country of the map, in grid units (y grows downwards).
class MapCountry {
  /// Creates a country; the bounding box is derived from [rings].
  MapCountry({
    required this.iso,
    required this.anchorX,
    required this.anchorY,
    required this.rings,
  }) {
    var x0 = 1 << 30, y0 = 1 << 30, x1 = -(1 << 30), y1 = -(1 << 30);
    for (final ring in rings) {
      for (var i = 0; i < ring.length; i += 2) {
        if (ring[i] < x0) x0 = ring[i];
        if (ring[i] > x1) x1 = ring[i];
        if (ring[i + 1] < y0) y0 = ring[i + 1];
        if (ring[i + 1] > y1) y1 = ring[i + 1];
      }
    }
    minX = x0;
    minY = y0;
    maxX = x1;
    maxY = y1;
  }

  /// ISO 3166-1 alpha-2 code; null when the source has none.
  final String? iso;

  /// Tap anchor, guaranteed inside the country by the build tool.
  final int anchorX, anchorY;

  /// Rings as x0, y0, x1, y1, ... (holes included: fill is even-odd).
  final List<Int32List> rings;

  /// Bounding box of all rings.
  late final int minX, minY, maxX, maxY;
}

/// Even-odd point-in-polygon test over several rings stored as x, y pairs.
bool pointInRings(double x, double y, Iterable<Int32List> rings) {
  var inside = false;
  for (final ring in rings) {
    final n = ring.length ~/ 2;
    for (var i = 0, j = n - 1; i < n; j = i++) {
      final xi = ring[2 * i], yi = ring[2 * i + 1];
      final xj = ring[2 * j], yj = ring[2 * j + 1];
      if ((yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) {
        inside = !inside;
      }
    }
  }
  return inside;
}

/// The decoded world map and its hit testing (ADR-0027, ADR-0028).
class WorldMap {
  /// Creates a map from already decoded countries.
  WorldMap({
    required this.width,
    required this.height,
    required this.countries,
  }) {
    for (final c in countries) {
      final iso = c.iso;
      if (iso != null) _byIso[iso] = c;
    }
  }

  /// Decodes the v1 binary asset; throws [FormatException] when it is corrupt.
  factory WorldMap.decode(ByteData data) {
    final r = _Reader(data);
    for (final m in worldMapMagic) {
      if (r.u8() != m) throw const FormatException('Bad world map magic');
    }
    if (r.u8() != worldMapVersion) {
      throw const FormatException('Unsupported world map version');
    }
    final width = r.u16(), height = r.u16(), count = r.u16();
    if (width == 0 || height == 0) {
      throw const FormatException('Empty world map grid');
    }
    final countries = <MapCountry>[];
    for (var c = 0; c < count; c++) {
      final a = r.u8(), b = r.u8();
      String? iso;
      if (!(a == 0x2D && b == 0x2D)) {
        if (!_isUpper(a) || !_isUpper(b)) {
          throw const FormatException('Bad ISO code');
        }
        iso = String.fromCharCodes([a, b]);
      }
      final ax = r.u16(), ay = r.u16();
      final ringCount = r.varint();
      if (ringCount > r.remaining) {
        throw const FormatException('Truncated world map');
      }
      final rings = <Int32List>[];
      for (var i = 0; i < ringCount; i++) {
        final points = r.varint();
        if (points * 2 > r.remaining) {
          throw const FormatException('Truncated world map');
        }
        final ring = Int32List(points * 2);
        var x = 0, y = 0;
        for (var p = 0; p < points; p++) {
          x += r.zigzag();
          y += r.zigzag();
          if (x < 0 || x > width || y < 0 || y > height) {
            throw const FormatException('Point outside the grid');
          }
          ring[2 * p] = x;
          ring[2 * p + 1] = y;
        }
        rings.add(ring);
      }
      countries.add(
        MapCountry(iso: iso, anchorX: ax, anchorY: ay, rings: rings),
      );
    }
    if (r.remaining != 0) {
      throw const FormatException('Trailing bytes in world map');
    }
    return WorldMap(width: width, height: height, countries: countries);
  }

  /// Grid size in units.
  final int width, height;

  /// All countries, sorted by ISO code (no-ISO countries last).
  final List<MapCountry> countries;

  final Map<String, MapCountry> _byIso = {};

  /// The country with this ISO code, or null.
  MapCountry? byIso(String iso) => _byIso[iso];

  /// ADR-0028 hit test, in grid units: (1) the nearest of [dots] within
  /// [dotRadius] (the drawn dot); (2) else a containing country in [shaded];
  /// (3) else the nearest dot within [dotSlop]; (4) else any containing
  /// country. Containment is even-odd over all rings (bbox prefilter);
  /// countries without ISO never hit.
  String? hitTest(
    double x,
    double y, {
    Set<String> dots = const {},
    Set<String> shaded = const {},
    double dotRadius = 0,
    double dotSlop = 0,
  }) {
    final onDot = _nearestDot(x, y, dots, dotRadius);
    if (onDot != null) return onDot;
    final inside = _containing(x, y);
    if (inside != null && shaded.contains(inside)) return inside;
    return _nearestDot(x, y, dots, dotSlop) ?? inside;
  }

  String? _nearestDot(double x, double y, Set<String> dots, double radius) {
    String? best;
    var bestD = radius * radius;
    for (final iso in dots) {
      final c = _byIso[iso];
      if (c == null) continue;
      final dx = c.anchorX - x, dy = c.anchorY - y;
      final d = dx * dx + dy * dy;
      if (d <= bestD) {
        bestD = d;
        best = iso;
      }
    }
    return best;
  }

  String? _containing(double x, double y) {
    for (final c in countries) {
      final iso = c.iso;
      if (iso == null) continue;
      if (x < c.minX || x > c.maxX || y < c.minY || y > c.maxY) continue;
      if (pointInRings(x, y, c.rings)) return iso;
    }
    return null;
  }

  static bool _isUpper(int c) => c >= 0x41 && c <= 0x5A;
}

class _Reader {
  _Reader(this._d);
  final ByteData _d;
  int _pos = 0;

  int get remaining => _d.lengthInBytes - _pos;

  void _need(int n) {
    if (remaining < n) throw const FormatException('Truncated world map');
  }

  int u8() {
    _need(1);
    return _d.getUint8(_pos++);
  }

  int u16() {
    _need(2);
    final v = _d.getUint16(_pos, Endian.little);
    _pos += 2;
    return v;
  }

  int varint() {
    var result = 0;
    for (var shift = 0; shift < 35; shift += 7) {
      final b = u8();
      result |= (b & 0x7F) << shift;
      if (b & 0x80 == 0) return result;
    }
    throw const FormatException('Bad varint');
  }

  int zigzag() {
    final v = varint();
    return (v >> 1) ^ -(v & 1);
  }
}
