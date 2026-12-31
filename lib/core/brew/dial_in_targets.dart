import 'dart:math' as math;

import '../equipment/brew_field.dart';
import '../equipment/brew_style.dart';
import 'dial_in_config.dart';
import 'dial_in_trial.dart';
import 'suggestion.dart';

// The bands the dial-in rules aim at (ADR-0061).

/// The time and strength bands of the user's best cups; null where there are
/// too few. Only cups at about [dose] grams count for the time.
({IntBand? time, NumBand? tds}) personalBands(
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
  if (personalBands(trials, dose).time case final band?) {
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

/// How [time] compares with [band].
Speed speedOf(int time, IntBand band) => time < band.min
    ? Speed.fast
    : time > band.max
    ? Speed.slow
    : Speed.onTime;

/// The grams the ratio of [t] is computed from.
double? amountOf(DialInTrial t, RatioBasis basis) =>
    basis.field == BrewField.water ? t.waterG : t.beverageG;
