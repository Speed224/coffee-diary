import 'dart:math' as math;

import '../equipment/brew_style.dart';
import 'cup_taste.dart';
import 'dial_in_config.dart';
import 'dial_in_reading.dart';
import 'dial_in_targets.dart';
import 'dial_in_trial.dart';
import 'extraction.dart';
import 'suggestion.dart';

export 'dial_in_config.dart';
export 'dial_in_targets.dart' show timeTarget;
export 'dial_in_trial.dart' hide roundDial;
export 'suggestion.dart';

/// The dial-in rules (ADR-0061): from the brews of one coffee (or blend) on
/// one method, ONE change for the next brew with its reason and confidence.
/// Pure Dart; every number is in `dial_in_config.dart`, texts are built
/// elsewhere. Derived on every build, never stored.

/// A rule: its suggestion, or null to leave the cup to the next rule.
typedef _Rule = Suggestion? Function(DialInReading r);

/// The rules in order of precedence; the first answer wins. [_byTaste] always
/// answers.
const List<_Rule> _rules = [
  _goodCup,
  _temperature,
  _extraction,
  _strength,
  _byTaste,
];

/// The suggestion for the brew after the newest of [trials] (oldest first);
/// null when there are none.
Suggestion? suggestNext(List<DialInTrial> trials, DialInContext ctx) {
  if (trials.isEmpty) return null;
  final reading = DialInReading(trials, ctx);
  for (final rule in _rules) {
    if (rule(reading) case final suggestion?) return suggestion;
  }
  return null;
}

/// 1. A cup read as good is never changed (DI8).
Suggestion? _goodCup(DialInReading r) => r.taste == CupTaste.good
    ? r.suggest(
        SuggestionChange.keep,
        SuggestionReason.goodCup,
        Confidence.medium,
      )
    : null;

/// 2. Temperature by roast.
Suggestion? _temperature(DialInReading r) {
  final band = roastTempC[r.ctx.roastKey];
  final temp = r.trial.tempC;
  if (band == null || temp == null) return null;
  final cold = temp < band.min - roastTempSlackBelow;
  if (!cold && temp <= band.max + roastTempSlackAbove) return null;
  return r.suggest(
    cold ? SuggestionChange.hotter : SuggestionChange.cooler,
    SuggestionReason.temperature,
    Confidence.low,
    from: temp,
    to: cold ? band.min + 2 : band.max - 1,
    roastBand: band,
  );
}

/// 3a. Refractometer: extraction first.
Suggestion? _extraction(DialInReading r) {
  final ey = r.extraction;
  if (ey == null) return null;
  if (ey < idealExtraction.min) {
    return r.grind(
      finer: true,
      SuggestionReason.extractionLow,
      Confidence.high,
    );
  }
  if (ey > idealExtraction.max) {
    return r.grind(
      finer: false,
      SuggestionReason.extractionHigh,
      Confidence.high,
    );
  }
  return null;
}

/// 3b. Refractometer: then strength, against the user's best cups if known.
Suggestion? _strength(DialInReading r) {
  final tds = r.trial.tdsPercent;
  if (tds == null || r.extraction == null) return null;
  final personal = personalBands(r.trials, r.trial.doseG).tds;
  final band = personal ?? strengthTds;
  if (tds >= band.min && tds <= band.max) return null;
  return r.ratioChange(
    stronger: tds < band.min,
    SuggestionReason.strength,
    Confidence.high,
    strength: (band: band, personal: personal != null),
  );
}

/// 4. The taste, read by the method's family.
Suggestion _byTaste(DialInReading r) => switch (r.ctx.style) {
  BrewStyle.immersion => _immersion(r),
  BrewStyle.percolation => _percolation(r),
};

