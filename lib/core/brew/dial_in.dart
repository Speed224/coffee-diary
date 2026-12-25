import 'dart:math' as math;

import '../db/app_database.dart';
import '../equipment/brew_field.dart';
import '../equipment/brew_style.dart';
import '../equipment/brew_values.dart';
import '../equipment/grind_scale.dart';
import '../rating/rating.dart';
import '../rating/ratings_repository.dart';
import '../utils/numbers.dart';
import 'brew_entry.dart';
import 'cup_taste.dart';
import 'dial_in_config.dart';
import 'extraction.dart';

export 'dial_in_config.dart';

/// The dial-in rules (ADR-0061): from the brews of one coffee (or blend) on
/// one method, ONE change for the next brew with its reason and confidence.
/// Pure Dart; every number is in `dial_in_config.dart`, texts are built
/// elsewhere. Derived on every build, never stored.

/// One brew, as the engine sees it.
class DialInTrial {
  /// Creates a trial.
  const DialInTrial({
    required this.brewId,
    required this.doseG,
    this.waterG,
    this.beverageG,
    this.tempC,
    this.grinderId,
    this.grind,
    this.timeS,
    this.pours,
    this.overall,
    this.scores = const {},
    this.flavorKeys = const {},
    this.quickTaste,
    this.tdsPercent,
    this.bicarbonateMgL,
  });

  /// The brew id.
  final String brewId;

  /// Coffee dose in grams.
  final double doseG;

  /// Water in grams.
  final double? waterG;

  /// Yield in grams.
  final double? beverageG;

  /// Water temperature in degrees Celsius.
  final int? tempC;

  /// The grinder id.
  final String? grinderId;

  /// The dial value: grind clicks, else the grind setting parsed as a number.
  final double? grind;

  /// Total time in seconds.
  final int? timeS;

  /// Number of pours; null when none were marked.
  final int? pours;

  /// The overall score (1-10) of the rating, if rated.
  final int? overall;

  /// The attribute scores that are set.
  final Map<RatingAttribute, int> scores;

  /// The built-in keys of the rating's flavour tags.
  final Set<String> flavorKeys;

  /// The quick taste, if given.
  final CupTaste? quickTaste;

  /// The cup's TDS in percent.
  final double? tdsPercent;

  /// The water's bicarbonate in mg/L.
  final double? bicarbonateMgL;
}

/// The engine's view of [e]; [flavorKeys] are its rating's built-in flavour
/// keys.
DialInTrial trialOf(BrewEntry e, {Set<String> flavorKeys = const {}}) {
  final b = e.brew;
  final rating = e.rating;
  final ms = b.totalTimeMs;
  final pours = b.pours.length;
  // On a dial with its own notation a typed "6" may mean number 6, not 6
  // clicks, so only stored clicks count there (ADR-0063).
  final setting = e.grinder?.dialNotation == null ? b.grindSetting : null;
  return DialInTrial(
    brewId: b.id,
    doseG: b.doseGrams,
    waterG: b.waterGrams,
    beverageG: b.beverageGrams,
    tempC: b.waterTempC,
    grinderId: b.grinderId,
    grind: b.grindClicks ?? (setting == null ? null : parseDecimal(setting)),
    timeS: ms == null ? null : (ms / 1000).round(),
    pours: pours == 0 ? null : pours,
    overall: rating?.overall,
    scores: rating == null
        ? const {}
        : RatingEntry(rating: rating, flavors: const []).scores,
    flavorKeys: flavorKeys,
    quickTaste: parseCupTaste(b.quickTaste),
    tdsPercent: b.tdsPercent,
    bicarbonateMgL: e.water?.bicarbonateMgL,
  );
}

/// A grinder's click scale and the size of one change worth tasting.
class GrinderScale {
  /// Creates a scale.
  const GrinderScale({
    required this.name,
    required this.min,
    required this.max,
    required this.step,
    this.clickMicrons,
    this.notation,
    this.reversed = false,
  });

  /// The grinder's name.
  final String name;

  /// First position.
  final double min;

  /// Last position.
  final double max;

  /// Distance between positions.
  final double step;

  /// Burr travel of one click in microns, when known.
  final double? clickMicrons;

