import '../db/app_database.dart';

/// Click steps offered by the grinder form, largest first.
const List<double> clickSteps = [1, 0.5, 0.25, 0.1];

/// RPM slider step.
const int rpmStep = 10;

/// Lowest stored click value and click scale limit.
const double minClicks = 0;

/// Highest stored click value and click scale limit.
const double maxClicks = 999;

/// Lowest stored RPM value and RPM scale limit.
const int minRpm = 10;

/// Highest stored RPM value and RPM scale limit.
const int maxRpm = 5000;

/// Most steps a click scale can have.
const int maxClickSteps = 2000;

/// [v] to the two decimals a dial value is kept with.
double roundDial(double v) => (v * 100).round() / 100;

/// Positions min, min + step, …, max of a grinder adjustment (ADR-0035).
class GrindScale {
  /// Creates a scale.
  const GrindScale({required this.min, required this.max, required this.step});

  /// First position.
  final double min;

  /// Last position.
  final double max;

  /// Distance between positions.
  final double step;

  /// Number of steps from [min] to [max].
  int get steps => ((max - min) / step).round();

  /// [value] snapped to the nearest position, clamped to the scale
  /// (2 decimals).
  double snap(double value) {
    final index = ((value - min) / step).round().clamp(0, steps);
    return roundDial(min + index * step);
  }

  /// This scale widened to contain [value] (stored data outside the range);
  /// same step, anchored at [min] and extended by whole steps. Returns this scale for null or a value inside.
  GrindScale including(double? value) {
    if (value == null || (value >= min && value <= max)) return this;
    final down = value < min ? ((min - value) / step).ceil() : 0;
    final up = value > max ? ((value - max) / step).ceil() : 0;
    final lo = roundDial(min - down * step);
    final hi = roundDial(max + up * step);
    return GrindScale(min: lo, max: hi, step: step);
  }
}

bool _hasAtMostTwoDecimals(double v) {
  final scaled = v * 100;
  return (scaled - scaled.round()).abs() <= 1e-6;
}

/// The one rule for a grinder's scales (repository, import check, form).
///
/// Throws [ArgumentError] (partial set, step not in [clickSteps], too many
/// decimals, not whole steps, RPM not a multiple of [rpmStep], more than
/// [maxClickSteps] steps) or [RangeError] (out of limits, max <= min).
void checkGrinderScales({
  double? clickMin,
  double? clickMax,
  double? clickStep,
  int? rpmMin,
  int? rpmMax,
}) {
  final clicks = [clickMin, clickMax, clickStep];
  if (clicks.any((v) => v != null)) {
    if (clicks.any((v) => v == null)) {
      throw ArgumentError('click min, max and step are all or none');
    }
    final min = clickMin!, max = clickMax!, step = clickStep!;
    for (final (name, v) in [('clickMin', min), ('clickMax', max)]) {
      if (!v.isFinite) throw ArgumentError.value(v, name, 'not finite');
      if (v < minClicks || v > maxClicks) {
        throw RangeError.value(v, name, 'out of $minClicks-$maxClicks');
      }
      if (!_hasAtMostTwoDecimals(v)) {
        throw ArgumentError.value(v, name, 'more than 2 decimals');
      }
    }
    if (!clickSteps.contains(step)) {
      throw ArgumentError.value(step, 'clickStep', 'not an allowed step');
    }
    if (max <= min) throw RangeError.value(max, 'clickMax', 'not above min');
    final steps = (max - min) / step;
    if ((steps - steps.round()).abs() > 1e-6) {
      throw ArgumentError.value(
        step,
        'clickStep',
        'not a whole number of steps',
      );
    }
    if (steps.round() > maxClickSteps) {
      throw ArgumentError.value(steps.round(), 'steps', 'too many steps');
    }
  }
  if (rpmMin != null || rpmMax != null) {
    if (rpmMin == null || rpmMax == null) {
      throw ArgumentError('rpm min and max are both or none');
    }
    for (final (name, v) in [('rpmMin', rpmMin), ('rpmMax', rpmMax)]) {
      if (v < minRpm || v > maxRpm) {
        throw RangeError.value(v, name, 'out of $minRpm-$maxRpm');
      }
      if (v % rpmStep != 0) {
        throw ArgumentError.value(v, name, 'not a multiple of $rpmStep');
      }
    }
    if (rpmMax <= rpmMin) {
      throw RangeError.value(rpmMax, 'rpmMax', 'not above min');
    }
  }
}

