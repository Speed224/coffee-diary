/// The strongest sensation of a cup, in one word (ADR-0061). Stored on the
/// brew as `quickTaste` and also the suggestion engine's taste reading.
enum CupTaste {
  /// Sharp, little sweetness.
  sour,

  /// Bitter, dries the mouth.
  bitter,

  /// Watery.
  weak,

  /// No faults but dull.
  flat,

  /// Balanced.
  good,
}

/// The taste stored as [stored]; null for null or an unknown name (a newer
/// app's value stays in the database but reads as not given).
CupTaste? parseCupTaste(String? stored) {
  for (final t in CupTaste.values) {
    if (t.name == stored) return t;
  }
  return null;
}