  /// How the dial prints its numbers, when documented.
  final DialNotation? notation;

  /// Whether higher numbers are finer.
  final bool reversed;

  /// The smallest change worth tasting (DI11): with [clickMicrons], the
  /// clicks nearest to [tasteTravelMicrons], at least one (ADR-0063); else two
  /// clicks on a scale with [coarseScalePositions] or more positions, else one.
  double get tasteStep {
    if (clickMicrons case final microns?) {
      final clicks = (tasteTravelMicrons / microns).round();
      return _round2(step * math.max(1, clicks));
    }
    final positions = ((max - min) / step).round() + 1;
    return _round2(positions >= coarseScalePositions ? step * 2 : step);
  }
}

double _round2(double v) => (v * 100).round() / 100;

/// The click scale of [g]; null unless min, max and step are all set.
GrinderScale? scaleOf(Grinder? g) {
  final scale = g?.clickScale;
  if (g == null || scale == null) return null;
  return GrinderScale(
    name: g.name,
    min: scale.min,
    max: scale.max,
    step: scale.step,
    clickMicrons: g.clickMicrons,
    notation: g.dialNotation,
    reversed: g.dialReversed,
  );
}

/// The tuning of [m]: its built-in entry, else the one of [style].
MethodTuning tuningOf(BrewMethod m, BrewStyle style) =>
    tuningForKey(m.builtInKey, style);

/// What the rules need besides the trials.
class DialInContext {
  /// Creates a context.
  const DialInContext({
    required this.style,
    required this.tuning,
    this.ratioBasis = RatioBasis.water,
    this.roastKey,
    this.grinder,
  });

  /// The method's family.
  final BrewStyle style;

  /// The method's numbers.
  final MethodTuning tuning;

  /// What the ratio is computed from.
  final RatioBasis ratioBasis;

  /// The built-in roast key shared by every coffee of the set, else null.
  final String? roastKey;

  /// The scale of the newest trial's grinder.
  final GrinderScale? grinder;
}

/// How the time compares with the target band.
enum Speed {
  /// Below the band.
  fast,

  /// Inside the band.
  onTime,

  /// Above the band.
  slow,
}

/// The time band to aim at.
class TimeTarget {
  /// Creates a target.
  const TimeTarget({required this.band, required this.personal});

  /// The band in seconds.
  final IntBand band;

  /// Whether it comes from the user's best cups.
  final bool personal;
}

/// How sure a suggestion is.
enum Confidence {
  /// Barista experience, no study.
  low,

  /// Studies or common practice.
  medium,

  /// Studies and the user's numbers agree.
  high,
}

/// What to change.
enum SuggestionChange {
  /// Finer: a lower dial number, higher on a reversed dial.
  grindFiner,

  /// Coarser: the other way.
  grindCoarser,

  /// Less water (or yield).
  stronger,

  /// More water (or yield).
  weaker,

  /// Hotter water.
  hotter,

  /// Cooler water.
  cooler,

  /// Immersion: steep longer.
  steepLonger,

  /// Immersion: steep shorter.
  steepShorter,

  /// Fewer pours.
  fewerPours,

  /// Pour more evenly and gently.
  pourGently,

  /// Swirl more.
  agitateMore,

  /// Change nothing.
  keep,
}

/// Why, as a code the texts map to words.
enum SuggestionReason {
  /// The cup read as good.
  goodCup,

  /// The temperature is outside the roast's usual band.
  temperature,

  /// Extraction yield below the ideal band.
  extractionLow,

  /// Extraction yield above the ideal band.
  extractionHigh,

  /// Strength outside the target.
  strength,

  /// Bitter, slow, with many pours.
  bitterSlowPours,

  /// Bitter and slow.
  bitterSlow,

  /// Bitter and fast.
  bitterFast,

  /// Bitter, not slow.
  bitterStrength,

  /// Sour but slow.
  sourSlow,

  /// Sour.
  sour,

  /// Watery with a high ratio.
  weakRatio,

  /// Watery with a normal ratio.
  weakNormal,

  /// Flat and fast.
  flatFast,

  /// Flat, not fast.
  flatNotFast,

  /// Nothing tasted, fast.
  timeFast,

