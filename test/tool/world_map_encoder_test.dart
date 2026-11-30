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

Map<String, Object?> feature(
  String type,
  Object coords, {
  String? iso,
  String a3 = 'XXX',
}) => {
  'type': 'Feature',
  'properties': {'ISO_A2_EH': iso ?? '-99', 'ISO_A2': '-99', 'ADM0_A3': a3},
  'geometry': {'type': type, 'coordinates': coords},
};

void main() {
  group('equalEarth', () {
    test('known values and symmetry', () {
      expect(equalEarth(0, 0).x, 0);
      expect(equalEarth(0, 0).y, 0);
      expect(equalEarth(180, 0).x, closeTo(2.70663, 1e-4));
      expect(equalEarth(0, 90).y, closeTo(1.31736, 1e-4));
      final a = equalEarth(40, 30), b = equalEarth(-40, -30);
      expect(a.x, closeTo(-b.x, 1e-12));
      expect(a.y, closeTo(-b.y, 1e-12));
    });

    test('grid extents', () {
      expect(gridWidth, 4096);
      expect(mapHeight(), inInclusiveRange(1768, 1772));
    });
  });

  group('simplify', () {
    test('keeps ends and drops collinear points', () {
      final line = [p(0, 0), p(5, 0), p(10, 0), p(10, 10)];
      expect(simplify(line, 1), [p(0, 0), p(10, 0), p(10, 10)]);
    });

    test('keeps a closed ring corner and a far point', () {
      final ring = [...rect(0, 0, 100, 100), p(0, 0)];
      expect(simplify(ring, 1), ring);
    });

    test('drops a point within tolerance', () {
      final line = [p(0, 0), p(50, 1), p(100, 0)];
      expect(simplify(line, 2), [p(0, 0), p(100, 0)]);
    });
  });

  group('anchorOf', () {
    test('a convex ring gets its centroid', () {
      expect(anchorOf(rect(0, 0, 100, 40)), p(50, 20));
    });

    test('a C-shaped ring gets an anchor inside it', () {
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
      final anchor = anchorOf(c);
      expect(
        pointInRings(anchor.x.toDouble(), anchor.y.toDouble(), [
          Int32List.fromList([
            for (final q in c) ...[q.x, q.y],
          ]),
        ]),
        isTrue,
      );
      expect(anchor.x, lessThan(20));
    });

    test('an anchor avoids a hole', () {
      final outer = rect(0, 0, 100, 100);
      final hole = rect(30, 30, 70, 70);
      final a = anchorOf(outer, others: [hole]);
      final inHole = a.x > 30 && a.x < 70 && a.y > 30 && a.y < 70;
      expect(inHole, isFalse);
    });
  });

  group('countriesFromGeoJson', () {
    test('keys, Antarctica, hole and sorting', () {
      final countries = countriesFromGeoJson({
        'features': [
          feature('Polygon', [
            [
              [0, 0],
              [10, 0],
              [10, 10],
              [0, 10],
              [0, 0],
            ],
          ]),
          feature(
            'Polygon',
            [
              [
                [0, -70],
                [10, -70],
                [10, -80],
                [0, -80],
                [0, -70],
              ],
            ],
            iso: 'AQ',
            a3: 'ATA',
          ),
          feature('MultiPolygon', [
            [
              [
                [20, 0],
                [40, 0],
                [40, 20],
                [20, 20],
                [20, 0],
              ],
              [
                [25, 5],
                [25, 15],
                [35, 15],
                [35, 5],
                [25, 5],
              ],
            ],
          ], iso: 'ZA'),
        ],
      });
      expect(countries.map((c) => c.iso), ['ZA', null]);
      expect(countries.first.rings, hasLength(2));
    });

    test('rejects other geometries', () {
      expect(
        () => countriesFromGeoJson({
          'features': [
            feature('Point', [0, 0]),
          ],
        }),
        throwsFormatException,
      );
    });
  });

  group('encode and decode', () {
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

    test('round trip with a hole and a no-ISO country', () {
      final bytes = encodeWorldMap(fixture, width: 200, height: 200);
      final map = WorldMap.decode(ByteData.sublistView(bytes));
      expect(map.width, 200);
      expect(map.height, 200);
      expect(map.countries.map((c) => c.iso), ['AA', null]);
      expect(map.byIso('AA')!.anchorX, 10);
      expect(map.countries[0].rings.map((r) => r.toList()), [
        [0, 0, 100, 0, 100, 100, 0, 100],
        [30, 30, 70, 30, 70, 70, 30, 70],
      ]);
      expect(map.hitTest(50, 50), isNull);
      expect(map.hitTest(10, 50), 'AA');
      expect(map.hitTest(150, 150), isNull);
    });

    test('varint edge values survive', () {
      final deltas = [0, 1, -1, 63, -63, 64, -64, 8191, -8191, 8192];
      var x = 8192 * 2;
      final ring = <GridPoint>[];
      for (final d in deltas) {
        x += d;
        ring.add(p(x, (x.abs() % 500)));
      }
      final bytes = encodeWorldMap(
        [
          EncodedCountry(iso: 'BB', anchorX: 0, anchorY: 0, rings: [ring]),
        ],
        width: 40000,
        height: 600,
      );
      final map = WorldMap.decode(ByteData.sublistView(bytes));
      final out = map.countries.single.rings.single;
      expect([
        for (var i = 0; i < out.length; i += 2) p(out[i], out[i + 1]),
      ], ring);
    });

    test('rejects corrupt bytes', () {
      final good = encodeWorldMap(fixture, width: 200, height: 200);
      WorldMap decode(List<int> b) =>
          WorldMap.decode(ByteData.sublistView(Uint8List.fromList(b)));
      expect(() => decode([...good]..[0] = 0), throwsFormatException);
      expect(() => decode([...good]..[4] = 2), throwsFormatException);
      expect(() => decode([...good, 0]), throwsFormatException);
      expect(
        () => decode(good.sublist(0, good.length - 3)),
        throwsFormatException,
      );
      expect(() => decode(const []), throwsFormatException);
    });
  });
}
