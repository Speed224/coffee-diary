import 'dart:math' as math;

import '../db/app_database.dart';
import '../equipment/brew_field.dart';
import '../equipment/brew_style.dart';
import '../equipment/grind_scale.dart';
import '../rating/rating.dart';
import '../rating/ratings_repository.dart';
import '../utils/numbers.dart';
import 'brew_entry.dart';
import 'cup_taste.dart';
import 'dial_in_config.dart';

// What the dial-in rules read (ADR-0061): the brews, the grinder, the method.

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
      return roundDial(step * math.max(1, clicks));
    }
    final positions = ((max - min) / step).round() + 1;
    return roundDial(positions >= coarseScalePositions ? step * 2 : step);
  }
}

/// [v] to the two decimals a dial value is shown with.
double roundDial(double v) => (v * 100).round() / 100;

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
