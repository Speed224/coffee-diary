import 'dart:math' as math;

import '../db/app_database.dart';
import '../equipment/brew_method_config.dart';
import '../equipment/brew_values.dart';
import '../utils/durations.dart';
import 'pour_grams.dart';
import 'pour_interval.dart';

export 'pour_interval.dart';

part 'timing_segments.dart';

/// Longest brew time that can be stored (ADR-0013).
const Duration maxBrewTime = Duration(hours: 48);

/// Most pours a brew can have.
const int maxPours = 30;

/// Which timer phases a method (or a brew) has; the data behind the timer.
class TimerPhases {
  /// Creates a phase set.
  const TimerPhases({this.bloom = false, this.pours = false});

  /// The phases of [m] (ADR-0011).
  factory TimerPhases.of(BrewMethod m) =>
      TimerPhases(bloom: m.hasBloom, pours: m.hasPours);

  /// Whether the brew starts with a bloom (bloom pour, then rest).
  final bool bloom;

  /// Whether pours are timed.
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

/// Times of a brew in milliseconds from the start (immutable, ADR-0044).
///
/// The bloom pour runs from 0 to [bloomPourEndMs], the bloom from 0 to
/// [bloomEndMs]; each pour is a [PourInterval]. Derived values (durations,
/// gaps, drawdown) are null when an end they need is unknown, never zero.
/// The grams of the bloom water and of each pour ride along (ADR-0047).
class BrewTiming {
  /// Creates a timing; every part is optional until checked.
  const BrewTiming({
    this.totalMs,
    this.bloomPourEndMs,
    this.bloomEndMs,
    this.pours = const [],
    this.bloomPourGrams,
  });

  /// Total brew time (the elapsed time at the final pause).
  final int? totalMs;

  /// When the bloom water stopped.
  final int? bloomPourEndMs;

  /// When the bloom ended.
  final int? bloomEndMs;

  /// The pours in start order (as [checkBrewTiming] returns them).
  final List<PourInterval> pours;

  /// Grams of the bloom water (ADR-0047); needs a bloom.
  final double? bloomPourGrams;

  /// True when nothing is set.
  bool get isEmpty =>
      totalMs == null &&
      bloomPourEndMs == null &&
      bloomEndMs == null &&
      pours.isEmpty &&
      bloomPourGrams == null;

  /// Whether the bloom or a pour has grams.
  bool get hasGrams =>
      bloomPourGrams != null || pours.any((p) => p.grams != null);

  /// This timing with [bloom] grams and the pours' grams by order from
  /// [pours] (a missing or null entry clears that pour's grams).
  BrewTiming withGrams({double? bloom, List<double?> pours = const []}) =>
      BrewTiming(
        totalMs: totalMs,
        bloomPourEndMs: bloomPourEndMs,
        bloomEndMs: bloomEndMs,
        pours: [
          for (final (i, p) in this.pours.indexed)
            p.withGrams(i < pours.length ? pours[i] : null),
        ],
        bloomPourGrams: bloom,
      );

  /// The phases that have a mark.
  TimerPhases get present => TimerPhases(
    bloom: bloomEndMs != null || bloomPourEndMs != null,
    pours: pours.isNotEmpty,
  );

  /// This timing without the marks of phases not in [p]; the total is kept.
  BrewTiming only(TimerPhases p) => BrewTiming(
    totalMs: totalMs,
    bloomPourEndMs: p.bloom ? bloomPourEndMs : null,
    bloomEndMs: p.bloom ? bloomEndMs : null,
    pours: p.pours ? pours : const [],
    bloomPourGrams: p.bloom ? bloomPourGrams : null,
  );

  /// How long the bloom lasted: from the start to its end.
  int? get bloomMs => bloomEndMs;

  /// How long each pour ran, in order; null for an unknown end.
  List<int?> get pourDurationsMs => [for (final p in pours) p.durationMs];

  /// The pause between each pour and the next (one fewer than the pours);
  /// null when the earlier pour's end is unknown.
  List<int?> get gapsMs => [
    for (var i = 1; i < pours.length; i++)
      switch (pours[i - 1].endMs) {
        final end? => pours[i].startMs - end,
        null => null,
      },
  ];

  /// From the end of the last pour to the total; null without a total, a
  /// pour, or the last pour's end.
  int? get drawdownMs {
    final total = totalMs;
    final end = pours.isEmpty ? null : pours.last.endMs;
    return total == null || end == null ? null : total - end;
  }

  @override
  bool operator ==(Object other) =>
      other is BrewTiming &&
      other.totalMs == totalMs &&
      other.bloomPourEndMs == bloomPourEndMs &&
      other.bloomEndMs == bloomEndMs &&
      other.bloomPourGrams == bloomPourGrams &&
      _samePours(other.pours, pours);

