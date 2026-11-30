import 'dart:io';
import 'dart:typed_data';

import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/features/stats/data/world_map.dart';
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

  test('every country with an ISO hits itself at its anchor', () {
    for (final c in map.countries.where((c) => c.iso != null)) {
      final hit = map.hitTest(c.anchorX.toDouble(), c.anchorY.toDouble());
      // Tiny states may sit inside a neighbour's simplified outline.
      if (hit != c.iso) {
        expect(c.maxX - c.minX, lessThan(8), reason: c.iso);
      }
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

  test('Rwanda dot wins over its neighbours', () {
    final rw = map.byIso('RW')!;
    final x = rw.anchorX - 10.0, y = rw.anchorY.toDouble();
    expect(map.hitTest(x, y, dots: {'RW'}, dotSlop: 16), 'RW');
    expect(map.hitTest(x, y, dots: {'RW'}, dotSlop: 2), isNot('RW'));
  });

  test('anchors of C-shaped countries are inside', () {
    for (final iso in ['HT', 'VN', 'NO', 'IL', 'HR']) {
      final c = map.byIso(iso)!;
      expect(
        pointInRings(c.anchorX.toDouble(), c.anchorY.toDouble(), c.rings),
        isTrue,
        reason: iso,
      );
    }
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