/// Smallest and largest burr travel of one click, in microns.
const double _minClickMicrons = 1, _maxClickMicrons = 200;

/// The one rule for the click calibration of a grinder (import and sync,
/// ADR-0063); null values always pass.
///
/// Throws [ArgumentError] or [RangeError] (out of limits, no click step, a
/// notation that does not fit the step).
void checkGrinderCalibration({
  double? clickStep,
  double? clickMicrons,
  int? clicksPerNumber,
  int? clicksPerTurn,
}) {
  if (clickMicrons == null &&
      clicksPerNumber == null &&
      clicksPerTurn == null) {
    return;
  }
  if (clickStep == null) {
    throw ArgumentError('click calibration needs a click step');
  }
  if (clickMicrons != null &&
      !(clickMicrons >= _minClickMicrons && clickMicrons <= _maxClickMicrons)) {
    throw RangeError.value(clickMicrons, 'clickMicrons', 'out of 1-200');
  }
  if (clicksPerNumber != null) {
    if (clicksPerNumber < 2 || clicksPerNumber > 10) {
      throw RangeError.range(clicksPerNumber, 2, 10, 'clicksPerNumber');
    }
    if (clickStep != 1) {
      throw ArgumentError.value(clickStep, 'clickStep', 'dial needs step 1');
    }
  }
  if (clicksPerTurn != null) {
    if (clicksPerNumber == null) {
      throw ArgumentError('clicks per turn needs clicks per number');
    }
    if (clicksPerTurn % clicksPerNumber != 0 ||
        clicksPerTurn < 2 * clicksPerNumber ||
        clicksPerTurn > maxClicks) {
      throw ArgumentError.value(
        clicksPerTurn,
        'clicksPerTurn',
        'not whole numbers per turn',
      );
    }
  }
}

/// How the numbers printed on a dial count clicks.
typedef DialNotation = ({int clicksPerNumber, int? clicksPerTurn});

/// What the dial shows at [clicks] (`0.6.0` with turns, `6.5` without);
/// null without clicks or notation, or between two clicks. Built from whole
/// numbers with dots in every language, never through a number format.
String? dialText(num? clicks, DialNotation? notation) {
  if (clicks == null || notation == null || clicks != clicks.roundToDouble()) {
    return null;
  }
  final n = clicks.round();
  final perNumber = notation.clicksPerNumber;
  final perTurn = notation.clicksPerTurn;
  if (perTurn == null) return '${n ~/ perNumber}.${n % perNumber}';
  return '${n ~/ perTurn}.${(n % perTurn) ~/ perNumber}.${n % perNumber}';
}

/// The scales of a stored grinder.
extension GrinderScales on Grinder {
  /// The dial notation, or null when the grinder has none.
  DialNotation? get dialNotation {
    final perNumber = clicksPerNumber;
    if (perNumber == null) return null;
    return (clicksPerNumber: perNumber, clicksPerTurn: clicksPerTurn);
  }

  /// The click scale, or null when the grinder has none.
  GrindScale? get clickScale {
    final min = clickMin, max = clickMax, step = clickStep;
    if (min == null || max == null || step == null) return null;
    return GrindScale(min: min, max: max, step: step);
  }

  /// The RPM scale (step [rpmStep]), or null.
  GrindScale? get rpmScale {
    final min = rpmMin, max = rpmMax;
    if (min == null || max == null) return null;
    return GrindScale(
      min: min.toDouble(),
      max: max.toDouble(),
      step: rpmStep.toDouble(),
    );
  }
}
