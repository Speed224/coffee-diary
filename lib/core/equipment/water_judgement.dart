import 'water_params.dart';

// The coffee judgement of a water (ADR-0040, spec r5 §2.6). Pure Dart:
// computed from the values, never stored. The ranges are data on
// [WaterMetric]; the "?" sheet renders them from here, so no threshold lives
// in an ARB string.

/// The coffee-brewing level of a water. Declaration order = severity (worst
/// last).
enum WaterVerdict {
  /// Balanced minerals.
  excellent,

  /// A little harder or more alkaline than ideal.
  good,

  /// Low in minerals.
  light,

  /// Too soft to brew with alone; dilutes a harder water.
  onlyForBlending,

  /// Too hard or too alkaline.
  notRecommended,
}

/// A measure the judgement uses, with its ranges (ADR-0040).
enum WaterMetric {
  /// Total hardness as mg/L CaCO₃.
  hardness([
    (16, WaterVerdict.onlyForBlending),
    (49, WaterVerdict.light),
    (85, WaterVerdict.excellent),
    (150, WaterVerdict.good),
  ]),

  /// Alkalinity as mg/L CaCO₃.
  alkalinity([
    (9, WaterVerdict.onlyForBlending),
    (29, WaterVerdict.light),
    (75, WaterVerdict.excellent),
    (120, WaterVerdict.good),
  ]),

  /// Dry residue at 180 °C, mg/L.
  tds([
    (29, WaterVerdict.onlyForBlending),
    (74, WaterVerdict.light),
    (250, WaterVerdict.excellent),
  ]);

  const WaterMetric(this.bands);

  /// Ascending inclusive upper bounds in whole mg/L, from 0. Above the last:
  /// [WaterVerdict.notRecommended].
  final List<(int, WaterVerdict)> bands;

  /// True when the value is "as CaCO₃" (hardness, alkalinity); TDS is plain
  /// mg/L.
  bool get asCaCO3 => this != tds;

  /// The unrounded value of this measure for [v], or null when it cannot be
  /// computed.
  double? of(WaterValues v) => switch (this) {
    hardness => waterHardness(v),
    alkalinity => waterAlkalinity(v),
    tds => v[WaterParam.tds],
  };

  /// The level of a rounded value.
  WaterVerdict levelOf(int value) {
    for (final (upTo, level) in bands) {
      if (value <= upTo) return level;
    }
    return WaterVerdict.notRecommended;
  }
}

/// Fewer measures than this → "Not enough data".
const int minJudgedMetrics = 2;

/// The judgement of one water: its rounded measures and their levels.
class WaterJudgement {
  /// Creates a judgement from rounded [values].
  const WaterJudgement(this.values);

  /// The rounded value (`double.round()`) of every measure that can be
  /// computed, in [WaterMetric] order.
  final Map<WaterMetric, int> values;

  /// The level of each value in [values].
  Map<WaterMetric, WaterVerdict> get levels => {
    for (final MapEntry(key: m, value: v) in values.entries) m: m.levelOf(v),
  };

  /// The worst level, or null when fewer than [minJudgedMetrics] measures
  /// exist.
  WaterVerdict? get verdict {
    if (values.length < minJudgedMetrics) return null;
    return levels.values.reduce((a, b) => a.index >= b.index ? a : b);
  }
}

/// Judges [v] for coffee: each measure gets a level, the water the worst.
WaterJudgement judgeWater(WaterValues v) => WaterJudgement({
  for (final m in WaterMetric.values)
    if (m.of(v) case final x?) m: x.round(),
});
