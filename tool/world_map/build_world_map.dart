// Builds assets/map/world_110m.bin from the pinned Natural Earth GeoJSON.
// Usage: dart run tool/world_map/build_world_map.dart --source <geojson> --out <bin>
import 'dart:convert';
import 'dart:io';

import 'world_map_encoder.dart';

const String _usage =
    'Usage: dart run tool/world_map/build_world_map.dart '
    '--source <geojson> --out <file>';

Future<void> main(List<String> args) async {
  String? source, out;
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--source' when i + 1 < args.length:
        source = args[++i];
      case '--out' when i + 1 < args.length:
        out = args[++i];
      default:
        stderr.writeln(_usage);
        exit(64);
    }
  }
  if (source == null || out == null) {
    stderr.writeln(_usage);
    exit(64);
  }

  final List<EncodedCountry> countries;
  try {
    final json = jsonDecode(await File(source).readAsString());
    countries = countriesFromGeoJson(json as Map<String, Object?>);
  } on FormatException catch (e) {
    stderr.writeln('Invalid source: ${e.message}');
    exit(1);
  }
  final bytes = encodeWorldMap(
    countries,
    width: gridWidth,
    height: mapHeight(),
  );
  await File(out).writeAsBytes(bytes);

  var rings = 0, points = 0;
  for (final c in countries) {
    rings += c.rings.length;
    for (final r in c.rings) {
      points += r.length;
    }
  }
  stdout.writeln(
    'countries: ${countries.length}, rings: $rings, points: $points, '
    'bytes: ${bytes.length}',
  );
}
