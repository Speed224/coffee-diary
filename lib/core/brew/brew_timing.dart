import '../db/app_database.dart';
import '../equipment/brew_method_config.dart';
import '../equipment/brew_values.dart';

/// Longest brew time that can be stored (ADR-0013).
const Duration maxBrewTime = Duration(hours: 48);

/// Most pour marks a brew can have.
const int maxPourMarks = 30;

/// Which timer phases a method (or a brew) has; the data behind the timer.
class TimerPhases {
  /// Creates a phase set.
  const TimerPhases({this.bloom = false, this.pours = false});

  /// The phases of [m] (ADR-0011).
  factory TimerPhases.of(BrewMethod m) =>
      TimerPhases(bloom: m.hasBloom, pours: m.hasPours);

  /// Whether the bloom end is marked.
  final bool bloom;

  /// Whether pours are marked.
  final bool pours;

  /// The phases in either set.
  TimerPhases operator |(TimerPhases other) =>
      TimerPhases(bloom: bloom || other.bloom, pours: pours || other.pours);

  @override
  bool operator ==(Object other) =>
      other is TimerPhases && other.bloom == bloom && other.pours == pours;

  @override
  int get hashCode => Object.hash(bloom, pours);
}

/// Times of a brew in milliseconds from the start (immutable).
class BrewTiming {
  /// Creates a timing; every part is optional until checked.
  const BrewTiming({this.totalMs, this.bloomEndMs, this.pourMs = const []});

  /// Total brew time.
  final int? totalMs;

  /// When the bloom ended.
  final int? bloomEndMs;

  /// When each pour was marked.
  final List<int> pourMs;

  /// True when nothing is set.
  bool get isEmpty => totalMs == null && bloomEndMs == null && pourMs.isEmpty;

  /// The phases that have a mark.
  TimerPhases get present =>
      TimerPhases(bloom: bloomEndMs != null, pours: pourMs.isNotEmpty);

  /// This timing without the marks of phases not in [p]; the total is kept.
  BrewTiming only(TimerPhases p) => BrewTiming(
    totalMs: totalMs,
    bloomEndMs: p.bloom ? bloomEndMs : null,
    pourMs: p.pours ? pourMs : const [],
  );
}

/// Sorts the pours of [t] and enforces the ADR-0013 invariants.
///
/// Throws [ArgumentError] for marks without a total, duplicate pours or more
/// than [maxPourMarks], and [RangeError] for values out of range or order.
/// This is the only place these rules exist; forms reuse the constants.
BrewTiming checkBrewTiming(BrewTiming t) {
  final pours = [...t.pourMs]..sort();
  final total = t.totalMs;
  final bloom = t.bloomEndMs;
  if (total == null) {
    if (bloom != null || pours.isNotEmpty) {
      throw ArgumentError.notNull('totalMs');
    }
    return const BrewTiming();
  }
  if (pours.length > maxPourMarks) {
    throw ArgumentError.value(pours.length, 'pourMs', 'too many pours');
  }
  for (var i = 1; i < pours.length; i++) {
    if (pours[i] == pours[i - 1]) {
      throw ArgumentError.value(pours[i], 'pourMs', 'duplicate');
    }
  }
  if (total <= 0 || total > maxBrewTime.inMilliseconds) {
    throw RangeError.value(total, 'totalMs', 'out of 1-48 h');
  }
  if (bloom != null && (bloom <= 0 || bloom >= total)) {
    throw RangeError.value(bloom, 'bloomEndMs', 'must be inside the total');
  }
  for (final p in pours) {
    if (p <= (bloom ?? 0) || p >= total) {
      throw RangeError.value(p, 'pourMs', 'must be after the bloom, in total');
    }
  }
  return BrewTiming(totalMs: total, bloomEndMs: bloom, pourMs: pours);
}

/// The stored values and times of a brew.
extension BrewRow on Brew {
  /// The numeric, grinder and grind values.
  BrewValues get values => BrewValues(
    doseGrams: doseGrams,
    waterGrams: waterGrams,
    beverageGrams: beverageGrams,
    waterTempC: waterTempC,
    grinderId: grinderId,
    grindSetting: grindSetting,
  );

  /// The stored times.
  BrewTiming get timing => BrewTiming(
    totalMs: totalTimeMs,
    bloomEndMs: bloomEndMs,
    pourMs: pourMarksMs,
  );
}
