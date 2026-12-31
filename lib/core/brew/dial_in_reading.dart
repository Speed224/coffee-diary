import 'dart:math' as math;

import '../equipment/brew_style.dart';
import '../equipment/grind_scale.dart';
import 'cup_taste.dart';
import 'dial_in_config.dart';
import 'dial_in_targets.dart';
import 'dial_in_trial.dart';
import 'extraction.dart';
import 'suggestion.dart';

/// The strength band a suggestion aims at, and whether it is the user's own.
typedef StrengthTarget = ({NumBand band, bool personal});

/// The newest trial as the dial-in rules read it (ADR-0061), and the moves
/// they choose from: [suggest], [grind], [ratioChange].
class DialInReading {
  /// Reads the newest of [trials] (oldest first, not empty).
  DialInReading(this.trials, this.ctx) : trial = trials.last;

  /// Every trial, oldest first.
  final List<DialInTrial> trials;

  /// The method, the roast and the grinder.
  final DialInContext ctx;

  /// The newest trial.
  final DialInTrial trial;

  /// Its taste in one word.
  late final CupTaste? taste = readTaste(trial);

  /// The time band to aim at.
  late final TimeTarget target = timeTarget(trials, ctx)!;

  /// Its time against [target]; null without a time.
  late final Speed? speed = switch (trial.timeS) {
    final time? => speedOf(time, target.band),
    null => null,
  };

  /// The grams its ratio is computed from.
  late final double? amount = amountOf(trial, ctx.ratioBasis);

  /// Its ratio, when known.
  late final double? ratio = switch (amount) {
    final grams? => grams / trial.doseG,
    null => null,
  };

  /// Its extraction yield in percent, when known.
  late final double? extraction = extractionYield(
    tds: trial.tdsPercent,
    beverage: trial.beverageG,
    dose: trial.doseG,
  );

  /// The water's bicarbonate, when high enough to explain the taste.
  double? get _hardWater {
    final mgL = trial.bicarbonateMgL;
    final dull = taste == CupTaste.bitter || taste == CupTaste.flat;
    return mgL != null && mgL > hardWaterBicarbonate && dull ? mgL : null;
  }

  /// A suggestion carrying everything the texts say about this reading.
  Suggestion suggest(
    SuggestionChange change,
    SuggestionReason reason,
    Confidence confidence, {
    num? from,
    num? to,
    int? clicks,
    bool bigStep = false,
    bool scaleEnd = false,
    StrengthTarget? strength,
    IntBand? roastBand,
    double? secondsPerClick,
    bool ratioEdge = false,
  }) => Suggestion(
    brewId: trial.brewId,
    change: change,
    reason: reason,
    confidence: confidence,
    from: from,
    to: to,
    clicks: clicks,
    bigStep: bigStep,
    scaleEnd: scaleEnd,
    taste: taste,
    timeS: trial.timeS,
    speed: speed,
    target: target,
    ratio: ratio,
    extraction: extraction,
    tds: trial.tdsPercent,
    strengthTarget: strength?.band,
    personalStrength: strength?.personal ?? false,
    roastBand: roastBand,
    secondsPerClick: secondsPerClick,
    hardWaterMgL: _hardWater,
    ratioEdge: ratioEdge,
  );

  /// Grinds [finer] or coarser by one taste step, or by more when the user's
  /// own brews say how much the time moves ([useSlope]).
  Suggestion grind(
    SuggestionReason reason,
    Confidence confidence, {
    required bool finer,
    bool ratioEdge = false,
    StrengthTarget? strength,
    bool useSlope = true,
  }) {
    final change = finer
        ? SuggestionChange.grindFiner
        : SuggestionChange.grindCoarser;
    final scale = ctx.grinder;
    final from = trial.grind;
    if (scale == null || from == null) {
      return suggest(
        change,
        reason,
        confidence,
        // The size of the move is known without the current dial value.
        clicks: scale == null ? null : (scale.tasteStep / scale.step).round(),
        ratioEdge: ratioEdge,
        strength: strength,
      );
    }
    // The dial number goes down to grind finer, up on a reversed dial.
    final down = finer != scale.reversed;
    final (:steps, :secondsPerClick) = useSlope
        ? _stepsToTarget(scale, down: down)
        : _oneStep;
    final to = _moved(from, steps, scale, down: down);
    final end = to == from;
    return suggest(
      change,
      reason,
      end ? Confidence.low : confidence,
      from: from,
      to: to,
      clicks: ((to - from).abs() / scale.step).round(),
      bigStep: steps == 2,
      scaleEnd: end,
      secondsPerClick: secondsPerClick,
      ratioEdge: ratioEdge,
      strength: strength,
    );
  }