  /// Nothing tasted, slow.
  timeSlow,

  /// Nothing to read.
  nothingToRead,

  /// Immersion: sour or weak, steep longer.
  steepLonger,

  /// Immersion: sour or weak with a long steep, grind finer.
  steepFiner,

  /// Immersion: bitter or flat, steep shorter.
  steepShorter,

  /// Immersion: bitter or flat with a short steep, more water.
  steepWeaker,
}

/// One suggestion for the next brew.
class Suggestion {
  /// Creates a suggestion.
  const Suggestion({
    required this.brewId,
    required this.change,
    required this.reason,
    required this.confidence,
    this.from,
    this.to,
    this.clicks,
    this.bigStep = false,
    this.scaleEnd = false,
    this.taste,
    this.timeS,
    this.speed,
    this.target,
    this.ratio,
    this.extraction,
    this.tds,
    this.strengthTarget,
    this.personalStrength = false,
    this.roastBand,
    this.secondsPerClick,
    this.hardWaterMgL,
    this.ratioEdge = false,
  });

  /// The trial it reads (the newest).
  final String brewId;

  /// What to change.
  final SuggestionChange change;

  /// Why.
  final SuggestionReason reason;

  /// How sure.
  final Confidence confidence;

  /// The current value: dial value, water or yield grams, °C, steep seconds
  /// or pours.
  final num? from;

  /// The suggested value, in the unit of [from].
  final num? to;

  /// Grind: dial clicks to turn; null = unknown.
  final int? clicks;

  /// Grind: moved two grind steps.
  final bool bigStep;

  /// Grind: already at the end of the grinder scale.
  final bool scaleEnd;

  /// The taste reading used.
  final CupTaste? taste;

  /// The newest trial's time in seconds.
  final int? timeS;

  /// The time against the band.
  final Speed? speed;

  /// The band used.
  final TimeTarget? target;

  /// The newest trial's ratio, when known.
  final double? ratio;

  /// The newest trial's extraction yield in percent, when known.
  final double? extraction;

  /// The newest trial's TDS in percent.
  final double? tds;

  /// The strength band used by the strength rule.
  final NumBand? strengthTarget;

  /// Whether [strengthTarget] comes from the user's best cups.
  final bool personalStrength;

  /// The roast's temperature band, for the temperature rule.
  final IntBand? roastBand;

  /// Grind: seconds one click changes the time, from the user's brews.
  final double? secondsPerClick;

  /// Water bicarbonate (mg/L) when it is high and the cup read bitter or flat.
  final double? hardWaterMgL;

  /// Ratio: the ratio is at the edge, so the grind changes instead.
  final bool ratioEdge;
}

bool _isLow(int? score) => score != null && score <= lowScore;

/// The taste of [t] in one word (DI10): the quick taste, else the rating
/// (scores and built-in flavour tags), else null.
CupTaste? readTaste(DialInTrial t) {
  if (t.quickTaste != null) return t.quickTaste;
  final overall = t.overall;
  final bitterTag = t.flavorKeys.any(bitterFlavorKeys.contains);
  final sourTag = t.flavorKeys.any(sourFlavorKeys.contains);
  final s = t.scores;
  final sweetLow = _isLow(s[RatingAttribute.sweetness]);
  final acidity = s[RatingAttribute.acidity];
  if (overall != null && overall >= goodScore && !bitterTag) {
    return CupTaste.good;
  }
  if (bitterTag || (_isLow(s[RatingAttribute.aftertaste]) && sweetLow)) {
    return CupTaste.bitter;
  }
  if (sourTag || (acidity != null && acidity >= highScore && sweetLow)) {
    return CupTaste.sour;
  }
  if (_isLow(s[RatingAttribute.body]) && sweetLow) return CupTaste.weak;
  final aroma = s[RatingAttribute.aroma];
  if (acidity != null &&
      aroma != null &&
      acidity <= lowScore + 1 &&
      aroma <= lowScore + 1) {
    return CupTaste.flat;
  }
  if (overall != null && overall >= likedScore) return CupTaste.good;
  return null;
}

