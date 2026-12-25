import '../equipment/brew_style.dart';
import '../equipment/built_in_method.dart';

/// Every number of the dial-in rules is data, in this file (ADR-0061). The
/// rules in `dial_in.dart` never name a method, a grinder or a roast.

/// A whole-number range, both ends included.
typedef IntBand = ({int min, int max});

/// A decimal range, both ends included.
typedef NumBand = ({double min, double max});

/// The usual numbers of a method (or of a method family).
class MethodTuning {
  /// Creates a tuning.
  const MethodTuning({
    required this.refDoseG,
    required this.timeS,
    this.secondsPerGram = 0,
    required this.ratio,
    this.pours,
    this.steepStepS = 30,
  });

  /// The dose the time band is for, in grams.
  final double refDoseG;

  /// Flow-through: the total time. Immersion: the steep time. Seconds.
  final IntBand timeS;

  /// Flow-through: how much the band shifts per gram above or below
  /// [refDoseG].
  final double secondsPerGram;

  /// The usual water (or yield) per gram of coffee.
  final NumBand ratio;

  /// The usual number of pours; null = the method has no pour rule.
  final IntBand? pours;

  /// Immersion: one steep-time change, in seconds.
  final int steepStepS;
}

/// The general numbers of each family (every method without its own entry).
const Map<BrewStyle, MethodTuning> styleTuning = {
  BrewStyle.percolation: MethodTuning(
    refDoseG: 15,
    timeS: (min: 150, max: 210),
    secondsPerGram: 6,
    ratio: (min: 15, max: 17),
    pours: (min: 2, max: 5),
  ),
  BrewStyle.immersion: MethodTuning(
    refDoseG: 18,
    timeS: (min: 120, max: 240),
    ratio: (min: 15, max: 17),
  ),
};

/// The numbers of built-in methods. V60 repeats its family's default on
/// purpose: tuning the family later must not move it.
const Map<BuiltInMethod, MethodTuning> builtInTuning = {
  BuiltInMethod.v60: MethodTuning(
    refDoseG: 15,
    timeS: (min: 150, max: 210),
    secondsPerGram: 6,
    ratio: (min: 15, max: 17),
    pours: (min: 2, max: 5),
  ),
  BuiltInMethod.chemex: MethodTuning(
    refDoseG: 30,
    timeS: (min: 240, max: 330),
    secondsPerGram: 4,
    ratio: (min: 15, max: 17),
    pours: (min: 3, max: 6),
  ),
  BuiltInMethod.aeropress: MethodTuning(
    refDoseG: 15,
    timeS: (min: 60, max: 180),
    ratio: (min: 12, max: 17),
  ),
  BuiltInMethod.frenchPress: MethodTuning(
    refDoseG: 30,
    timeS: (min: 240, max: 540),
    ratio: (min: 14, max: 17),
  ),
};

/// The tuning of the built-in method [key] (a `BuiltInMethod` name), else the
/// family default of [style].
MethodTuning tuningForKey(String? key, BrewStyle style) {
  final builtIn = BuiltInMethod.values.asNameMap()[key];
  return builtInTuning[builtIn] ?? styleTuning[style]!;
}

/// The time band shifts at most this many grams times `secondsPerGram`.
const double maxDoseShiftG = 10;

/// Usual water temperature (°C) per built-in roast level key.
const Map<String, IntBand> roastTempC = {
  'light': (min: 92, max: 99),
  'mediumLight': (min: 90, max: 97),
  'medium': (min: 89, max: 95),
  'mediumDark': (min: 86, max: 92),
  'dark': (min: 83, max: 90),
};

/// Degrees below the band's minimum tolerated before the rule fires.
const int roastTempSlackBelow = 2;

/// Degrees above the band's maximum tolerated before the rule fires.
const int roastTempSlackAbove = 1;

/// The generic strength target (TDS in percent).
const NumBand strengthTds = (min: 1.15, max: 1.45);

/// A score at or below this is low (1-10).
const int lowScore = 3;

/// A score at or above this is high (1-10).
const int highScore = 7;

/// An overall score at or above this reads as a good cup.
const int goodScore = 8;

/// An overall score at or above this reads as liked.
const int likedScore = 7;

/// A cup scored at least this is a favourite for the personal targets.
const int favouriteMin = 7;

/// Rated trials needed before the personal targets apply.
const int favouritesNeed = 4;

/// Personal time band: the mean of the best cups, plus or minus this.
const int personalTimeSlackS = 15;

/// Personal strength band: the mean TDS of the best cups, plus or minus this.
const double personalTdsSlack = 0.08;

/// Personal time target: best cups within this many grams of the dose.
const double personalDoseSlackG = 2;

/// Slope: trials within this many grams of the newest dose count.
const double slopeDoseSlackG = 1;

/// Slope: trials needed.
const int slopeMinPoints = 4;

/// Slope: the trials must span at least this many grind steps.
const int slopeMinSpreadSteps = 2;

/// Slope: one grind step must change the time by at least this many seconds.
const int slopeMinSecondsPerStep = 5;

/// A grind change never moves more than this many grind steps.
const int maxGrindSteps = 2;

/// A scale with at least this many positions moves two clicks per step.
const int coarseScalePositions = 30;

/// Burr travel worth tasting, in microns, for grinders whose click size is
/// known (ADR-0063); a tuning start, not a measured threshold.
const double tasteTravelMicrons = 45;

/// One ratio change, in water (or yield) grams per gram of coffee.
const double ratioStep = 1;

/// Water bicarbonate above this (mg/L) earns the hard-water note.
const double hardWaterBicarbonate = 100;

/// Built-in flavour keys that read as sour.
const Set<String> sourFlavorKeys = {
  'sour',
  'sourFermented',
  'underRipe',
  'greenVegetative',
  'raw',
  'peapod',
};

/// Built-in flavour keys that read as bitter.
const Set<String> bitterFlavorKeys = {
  'bitter',
  'ashy',
  'acrid',
  'burnt',
  'rubber',
  'chemical',
  'medicinal',
};

/// The studies listed in the help sheet: author, year and journal only.
const List<String> dialInStudies = [
  'Batali, Ristenpart, Guinard 2020 · Scientific Reports',
  'Guinard, Frost, Batali et al. 2023 · Journal of Food Science',
  'Liang, Chan, Ristenpart 2021 · Scientific Reports',
  'Batali et al. 2022 · Foods',
  'Lee et al. 2023 · Physics of Fluids',
  'Moroney et al. 2019 · PLOS ONE',
  'Santanatoglia et al. 2023 · Journal of Food Composition and Analysis',
  'Cameron, Hendon et al. 2020 · Matter',
  'Rune et al. 2026 · Journal of Food Science',
];