  /// More or less water, guarded by the usual ratio (DI15, section 3.8): at
  /// its edge, or without a ratio, the grind changes instead.
  Suggestion ratioChange(
    SuggestionReason reason,
    Confidence confidence, {
    required bool stronger,
    StrengthTarget? strength,
  }) {
    final grams = amount;
    final r = ratio;
    if (grams == null || r == null) {
      return grind(finer: stronger, reason, Confidence.low, strength: strength);
    }
    final least = ctx.tuning.ratio.min;
    final most = ctx.tuning.ratio.max + ratioStep;
    final goal = stronger
        ? math.max(least, r - ratioStep)
        : math.min(most, r + ratioStep);
    final to = (trial.doseG * goal).round();
    final allowed = stronger ? r > least : r < most;
    if (!allowed || to == grams.round()) {
      return grind(
        finer: stronger,
        reason,
        confidence,
        ratioEdge: true,
        strength: strength,
      );
    }
    return suggest(
      stronger ? SuggestionChange.stronger : SuggestionChange.weaker,
      reason,
      confidence,
      from: grams,
      to: to,
      strength: strength,
    );
  }

  static const _GrindMove _oneStep = (steps: 1, secondsPerClick: null);

  /// How many taste steps bring the time to the middle of the band, from the
  /// slope of the user's brews; one step when it says nothing usable, or that
  /// the dial should go the other way than [down].
  _GrindMove _stepsToTarget(GrinderScale scale, {required bool down}) {
    final time = trial.timeS;
    if (ctx.style != BrewStyle.percolation || time == null) return _oneStep;
    final slope = _secondsPerDialUnit(scale);
    if (slope == null) return _oneStep;
    final need = ((target.band.min + target.band.max) / 2 - time) / slope;
    if (need == 0 || (need < 0) != down) return _oneStep;
    return (
      steps: (need.abs() / scale.tasteStep).round().clamp(1, maxGrindSteps),
      secondsPerClick: slope.abs() * scale.step,
    );
  }

  /// Seconds per dial unit from the user's own brews, least squares (DI13).
  double? _secondsPerDialUnit(GrinderScale scale) {
    final id = trial.grinderId;
    if (id == null) return null;
    final points = [
      for (final p in trials)
        if (p.grinderId == id &&
            (p.doseG - trial.doseG).abs() <= slopeDoseSlackG &&
            p.grind != null &&
            p.timeS != null)
          (x: p.grind!, y: p.timeS!.toDouble()),
    ];
    if (points.length < slopeMinPoints) return null;
    final xs = points.map((p) => p.x);
    final spread = xs.reduce(math.max) - xs.reduce(math.min);
    if (spread / scale.tasteStep < slopeMinSpreadSteps - 1e-9) return null;
    final mx = xs.reduce((a, b) => a + b) / points.length;
    final my = points.map((p) => p.y).reduce((a, b) => a + b) / points.length;
    var sxy = 0.0, sxx = 0.0;
    for (final p in points) {
      sxy += (p.x - mx) * (p.y - my);
      sxx += (p.x - mx) * (p.x - mx);
    }
    if (sxx == 0) return null;
    final slope = sxy / sxx;
    return slope.abs() * scale.tasteStep >= slopeMinSecondsPerStep
        ? slope
        : null;
  }
}

/// Taste steps to turn, and the seconds one click is worth when measured.
typedef _GrindMove = ({int steps, double? secondsPerClick});

/// [from] moved by [steps] taste steps, kept inside the scale; a value already
/// outside it never moves further out.
double _moved(
  double from,
  int steps,
  GrinderScale scale, {
  required bool down,
}) {
  final by = steps * scale.tasteStep;
  if (down) {
    final to = from - by;
    return roundDial(to < scale.min ? math.min(from, scale.min) : to);
  }
  final to = from + by;
  return roundDial(to > scale.max ? math.max(from, scale.max) : to);
}