({IntBand? time, NumBand? tds}) _personal(
  List<DialInTrial> trials,
  double dose,
) {
  final rated = [
    for (final (i, t) in trials.indexed)
      if (t.overall != null) (i: i, t: t),
  ];
  if (rated.length < favouritesNeed) return (time: null, tds: null);
  // Best first; among equals the newest.
  rated.sort((a, b) {
    final c = b.t.overall!.compareTo(a.t.overall!);
    return c != 0 ? c : b.i.compareTo(a.i);
  });
  final count = math.max(2, (rated.length / 4).ceil());
  final best = [
    for (final r in rated.take(count))
      if (r.t.overall! >= favouriteMin) r.t,
  ];
  double mean(Iterable<num> v) => v.fold<double>(0, (a, b) => a + b) / v.length;
  final times = [
    for (final t in best)
      if ((t.doseG - dose).abs() <= personalDoseSlackG && t.timeS != null)
        t.timeS!,
  ];
  final tdsList = [
    for (final t in best)
      if (t.tdsPercent != null) t.tdsPercent!,
  ];
  IntBand? time;
  if (times.length >= 2) {
    final m = mean(times);
    time = (
      min: (m - personalTimeSlackS).round(),
      max: (m + personalTimeSlackS).round(),
    );
  }
  NumBand? tds;
  if (tdsList.length >= 2) {
    final m = mean(tdsList);
    tds = (min: m - personalTdsSlack, max: m + personalTdsSlack);
  }
  return (time: time, tds: tds);
}

/// The time band to aim at for the newest trial's dose; null without trials.
///
/// Flow-through: the user's best cups when there are enough, else the
/// method's band shifted by the dose. Immersion: the method's steep band.
TimeTarget? timeTarget(List<DialInTrial> trials, DialInContext ctx) {
  if (trials.isEmpty) return null;
  final tuning = ctx.tuning;
  if (ctx.style == BrewStyle.immersion) {
    return TimeTarget(band: tuning.timeS, personal: false);
  }
  final dose = trials.last.doseG;
  if (_personal(trials, dose).time case final band?) {
    return TimeTarget(band: band, personal: true);
  }
  final shift =
      (dose - tuning.refDoseG).clamp(-maxDoseShiftG, maxDoseShiftG) *
      tuning.secondsPerGram;
  return TimeTarget(
    band: (
      min: (tuning.timeS.min + shift).round(),
      max: (tuning.timeS.max + shift).round(),
    ),
    personal: false,
  );
}

Speed _speedOf(int time, IntBand band) => time < band.min
    ? Speed.fast
    : time > band.max
    ? Speed.slow
    : Speed.onTime;

double? _amountOf(DialInTrial t, RatioBasis basis) =>
    basis.field == BrewField.water ? t.waterG : t.beverageG;

