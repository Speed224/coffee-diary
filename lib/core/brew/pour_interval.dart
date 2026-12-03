/// One pour of a brew: when the water started and when it stopped, in
/// milliseconds from the start of the brew (ADR-0044), and how many grams of
/// water it poured (ADR-0047).
///
/// [endMs] is null when the end is unknown: pours recorded before schema v13
/// were single marks, and a pour of a running timer is still open. [grams]
/// is null when not entered.
class PourInterval {
  /// Creates a pour from [startMs] to [endMs] of [grams].
  const PourInterval(this.startMs, [this.endMs, this.grams]);

  /// Reads the export form `{"startMs": int, "endMs": int?, "grams": num?}`;
  /// null when [json] is not a map with an int `startMs` (an unknown item is
  /// dropped). A non-int `endMs` reads as unknown, a non-number `grams` as
  /// none.
  static PourInterval? fromJson(Object? json) {
    if (json is! Map) return null;
    final start = json['startMs'];
    final end = json['endMs'];
    final grams = json['grams'];
    if (start is! int) return null;
    return PourInterval(
      start,
      end is int ? end : null,
      grams is num ? grams.toDouble() : null,
    );
  }

  /// When the water started.
  final int startMs;

  /// When the water stopped; null when unknown or still open.
  final int? endMs;

  /// Grams of water poured in this pour (not the scale reading); null when
  /// not entered.
  final double? grams;

  /// How long the water ran; null when the end is unknown.
  int? get durationMs {
    final end = endMs;
    return end == null ? null : end - startMs;
  }

  /// This pour with [grams] (null clears them).
  PourInterval withGrams(double? grams) => PourInterval(startMs, endMs, grams);

  /// The export form; `endMs` is always present (null when unknown), `grams`
  /// only when entered (so rows written before v16 read the same).
  Map<String, Object?> toJson() => {
    'startMs': startMs,
    'endMs': endMs,
    'grams': ?grams,
  };

  @override
  bool operator ==(Object other) =>
      other is PourInterval &&
      other.startMs == startMs &&
      other.endMs == endMs &&
      other.grams == grams;

  @override
  int get hashCode => Object.hash(startMs, endMs, grams);

  @override
  String toString() => 'PourInterval($startMs, $endMs, $grams)';
}
