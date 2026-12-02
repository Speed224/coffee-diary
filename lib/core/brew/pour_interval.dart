/// One pour of a brew: when the water started and when it stopped, in
/// milliseconds from the start of the brew (ADR-0044).
///
/// [endMs] is null when the end is unknown: pours recorded before schema v13
/// were single marks, and a pour of a running timer is still open.
class PourInterval {
  /// Creates a pour from [startMs] to [endMs].
  const PourInterval(this.startMs, [this.endMs]);

  /// Reads the export form `{"startMs": int, "endMs": int?}`; null when
  /// [json] is not a map with an int `startMs` (an unknown item is dropped).
  /// A non-int `endMs` reads as unknown.
  static PourInterval? fromJson(Object? json) {
    if (json is! Map) return null;
    final start = json['startMs'];
    final end = json['endMs'];
    if (start is! int) return null;
    return PourInterval(start, end is int ? end : null);
  }

  /// When the water started.
  final int startMs;

  /// When the water stopped; null when unknown or still open.
  final int? endMs;

  /// How long the water ran; null when the end is unknown.
  int? get durationMs {
    final end = endMs;
    return end == null ? null : end - startMs;
  }

  /// The export form; `endMs` is always present (null when unknown).
  Map<String, Object?> toJson() => {'startMs': startMs, 'endMs': endMs};

  @override
  bool operator ==(Object other) =>
      other is PourInterval && other.startMs == startMs && other.endMs == endMs;

  @override
  int get hashCode => Object.hash(startMs, endMs);

  @override
  String toString() => 'PourInterval($startMs, $endMs)';
}