/// The suggestion for the brew after the newest of [trials] (oldest first);
/// null when there are none.
Suggestion? suggestNext(List<DialInTrial> trials, DialInContext ctx) {
  if (trials.isEmpty) return null;
  final t = trials.last;
  final tuning = ctx.tuning;
  final taste = readTaste(t);
  final target = timeTarget(trials, ctx)!;
  final time = t.timeS;
  final speed = time == null ? null : _speedOf(time, target.band);
  final amount = _amountOf(t, ctx.ratioBasis);
  final ratio = amount == null ? null : amount / t.doseG;
  final ey = extractionYield(
    tds: t.tdsPercent,
    beverage: t.beverageG,
    dose: t.doseG,
  );
  final bicarbonate = t.bicarbonateMgL;
  final hard =
      bicarbonate != null &&
          bicarbonate > hardWaterBicarbonate &&
          (taste == CupTaste.bitter || taste == CupTaste.flat)
      ? bicarbonate
      : null;

  Suggestion make(
    SuggestionChange change,
    SuggestionReason reason,
    Confidence confidence, {
    num? from,
    num? to,
    int? clicks,
    bool bigStep = false,
    bool scaleEnd = false,
    NumBand? strengthTarget,
    bool personalStrength = false,
    IntBand? roastBand,
    double? secondsPerClick,
    bool ratioEdge = false,
  }) => Suggestion(
    brewId: t.brewId,
    change: change,
    reason: reason,
    confidence: confidence,
    from: from,
    to: to,
    clicks: clicks,
    bigStep: bigStep,
    scaleEnd: scaleEnd,
    taste: taste,
    timeS: time,
    speed: speed,
    target: target,
    ratio: ratio,
    extraction: ey,
    tds: t.tdsPercent,
    strengthTarget: strengthTarget,
    personalStrength: personalStrength,
    roastBand: roastBand,
    secondsPerClick: secondsPerClick,
    hardWaterMgL: hard,
    ratioEdge: ratioEdge,
  );

  // DI13: seconds per dial unit from the user's own brews, least squares.
  double? slope(GrinderScale scale) {
    final id = t.grinderId;
    if (id == null) return null;
    final pts = [
      for (final p in trials)
        if (p.grinderId == id &&
            (p.doseG - t.doseG).abs() <= slopeDoseSlackG &&
            p.grind != null &&
            p.timeS != null)
          (x: p.grind!, y: p.timeS!.toDouble()),
    ];
    if (pts.length < slopeMinPoints) return null;
    final xs = pts.map((p) => p.x);
    final spread = xs.reduce(math.max) - xs.reduce(math.min);
    if (spread / scale.tasteStep < slopeMinSpreadSteps - 1e-9) return null;
    final mx = xs.reduce((a, b) => a + b) / pts.length;
    final my = pts.map((p) => p.y).reduce((a, b) => a + b) / pts.length;
    var sxy = 0.0, sxx = 0.0;
    for (final p in pts) {
      sxy += (p.x - mx) * (p.y - my);
      sxx += (p.x - mx) * (p.x - mx);
    }
    if (sxx == 0) return null;
    final s = sxy / sxx;
    return s.abs() * scale.tasteStep >= slopeMinSecondsPerStep ? s : null;
  }

  Suggestion grind(
    bool finer,
    SuggestionReason reason,
    Confidence confidence, {
    bool ratioEdge = false,
    NumBand? strengthTarget,
    bool personalStrength = false,
    bool useSlope = true,
  }) {
    final change = finer
        ? SuggestionChange.grindFiner
        : SuggestionChange.grindCoarser;
    final scale = ctx.grinder;
    final from = t.grind;
    if (scale == null || from == null) {
      return make(
        change,
        reason,
        confidence,
        // The size of the move is known without the current dial value.
        clicks: scale == null ? null : (scale.tasteStep / scale.step).round(),
        ratioEdge: ratioEdge,
        strengthTarget: strengthTarget,
        personalStrength: personalStrength,
      );
    }
    final step = scale.tasteStep;
    // The dial number goes down to grind finer, up on a reversed dial.
    final down = finer != scale.reversed;
    var k = 1;
    double? perStep;
    final s = useSlope && ctx.style == BrewStyle.percolation && time != null
        ? slope(scale)
        : null;
    if (s != null) {
      final mid = (target.band.min + target.band.max) / 2;
      final need = (mid - time!) / s;
      if (need != 0 && (need < 0) == down) {
        k = (need.abs() / step).round().clamp(1, maxGrindSteps);
        perStep = s.abs() * scale.step;
      }
    }
    final raw = down ? from - k * step : from + k * step;
    final double to;
    if (down) {
      to = raw < scale.min ? math.min(from, scale.min) : raw;
    } else {
      to = raw > scale.max ? math.max(from, scale.max) : raw;
    }
    final rounded = _round2(to);
    final end = rounded == from;
    return make(
      change,
      reason,
      end ? Confidence.low : confidence,
      from: from,
      to: rounded,
      clicks: ((rounded - from).abs() / scale.step).round(),
      bigStep: k == 2,
      scaleEnd: end,
      secondsPerClick: perStep,
      ratioEdge: ratioEdge,
      strengthTarget: strengthTarget,
      personalStrength: personalStrength,
    );
  }

  // DI15, section 3.8: more or less water, guarded by the usual ratio.
  Suggestion ratioChange(
    bool stronger,
    SuggestionReason reason,
    Confidence confidence, {
    NumBand? strengthTarget,
    bool personalStrength = false,
  }) {
    final cur = amount;
    final r = ratio;
    if (cur == null || r == null) {
      return grind(
        stronger,
        reason,
        Confidence.low,
        strengthTarget: strengthTarget,
        personalStrength: personalStrength,
      );
    }
    final allowed = stronger
        ? r > tuning.ratio.min
        : r < tuning.ratio.max + ratioStep;
    final goal = stronger
        ? math.max(tuning.ratio.min, r - ratioStep)
        : math.min(tuning.ratio.max + ratioStep, r + ratioStep);
    final to = (t.doseG * goal).round();
    if (!allowed || to == cur.round()) {
      return grind(
        stronger,
        reason,
        confidence,
        ratioEdge: true,
        strengthTarget: strengthTarget,
        personalStrength: personalStrength,
      );
    }
    return make(
      stronger ? SuggestionChange.stronger : SuggestionChange.weaker,
      reason,
      confidence,
      from: cur,
      to: to,
      strengthTarget: strengthTarget,
      personalStrength: personalStrength,
    );
  }

  // 1. A cup read as good is never changed (DI8).
  if (taste == CupTaste.good) {
    return make(
      SuggestionChange.keep,
      SuggestionReason.goodCup,
      Confidence.medium,
    );
  }

  // 2. Temperature by roast.
  final roastBand = ctx.roastKey == null ? null : roastTempC[ctx.roastKey];
  final temp = t.tempC;
  if (roastBand != null && temp != null) {
    if (temp < roastBand.min - roastTempSlackBelow) {
      return make(
        SuggestionChange.hotter,
        SuggestionReason.temperature,
        Confidence.low,
        from: temp,
        to: roastBand.min + 2,
        roastBand: roastBand,
      );
    }
    if (temp > roastBand.max + roastTempSlackAbove) {
      return make(
        SuggestionChange.cooler,
        SuggestionReason.temperature,
        Confidence.low,
        from: temp,
        to: roastBand.max - 1,
        roastBand: roastBand,
      );
    }
  }

  // 3. Refractometer: extraction first, then strength.
  final tds = t.tdsPercent;
  if (tds != null && ey != null) {
    if (ey < idealExtraction.min) {
      return grind(true, SuggestionReason.extractionLow, Confidence.high);
    }
    if (ey > idealExtraction.max) {
      return grind(false, SuggestionReason.extractionHigh, Confidence.high);
    }
    final personal = _personal(trials, t.doseG).tds;
    final band = personal ?? strengthTds;
    if (tds < band.min || tds > band.max) {
      return ratioChange(
        tds < band.min,
        SuggestionReason.strength,
        Confidence.high,
        strengthTarget: band,
        personalStrength: personal != null,
      );
    }
  }

  // 4a. Immersion: the steep time is a lever (section 3.7).
  if (ctx.style == BrewStyle.immersion) {
    final step = tuning.steepStepS;
    switch (taste) {
      case CupTaste.sour || CupTaste.weak:
        if (time != null && time < tuning.timeS.max) {
          return make(
            SuggestionChange.steepLonger,
            SuggestionReason.steepLonger,
            Confidence.medium,
            from: time,
            to: math.min(tuning.timeS.max, time + step),
          );
        }
        return grind(
          true,
          SuggestionReason.steepFiner,
          Confidence.medium,
          useSlope: false,
        );
      case CupTaste.bitter || CupTaste.flat:
        if (time != null && time > tuning.timeS.min) {
          return make(
            SuggestionChange.steepShorter,
            SuggestionReason.steepShorter,
            Confidence.medium,
            from: time,
            to: math.max(tuning.timeS.min, time - step),
          );
        }
        return ratioChange(
          false,
          SuggestionReason.steepWeaker,
          Confidence.medium,
        );
      case CupTaste.good || null:
        return make(
          SuggestionChange.keep,
          SuggestionReason.nothingToRead,
          Confidence.low,
        );
    }
  }

  // 4b. Flow-through: the time is a result, read with the taste (3.6).
  switch (taste) {
    case CupTaste.sour:
      return switch (speed) {
        Speed.slow => make(
          SuggestionChange.agitateMore,
          SuggestionReason.sourSlow,
          Confidence.low,
        ),
        Speed.fast => grind(true, SuggestionReason.sour, Confidence.high),
        _ => grind(true, SuggestionReason.sour, Confidence.medium),
      };
    case CupTaste.bitter:
      switch (speed) {
        case Speed.fast:
          return make(
            SuggestionChange.pourGently,
            SuggestionReason.bitterFast,
            Confidence.low,
          );
        case Speed.slow:
          final maxPours = tuning.pours?.max;
          final pours = t.pours;
          if (maxPours != null && pours != null && pours > maxPours) {
            return make(
              SuggestionChange.fewerPours,
              SuggestionReason.bitterSlowPours,
              Confidence.low,
              from: pours,
              to: maxPours,
            );
          }
          return grind(false, SuggestionReason.bitterSlow, Confidence.medium);
        case Speed.onTime || null:
          return ratioChange(
            false,
            SuggestionReason.bitterStrength,
            Confidence.medium,
          );
      }
    case CupTaste.weak:
      if (ratio != null && ratio > tuning.ratio.max) {
        return ratioChange(true, SuggestionReason.weakRatio, Confidence.medium);
      }
      return grind(true, SuggestionReason.weakNormal, Confidence.medium);
    case CupTaste.flat:
      return speed == Speed.fast
          ? grind(true, SuggestionReason.flatFast, Confidence.low)
          : grind(false, SuggestionReason.flatNotFast, Confidence.low);
    case CupTaste.good || null:
      return switch (speed) {
        Speed.fast => grind(
          true,
          SuggestionReason.timeFast,
          Confidence.low,
          useSlope: false,
        ),
        Speed.slow => grind(
          false,
          SuggestionReason.timeSlow,
          Confidence.low,
          useSlope: false,
        ),
        _ => make(
          SuggestionChange.keep,
          SuggestionReason.nothingToRead,
          Confidence.low,
        ),
      };
  }
}