/// 4a. Immersion: the steep time is a lever (section 3.7).
Suggestion _immersion(DialInReading r) {
  final steep = r.ctx.tuning.timeS;
  final step = r.ctx.tuning.steepStepS;
  final time = r.trial.timeS;
  switch (r.taste) {
    case CupTaste.sour || CupTaste.weak:
      if (time == null || time >= steep.max) {
        return r.grind(
          finer: true,
          SuggestionReason.steepFiner,
          Confidence.medium,
          useSlope: false,
        );
      }
      return r.suggest(
        SuggestionChange.steepLonger,
        SuggestionReason.steepLonger,
        Confidence.medium,
        from: time,
        to: math.min(steep.max, time + step),
      );
    case CupTaste.bitter || CupTaste.flat:
      if (time == null || time <= steep.min) {
        return r.ratioChange(
          stronger: false,
          SuggestionReason.steepWeaker,
          Confidence.medium,
        );
      }
      return r.suggest(
        SuggestionChange.steepShorter,
        SuggestionReason.steepShorter,
        Confidence.medium,
        from: time,
        to: math.max(steep.min, time - step),
      );
    case CupTaste.good || null:
      return _nothingToRead(r);
  }
}

/// 4b. Flow-through: the time is a result, read with the taste (3.6).
Suggestion _percolation(DialInReading r) => switch (r.taste) {
  CupTaste.sour => _sour(r),
  CupTaste.bitter => _bitter(r),
  CupTaste.weak => _weak(r),
  CupTaste.flat => _flat(r),
  CupTaste.good || null => _timeOnly(r),
};

Suggestion _sour(DialInReading r) => r.speed == Speed.slow
    ? r.suggest(
        SuggestionChange.agitateMore,
        SuggestionReason.sourSlow,
        Confidence.low,
      )
    : r.grind(
        finer: true,
        SuggestionReason.sour,
        r.speed == Speed.fast ? Confidence.high : Confidence.medium,
      );

Suggestion _bitter(DialInReading r) {
  switch (r.speed) {
    case Speed.fast:
      return r.suggest(
        SuggestionChange.pourGently,
        SuggestionReason.bitterFast,
        Confidence.low,
      );
    case Speed.slow:
      final maxPours = r.ctx.tuning.pours?.max;
      final pours = r.trial.pours;
      if (maxPours != null && pours != null && pours > maxPours) {
        return r.suggest(
          SuggestionChange.fewerPours,
          SuggestionReason.bitterSlowPours,
          Confidence.low,
          from: pours,
          to: maxPours,
        );
      }
      return r.grind(
        finer: false,
        SuggestionReason.bitterSlow,
        Confidence.medium,
      );
    case Speed.onTime || null:
      return r.ratioChange(
        stronger: false,
        SuggestionReason.bitterStrength,
        Confidence.medium,
      );
  }
}

Suggestion _weak(DialInReading r) {
  final ratio = r.ratio;
  return ratio != null && ratio > r.ctx.tuning.ratio.max
      ? r.ratioChange(
          stronger: true,
          SuggestionReason.weakRatio,
          Confidence.medium,
        )
      : r.grind(finer: true, SuggestionReason.weakNormal, Confidence.medium);
}

Suggestion _flat(DialInReading r) {
  final fast = r.speed == Speed.fast;
  return r.grind(
    finer: fast,
    fast ? SuggestionReason.flatFast : SuggestionReason.flatNotFast,
    Confidence.low,
  );
}

/// Nothing tasted: only the time to go by.
Suggestion _timeOnly(DialInReading r) => switch (r.speed) {
  Speed.fast => r.grind(
    finer: true,
    SuggestionReason.timeFast,
    Confidence.low,
    useSlope: false,
  ),
  Speed.slow => r.grind(
    finer: false,
    SuggestionReason.timeSlow,
    Confidence.low,
    useSlope: false,
  ),
  Speed.onTime || null => _nothingToRead(r),
};

Suggestion _nothingToRead(DialInReading r) => r.suggest(
  SuggestionChange.keep,
  SuggestionReason.nothingToRead,
  Confidence.low,
);
