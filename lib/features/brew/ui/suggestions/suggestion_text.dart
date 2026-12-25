import 'package:intl/intl.dart';

import '../../../../core/brew/dial_in.dart';
import '../../../../core/brew/extraction.dart';
import '../../../../core/equipment/brew_field.dart';
import '../../../../core/equipment/brew_values_format.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/utils/durations.dart';
import '../../../../core/utils/numbers.dart';

/// The words of a suggestion (ADR-0061): pure over l10n, the engine knows no
/// text. Words first (headline), numbers second (dial line).

String _direction(SuggestionChange c) =>
    c == SuggestionChange.grindFiner ? 'finer' : 'coarser';

String _time(int seconds) => formatBrewDuration(Duration(seconds: seconds));

String _range(IntBand band) => '${_time(band.min)}–${_time(band.max)}';

/// [s] with its first character lowercased, to embed a headline in a
/// sentence ("This time: grind a little finer").
String lowerFirst(String s) =>
    s.isEmpty ? s : s.substring(0, 1).toLowerCase() + s.substring(1);

/// The headline: what to change, in words. For a grind change on a grinder
/// with a scale, also how many clicks.
String suggestionHeadline(
  AppLocalizations l10n,
  Suggestion s, {
  String? grinderName,
  RatioBasis basis = RatioBasis.water,
}) {
  final steep = ((s.to ?? 0) - (s.from ?? 0)).abs().round();
  switch (s.change) {
    case SuggestionChange.grindFiner || SuggestionChange.grindCoarser:
      final finer = s.change == SuggestionChange.grindFiner;
      final base = switch ((finer, s.bigStep)) {
        (true, false) => l10n.suggestGrindFiner,
        (true, true) => l10n.suggestGrindFinerMore,
        (false, false) => l10n.suggestGrindCoarser,
        (false, true) => l10n.suggestGrindCoarserMore,
      };
      final clicks = s.clicks;
      if (clicks == null) {
        return '$base · ${l10n.suggestClicksAbout(_direction(s.change))}';
      }
      if (clicks > 0 && grinderName != null) {
        return '$base · '
            '${l10n.suggestClicksOn(clicks, _direction(s.change), grinderName)}';
      }
      return base;
    case SuggestionChange.stronger:
      return l10n.suggestStronger(basis.name);
    case SuggestionChange.weaker:
      return l10n.suggestWeaker(basis.name);
    case SuggestionChange.hotter:
      return l10n.suggestHotter;
    case SuggestionChange.cooler:
      return l10n.suggestCooler;
    case SuggestionChange.steepLonger:
      return l10n.suggestSteepLonger(steep);
    case SuggestionChange.steepShorter:
      return l10n.suggestSteepShorter(steep);
    case SuggestionChange.fewerPours:
      return l10n.suggestFewerPours;
    case SuggestionChange.pourGently:
      return l10n.suggestPourGently;
    case SuggestionChange.agitateMore:
      return l10n.suggestAgitateMore;
    case SuggestionChange.keep:
      return l10n.suggestKeep;
  }
}

/// The second line: the dial values ("from 26 to 24") and "Everything else the
/// same"; null for "keep".
String? suggestionDialLine(
  AppLocalizations l10n,
  String locale,
  Suggestion s, {
  GrinderScale? scale,
  RatioBasis basis = RatioBasis.water,
}) {
  final from = s.from, to = s.to;
  String dial(num v) =>
      withDialText(formatFieldDecimal(locale, v), v, scale?.notation);
  String? values;
  switch (s.change) {
    case SuggestionChange.grindFiner || SuggestionChange.grindCoarser:
      if (s.scaleEnd && to != null) {
        values = l10n.suggestScaleEnd(dial(to));
      } else if (from != null && to != null) {
        values = l10n.suggestFromTo(dial(from), dial(to));
      }
    case SuggestionChange.stronger || SuggestionChange.weaker:
      if (from != null && to != null) {
        values = l10n.suggestFromTo(
          l10n.unitGramsDecimal(from.toDouble()),
          l10n.unitGramsDecimal(to.toDouble()),
        );
      }
    case SuggestionChange.hotter || SuggestionChange.cooler:
      if (from != null && to != null) {
        values = l10n.suggestFromTo(
          l10n.unitCelsius(from.round()),
          l10n.unitCelsius(to.round()),
        );
      }
    case SuggestionChange.steepLonger || SuggestionChange.steepShorter:
      if (from != null && to != null) {
        values = l10n.suggestFromTo(_time(from.round()), _time(to.round()));
      }
    case SuggestionChange.fewerPours:
      if (from != null && to != null) {
        values = l10n.suggestPoursFromTo('${from.round()}', '${to.round()}');
      }
    case SuggestionChange.agitateMore:
      values = l10n.suggestAgitateHow;
    case SuggestionChange.pourGently || SuggestionChange.keep:
      break;
  }
  if (s.change == SuggestionChange.keep) return null;
  return [?values, l10n.suggestSameElse].join(' · ');
}