BrewValues _valuesWith(
  BrewValues v, {
  double? waterGrams,
  double? beverageGrams,
  int? waterTempC,
  String? grindSetting,
  double? grindClicks,
}) => BrewValues(
  doseGrams: v.doseGrams,
  waterGrams: waterGrams ?? v.waterGrams,
  beverageGrams: beverageGrams ?? v.beverageGrams,
  waterTempC: waterTempC ?? v.waterTempC,
  grinderId: v.grinderId,
  grindSetting: grindSetting ?? v.grindSetting,
  grindClicks: grindClicks ?? v.grindClicks,
  grindRpm: v.grindRpm,
);

/// [v] with the suggestion's value applied (DI24): the grind, the water or
/// yield grams of [basis], or the temperature. Every other change, and a grind
/// without a value, leaves [v] unchanged.
BrewValues applySuggestion(BrewValues v, Suggestion s, RatioBasis basis) {
  final to = s.to;
  if (to == null) return v;
  switch (s.change) {
    case SuggestionChange.grindFiner || SuggestionChange.grindCoarser:
      final text = v.grindSetting;
      final parsed = text == null ? null : parseDecimal(text);
      final clicks = v.grindClicks;
      // The text follows when it is the value the engine read (it is the dial
      // value, or equals the clicks it was read next to), so both agree.
      final textFollows =
          parsed != null && (clicks == null || parsed == s.from);
      String? out;
      if (textFollows) {
        final plain = _round2(to.toDouble());
        out = plain == plain.roundToDouble()
            ? plain.round().toString()
            : plain.toString();
        if (text!.contains(',')) out = out.replaceFirst('.', ',');
      }
      if (clicks == null && out == null) return v;
      return _valuesWith(
        v,
        grindClicks: clicks == null ? null : to.toDouble(),
        grindSetting: out,
      );
    case SuggestionChange.stronger || SuggestionChange.weaker:
      final grams = to.toDouble();
      return basis.field == BrewField.water
          ? _valuesWith(v, waterGrams: grams)
          : _valuesWith(v, beverageGrams: grams);
    case SuggestionChange.hotter || SuggestionChange.cooler:
      return _valuesWith(v, waterTempC: to.round());
    case SuggestionChange.steepLonger ||
        SuggestionChange.steepShorter ||
        SuggestionChange.fewerPours ||
        SuggestionChange.pourGently ||
        SuggestionChange.agitateMore ||
        SuggestionChange.keep:
      return v;
  }
}
