import '../db/app_database.dart';
import '../db/built_ins.dart';

/// A decoded `data.json` object.
typedef JsonMap = Map<String, Object?>;

/// `exportSteps[v]` turns a data.json map of version v into version v + 1
/// (ADR-0020). Missing arrays mean "empty" in every version, so steps whose
/// schema change only added tables are the identity. Every `schemaVersion`
/// bump adds an entry here and a fixture test.
final Map<int, JsonMap Function(JsonMap)> exportSteps = {
  1: _same,
  2: _same,
  3: _v3To4,
  4: _same,
  5: _same, // v6 added coffees.photoPath: a v5 row has none (null)
  6: _same, // v7 added the brews_brewed_at index only (M8)
  7: _same, // v8 added grinder scales and brews/recipes grindClicks, grindRpm (null in v7)
};

JsonMap _same(JsonMap json) => json;

/// Mirrors the DB step `from3To4`: a brew without a method gets the built-in
/// V60, a brew without pour marks gets none.
JsonMap _v3To4(JsonMap json) {
  final brews = json['brews'];
  if (brews is! List) return json;
  return {
    ...json,
    'brews': [
      for (final b in brews)
        if (b is Map)
          {
            ...b.cast<String, Object?>(),
            'methodId': b['methodId'] ?? builtInId('method', 'v60'),
            'pourMarksMs': b['pourMarksMs'] ?? const <int>[],
          }
        else
          b,
    ],
  };
}

/// Applies the steps from version [from] up to the current schema version and
/// sets `schemaVersion`; [json] is not modified.
JsonMap migrateExport(JsonMap json, int from) {
  var current = json;
  for (var v = from; v < AppDatabase.latestSchemaVersion; v++) {
    final step = exportSteps[v];
    if (step == null) throw StateError('No export step for version $v');
    current = step(current);
  }
  return {...current, 'schemaVersion': AppDatabase.latestSchemaVersion};
}