String _timeClause(AppLocalizations l10n, Suggestion s) {
  final time = s.timeS;
  if (time == null) return '';
  final target = s.target;
  if (target == null) return _time(time);
  final range = _range(target.band);
  return l10n.suggestTimeClause(
    _time(time),
    target.personal
        ? l10n.suggestTargetPersonal(range)
        : l10n.suggestTarget(range),
  );
}

/// "Why: ..." as one sentence; [roastLabel] names the roast for the
/// temperature reason.
String suggestionWhy(
  AppLocalizations l10n,
  String locale,
  Suggestion s, {
  String? roastLabel,
}) {
  final time = _timeClause(l10n, s);
  final hasTime = s.timeS == null ? 'no' : 'yes';
  String one(double v) => NumberFormat('0.0', locale).format(v);
  String two(double v) => NumberFormat('0.00', locale).format(v);
  final seconds = ((s.to ?? 0) - (s.from ?? 0)).abs().round();
  switch (s.reason) {
    case SuggestionReason.goodCup:
      return l10n.suggestWhyGoodCup;
    case SuggestionReason.temperature:
      final band = s.roastBand;
      return l10n.suggestWhyTemperature(
        '${s.from?.round() ?? ''}',
        roastLabel ?? '',
        band == null ? '' : '${band.min}–${band.max}',
      );
    case SuggestionReason.extractionLow || SuggestionReason.extractionHigh:
      return l10n.suggestWhyExtraction(
        s.reason == SuggestionReason.extractionLow ? 'yes' : 'no',
        one(s.extraction ?? 0),
        '${idealExtraction.min.round()}–${idealExtraction.max.round()}',
      );
    case SuggestionReason.strength:
      final band = s.strengthTarget;
      return l10n.suggestWhyStrength(
        one(s.extraction ?? 0),
        two(s.tds ?? 0),
        band == null ? '' : '${two(band.min)}–${two(band.max)}',
      );
    case SuggestionReason.bitterSlowPours:
      return l10n.suggestWhyBitterSlowPours(time, '${s.from?.round() ?? ''}');
    case SuggestionReason.bitterSlow:
      return l10n.suggestWhyBitterSlow(time);
    case SuggestionReason.bitterFast:
      return l10n.suggestWhyBitterFast(time);
    case SuggestionReason.bitterStrength:
      return l10n.suggestWhyBitterStrength;
    case SuggestionReason.sourSlow:
      return l10n.suggestWhySourSlow(time);
    case SuggestionReason.sour:
      return l10n.suggestWhySour(hasTime, time);
    case SuggestionReason.weakRatio:
      return l10n.suggestWhyWeakRatio(
        s.ratio == null ? '' : brewRatioText(l10n, s.ratio!),
      );
    case SuggestionReason.weakNormal:
      return l10n.suggestWhyWeakNormal;
    case SuggestionReason.flatFast:
      return l10n.suggestWhyFlatFast(time);
    case SuggestionReason.flatNotFast:
      return l10n.suggestWhyFlatNotFast(hasTime, time);
    case SuggestionReason.timeFast || SuggestionReason.timeSlow:
      return l10n.suggestWhyTime(time);
    case SuggestionReason.nothingToRead:
      return l10n.suggestWhyNothing(hasTime);
    case SuggestionReason.steepLonger:
      return l10n.suggestWhySteepLonger(seconds);
    case SuggestionReason.steepFiner:
      return l10n.suggestWhySteepFiner;
    case SuggestionReason.steepShorter:
      return l10n.suggestWhySteepShorter(seconds);
    case SuggestionReason.steepWeaker:
      return l10n.suggestWhySteepWeaker;
  }
}

/// The extra lines under the reason: the slope from the user's brews, the
/// ratio at its edge, hard water. Never a note about the coffee itself.
List<String> suggestionNotes(
  AppLocalizations l10n,
  String locale,
  Suggestion s,
) => [
  // Seconds of the suggested move: one click alone is often below a second.
  if ((s.secondsPerClick, s.clicks) case (final v?, final n?) when n > 0)
    l10n.suggestNoteSlope(n, NumberFormat('0', locale).format(v * n)),
  if (s.ratioEdge && s.ratio != null)
    l10n.suggestNoteRatioEdge(brewRatioText(l10n, s.ratio!)),
  if (s.hardWaterMgL case final v?)
    l10n.suggestNoteHardWater(NumberFormat('0', locale).format(v)),
];
