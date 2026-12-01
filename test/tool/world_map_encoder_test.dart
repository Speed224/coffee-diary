import 'dart:typed_data';

import 'package:coffee_diary/features/stats/data/world_map.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/world_map/world_map_encoder.dart';

GridPoint p(int x, int y) => (x: x, y: y);

List<GridPoint> rect(int x0, int y0, int x1, int y1) => [
  p(x0, y0),
  p(x1, y0),
  p(x1, y1),
  p(x0, y1),
];

WorldMap decode(Uint8List b) => WorldMap.decode(ByteData.sublistView(b));

void main() {
  test('equalEarth known values and symmetry', () {
    expect(equalEarth(0, 0), (x: 0.0, y: 0.0));
    expect(equalEarth(180, 0).x, closeTo(2.70663, 1e-4));
    expect(equalEarth(0, 90).y, closeTo(1.31736, 1e-4));
    final a = equalEarth(40, 30), b = equalEarth(-40, -30);
    expect(a.x, closeTo(-b.x, 1e-12));
    expect(mapHeight(), inInclusiveRange(1768, 1772));
  });

  test('simplify keeps ends, drops collinear and near points', () {
    expect(simplify([p(0, 0), p(5, 0), p(10, 0), p(10, 10)], 1), [
      p(0, 0),
      p(10, 0),
      p(10, 10),
    ]);
    expect(simplify([p(0, 0), p(50, 1), p(100, 0)], 2), [p(0, 0), p(100, 0)]);
  });

  test('anchorOf stays inside C shapes and out of holes', () {
    final c = [
      p(0, 0),
      p(100, 0),
      p(100, 20),
      p(20, 20),
      p(20, 80),
      p(100, 80),
      p(100, 100),
      p(0, 100),
    ];
    final a = anchorOf(c);
    final ring = Int32List.fromList([
      for (final q in c) ...[q.x, q.y],
    ]);
    expect(pointInRings(a.x.toDouble(), a.y.toDouble(), [ring]), isTrue);
    expect(anchorOf(rect(0, 0, 100, 40)), p(50, 20));
    final h = anchorOf(rect(0, 0, 100, 100), others: [rect(30, 30, 70, 70)]);
    expect(h.x > 30 && h.x < 70 && h.y > 30 && h.y < 70, isFalse);
  });

  test('countriesFromGeoJson: keys, Antarctica, holes, sort, bad geometry', () {
    Map<String, Object?> f(String t, Object c, String iso, String a3) => {
      'properties': {'ISO_A2_EH': iso, 'ISO_A2': '-99', 'ADM0_A3': a3},
      'geometry': {'type': t, 'coordinates': c},
    };
    List<List<num>> sq(num a, num b) => [
      [a, a],
      [b, a],
      [b, b],
      [a, b],
      [a, a],
    ];
    final out = countriesFromGeoJson({
      'features': [
        f('Polygon', [sq(0, 10)], '-99', 'XXX'),
        f('Polygon', [sq(-80, -70)], 'AQ', 'ATA'),
        f(
          'MultiPolygon',
          [
            [sq(20, 40), sq(25, 35)],
          ],
          'ZA',
          'ZAF',
        ),
      ],
    });
    expect(out.map((c) => c.iso), ['ZA', null]);
    expect(out.first.rings, hasLength(2));
    expect(
      () => countriesFromGeoJson({
        'features': [
          f('Point', [0, 0], 'XX', 'XXX'),
        ],
      }),
      throwsFormatException,
    );
  });

  test('encode and decode round trip, varint edges, corrupt bytes', () {
    final fixture = [
      EncodedCountry(
        iso: 'AA',
        anchorX: 10,
        anchorY: 10,
        rings: [rect(0, 0, 100, 100), rect(30, 30, 70, 70)],
      ),
      EncodedCountry(
        iso: null,
        anchorX: 150,
        anchorY: 150,
        rings: [rect(140, 140, 160, 160)],
      ),
    ];
    final good = encodeWorldMap(fixture, width: 200, height: 200);
    final map = decode(good);
    expect(map.countries.map((c) => c.iso), ['AA', null]);
    expect(map.countries[0].rings.map((r) => r.toList()), [
      [0, 0, 100, 0, 100, 100, 0, 100],
      [30, 30, 70, 30, 70, 70, 30, 70],
    ]);
    expect(map.hitTest(50, 50), isNull);
    expect(map.hitTest(10, 50), 'AA');
    expect(map.hitTest(150, 150), isNull);

    var x = 16384;
    final ring = <GridPoint>[];
    for (final d in [0, 1, -1, 63, -63, 64, -64, 8191, -8191, 8192]) {
      x += d;
      ring.add(p(x, x.abs() % 500));
    }
    final big = decode(
      encodeWorldMap(
        [
          EncodedCountry(iso: 'BB', anchorX: 0, anchorY: 0, rings: [ring]),
        ],
        width: 40000,
        height: 600,
      ),
    );
    final out = big.countries.single.rings.single;
    expect([
      for (var i = 0; i < out.length; i += 2) p(out[i], out[i + 1]),
    ], ring);

    for (final bad in [
      [...good]..[0] = 0,
      [...good]..[4] = 2,
      [...good, 0],
      good.sublist(0, good.length - 3),
      <int>[],
    ]) {
      expect(() => decode(Uint8List.fromList(bad)), throwsFormatException);
    }
  });
}
