// A coffee's growing altitude in metres above sea level (ADR-0042). Pure Dart:
// the label reader uses it too.

/// Lowest altitude accepted, in metres.
const int minAltitudeM = 0;

/// Highest altitude accepted, in metres.
const int maxAltitudeM = 6000;

/// An altitude range in whole metres; a single value has [minM] == [maxM].
class Altitude {
  /// Creates a range; check it with [checkAltitude].
  const Altitude(this.minM, this.maxM);

  /// The range of two stored columns, or null when they are empty.
  static Altitude? of(int? minM, int? maxM) =>
      minM == null || maxM == null ? null : Altitude(minM, maxM);

  /// The range typed in a form: [to] empty = a single value; an empty [from]
  /// with a [to] is that single value too.
  static Altitude? typed(int? from, int? to) => from == null
      ? (to == null ? null : Altitude(to, to))
      : Altitude(from, to ?? from);

  /// Lower bound.
  final int minM;

  /// Upper bound (equal to [minM] for a single value).
  final int maxM;

  /// Whether this is one value, not a range.
  bool get single => minM == maxM;

  @override
  bool operator ==(Object other) =>
      other is Altitude && other.minM == minM && other.maxM == maxM;

  @override
  int get hashCode => Object.hash(minM, maxM);

  @override
  String toString() => 'Altitude($minM–$maxM m)';
}

/// The one altitude rule (repository, import check, form, label reader): both
/// or none, [minAltitudeM]–[maxAltitudeM], min ≤ max. Throws [ArgumentError]
/// or [RangeError].
void checkAltitude(int? minM, int? maxM) {
  if (minM == null && maxM == null) return;
  if (minM == null || maxM == null) {
    throw ArgumentError('altitude min and max are both or none');
  }
  for (final (name, v) in [('altitudeMinM', minM), ('altitudeMaxM', maxM)]) {
    if (v < minAltitudeM || v > maxAltitudeM) {
      throw RangeError.range(v, minAltitudeM, maxAltitudeM, name);
    }
  }
  if (maxM < minM) {
    throw RangeError.value(maxM, 'altitudeMaxM', 'below altitudeMinM');
  }
}
