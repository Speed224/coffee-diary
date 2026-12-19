/// How a method extracts, which picks the suggestion rules (ADR-0061).
enum BrewStyle {
  /// Flow-through: water runs through the coffee; the total time is a result.
  percolation,

  /// Immersion: the coffee steeps in the water; the steep time is a lever.
  immersion,
}

/// The style stored as [stored]; null for null or an unknown name (a newer
/// app's value stays in the database but reads as no style).
BrewStyle? parseBrewStyle(String? stored) {
  for (final s in BrewStyle.values) {
    if (s.name == stored) return s;
  }
  return null;
}
