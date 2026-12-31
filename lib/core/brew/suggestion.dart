import '../equipment/brew_field.dart';
import '../equipment/brew_values.dart';
import '../equipment/grind_scale.dart';
import '../utils/numbers.dart';
import 'cup_taste.dart';
import 'dial_in_config.dart';

// What the dial-in rules answer (ADR-0061), and how it changes a new brew.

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
        final plain = roundDial(to.toDouble());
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
