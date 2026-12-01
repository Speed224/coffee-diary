import 'dart:io';

import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/features/stats/data/world_map.dart';
import 'package:coffee_diary/features/stats/data/world_map_license.dart';
import 'package:coffee_diary/features/stats/ui/map/origins_map.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final bytes = File(worldMapAsset).readAsBytesSync();
  final map = WorldMap.decode(ByteData.sublistView(bytes));

  test('asset header and size budget', () {
    expect(bytes.sublist(0, 4), worldMapMagic);
    expect(bytes[4], worldMapVersion);
    expect(map.width, 4096);
    expect(map.height, closeTo(1770, 2));
    expect(bytes.length, lessThanOrEqualTo(64 * 1024));
  });

  test('every built-in origin is present once and tappable at its anchor', () {
    for (final iso in CatalogKind.origin.builtInKeys) {
      expect(
        map.countries.where((c) => c.iso == iso),
        hasLength(1),
        reason: iso,
      );
      final c = map.byIso(iso)!;
      expect(c.rings, isNotEmpty, reason: iso);
      expect(map.hitTest(c.anchorX.toDouble(), c.anchorY.toDouble()), iso);
    }
  });

  test('open sea is nothing', () {
    expect(map.hitTest(1500, 700), isNull);
  });

  test('Lesotho wins over South Africa (hole)', () {
    final ls = map.byIso('LS')!;
    expect(map.hitTest(ls.anchorX.toDouble(), ls.anchorY.toDouble()), 'LS');
    final za = map.byIso('ZA')!;
    expect(
      pointInRings(ls.anchorX.toDouble(), ls.anchorY.toDouble(), za.rings),
      isFalse,
    );
    expect(za.rings.length, greaterThan(1));
  });

  test('anchors hit themselves with all origins shaded at 360 dp; '
      'Rwanda stays reachable from inside DR Congo', () {
    final all = {for (final iso in CatalogKind.origin.builtInKeys) iso: 1};
    final rw = map.byIso('RW')!;
    // (shaded, iso, dp offset from its anchor, zoom)
    final rows = [
      for (final zoom in [1.0, 2.5])
        for (final iso in ['KE', 'CO', 'TZ', 'ET', 'MX', 'VN'])
          (all, iso, 0.0, zoom),
      (const {'RW': 1}, 'RW', -10.0, 1.0),
      (all, 'RW', 0.0, 1.0),
    ];
    for (final (shaded, iso, dx, zoom) in rows) {
      final px = 360 / map.width * zoom;
      final c = map.byIso(iso)!;
      final x = c.anchorX + dx / px, y = c.anchorY.toDouble();
      expect(
        originsMapHit(map, shaded, x, y, px),
        iso,
        reason: '$iso at ${zoom}x',
      );
    }
    expect(
      map.hitTest(rw.anchorX - 10 / (360 / map.width), rw.anchorY.toDouble()),
      isNot('RW'),
    );
  });

  test('LicenseRegistry credits Natural Earth', () async {
    registerMapLicense();
    final packages = await LicenseRegistry.licenses
        .expand((l) => l.packages)
        .toList();
    expect(packages, contains('Natural Earth'));
  });

  test('truncated or garbled bytes are rejected', () {
    WorldMap decode(List<int> b) =>
        WorldMap.decode(ByteData.sublistView(Uint8List.fromList(b)));
    expect(
      () => decode(bytes.sublist(0, bytes.length - 1)),
      throwsFormatException,
    );
    expect(() => decode(bytes.sublist(0, 100)), throwsFormatException);
    expect(() => decode([...bytes, 1]), throwsFormatException);
    expect(() => decode([...bytes]..[1] = 0), throwsFormatException);
    expect(() => decode([...bytes]..[4] = 9), throwsFormatException);
  });
}
