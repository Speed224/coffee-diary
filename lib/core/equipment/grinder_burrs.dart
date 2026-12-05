/// The burr shapes a grinder can have (ADR-0058).
enum BurrType {
  /// Conical burrs.
  conical,

  /// Flat burrs.
  flat,

  /// A blade grinder (no burrs, so no burr size).
  blade,
}

/// The type stored as [stored]; null for null or an unknown name (a newer
/// app's value stays in the database but is shown as unset).
BurrType? burrTypeOf(String? stored) {
  for (final t in BurrType.values) {
    if (t.name == stored) return t;
  }
  return null;
}

/// Common burr diameters in millimetres, offered by the size sheet (data).
const List<int> burrSizesMm = [
  38,
  39,
  40,
  47,
  48,
  54,
  58,
  63,
  64,
  71,
  74,
  80,
  83,
  98,
];

/// Smallest burr diameter accepted, in millimetres.
const int minBurrSizeMm = 10;

/// Largest burr diameter accepted, in millimetres.
const int maxBurrSizeMm = 150;

/// Longest stored burr type text (an unknown name from a newer app).
const int maxBurrTypeLength = 32;

/// Checks a grinder's burrs: [type] null or 1-32 characters, [sizeMm] null or
/// 10-150, and no size for a `blade` grinder. Throws [ArgumentError]
/// ([RangeError] for the size). Repository, import, sync and form use it.
void checkGrinderBurrs(String? type, int? sizeMm) {
  if (type != null && (type.isEmpty || type.length > maxBurrTypeLength)) {
    throw ArgumentError.value(type, 'burrType', 'must be 1-32 characters');
  }
  if (sizeMm != null) {
    if (sizeMm < minBurrSizeMm || sizeMm > maxBurrSizeMm) {
      throw RangeError.range(
        sizeMm,
        minBurrSizeMm,
        maxBurrSizeMm,
        'burrSizeMm',
      );
    }
    if (type == BurrType.blade.name) {
      throw ArgumentError.value(sizeMm, 'burrSizeMm', 'a blade has no burrs');
    }
  }
}