  static bool _samePours(List<PourInterval> a, List<PourInterval> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    totalMs,
    bloomPourEndMs,
    bloomEndMs,
    bloomPourGrams,
    Object.hashAll(pours),
  );

  @override
  String toString() =>
      'BrewTiming($totalMs, bloomPour: $bloomPourEndMs, bloom: $bloomEndMs, '
      'bloomGrams: $bloomPourGrams, $pours)';
}

/// Sorts the pours of [t] by start and enforces the ADR-0044 invariants.
///
/// - Any mark needs a total; `0 < total ≤ 48 h`.
/// - `0 < bloomPourEnd ≤ bloomEnd ≤ total`; a bloom pour end needs a bloom
///   end.
/// - Pours: at most [maxPours], distinct starts, `bloomEnd ≤ start < total`,
///   `start < end ≤ total`, and none starts before the previous one ends
///   (touching is fine: an auto-closed pour ends where the next starts).
/// - Grams (ADR-0047): each through [checkPourGrams]; bloom grams need a
///   bloom end.
///
/// Throws [ArgumentError] for marks without a total, a bloom pour end
/// without a bloom end, duplicate starts or too many pours, and [RangeError]
/// for values out of range or order. This is the only place these rules
/// exist; forms reuse the constants.
BrewTiming checkBrewTiming(BrewTiming t) {
  final pours = [...t.pours]..sort((a, b) => a.startMs.compareTo(b.startMs));
  final total = t.totalMs;
  final bloomPour = t.bloomPourEndMs;
  final bloom = t.bloomEndMs;
  final bloomGrams = t.bloomPourGrams;
  if (total == null) {
    if (bloomPour != null ||
        bloom != null ||
        pours.isNotEmpty ||
        bloomGrams != null) {
      throw ArgumentError.notNull('totalMs');
    }
    return const BrewTiming();
  }
  if (bloomGrams != null) {
    if (bloom == null) throw ArgumentError.notNull('bloomEndMs');
    checkPourGrams(bloomGrams, 'bloomPourGrams');
  }
  for (final p in pours) {
    if (p.grams case final g?) checkPourGrams(g, 'pours');
  }
  if (pours.length > maxPours) {
    throw ArgumentError.value(pours.length, 'pours', 'too many pours');
  }
  for (var i = 1; i < pours.length; i++) {
    if (pours[i].startMs == pours[i - 1].startMs) {
      throw ArgumentError.value(pours[i].startMs, 'pours', 'duplicate start');
    }
  }
  if (total <= 0 || total > maxBrewTime.inMilliseconds) {
    throw RangeError.value(total, 'totalMs', 'out of 1-48 h');
  }
  if (bloom != null && (bloom <= 0 || bloom > total)) {
    throw RangeError.value(bloom, 'bloomEndMs', 'must be inside the total');
  }
  if (bloomPour != null) {
    if (bloom == null) throw ArgumentError.notNull('bloomEndMs');
    if (bloomPour <= 0 || bloomPour > bloom) {
      throw RangeError.value(bloomPour, 'bloomPourEndMs', 'not in the bloom');
    }
  }
  // The earliest the next pour may start.
  var floor = bloom ?? 0;
  for (final p in pours) {
    if (p.startMs < floor || p.startMs >= total) {
      throw RangeError.value(p.startMs, 'pours', 'start out of order');
    }
    final end = p.endMs;
    if (end != null && (end <= p.startMs || end > total)) {
      throw RangeError.value(end, 'pours', 'end out of order');
    }
    floor = end ?? p.startMs + 1;
  }
  return BrewTiming(
    totalMs: total,
    bloomPourEndMs: bloomPour,
    bloomEndMs: bloom,
    pours: pours,
    bloomPourGrams: bloomGrams,
  );
}

/// A pour as `m:ss–m:ss` (en dash), or just its start when the end is
/// unknown (CSV and the brew detail).
String formatPourInterval(PourInterval p) {
  String time(int ms) => formatBrewDuration(Duration(milliseconds: ms));
  final end = p.endMs;
  return end == null ? time(p.startMs) : '${time(p.startMs)}–${time(end)}';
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
    grindClicks: grindClicks,
    grindRpm: grindRpm,
  );

  /// The stored times.
  BrewTiming get timing => BrewTiming(
    totalMs: totalTimeMs,
    bloomPourEndMs: bloomPourEndMs,
    bloomEndMs: bloomEndMs,
    pours: pours,
    bloomPourGrams: bloomPourGrams,
  );
}
