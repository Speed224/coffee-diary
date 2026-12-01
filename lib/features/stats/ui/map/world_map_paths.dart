import 'dart:ui';

import '../../data/world_map.dart';

/// One [Path] per country of a [WorldMap] in grid units, aligned with
/// `map.countries`. Built once per map (ADR-0028).
class WorldMapPaths {
  WorldMapPaths._(this.paths);

  /// The (cached) paths of [map].
  factory WorldMapPaths.of(WorldMap map) =>
      _cache[map] ??= WorldMapPaths._(_build(map));

  static final Expando<WorldMapPaths> _cache = Expando<WorldMapPaths>();

  /// `paths[i]` draws `map.countries[i]`; fill is even-odd so holes stay open.
  final List<Path> paths;

  static List<Path> _build(WorldMap map) {
    final paths = <Path>[];
    for (final country in map.countries) {
      final path = Path()..fillType = PathFillType.evenOdd;
      for (final ring in country.rings) {
        path.addPolygon([
          for (var i = 0; i < ring.length; i += 2)
            Offset(ring[i].toDouble(), ring[i + 1].toDouble()),
        ], true);
      }
      paths.add(path);
    }
    return paths;
  }
}
