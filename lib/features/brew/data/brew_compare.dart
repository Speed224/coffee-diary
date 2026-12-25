import '../../../core/brew/brew_labels.dart';
import '../../../core/brew/brew_timing.dart';
import '../../../core/brew/brews_repository.dart';
import '../../../core/catalog/catalog_labels.dart';
import '../../../core/db/app_database.dart';
import '../../../core/equipment/brew_field.dart';
import '../../../core/equipment/brew_values_format.dart';
import '../../../core/equipment/method_labels.dart';
import '../../../core/equipment/water_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/rating/rating.dart';
import '../../../core/rating/ratings_repository.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/durations.dart';

/// One compared line; [differs] = the two texts differ (BT12-BT13).
typedef CompareRow = ({String label, String? a, String? b, bool differs});

/// The compare screen's rows for brews [a] (left) and [b] (right), in the
/// order of BT13. A row with no value on either side is dropped; "different"
/// means the two displayed texts differ. Notes are not compared.
List<CompareRow> compareBrews(
  AppLocalizations l10n,
  String locale,
  BrewEntry a,
  BrewEntry b, {
  RatingEntry? ratingA,
  RatingEntry? ratingB,
}) {
  final lines = <(String, String? Function(BrewEntry, RatingEntry?))>[
    (
      l10n.brewLotField,
      (e, _) => e.parts.isEmpty ? null : brewCoffeesText(l10n, e),
    ),
    (l10n.brewCompareDaysFromRoast, (e, _) => _daysFromRoast(l10n, e)),
    (l10n.fieldMethod, (e, _) => methodLabel(l10n, e.method)),
    (l10n.brewRecipe, (e, _) => e.recipe?.name),
    for (final f in [BrewField.dose, BrewField.water, BrewField.beverage])
      (brewFieldLabel(l10n, f), (e, _) => _field(l10n, e, f)),
    (l10n.csvColumn('ratio'), (e, _) => _ratio(l10n, e)),
    (l10n.fieldTds, (e, _) => _tds(l10n, locale, e)),
    (l10n.brewExtraction, (e, _) => _extraction(l10n, locale, e)),
    (
      brewFieldLabel(l10n, BrewField.temperature),
      (e, _) => _field(l10n, e, BrewField.temperature),
    ),
    (brewFieldLabel(l10n, BrewField.grinder), (e, _) => e.grinder?.name),
    (
      brewFieldLabel(l10n, BrewField.grindSetting),
      (e, _) => grindValueText(l10n, e.brew.values, grinder: e.grinder),
    ),
    (
      l10n.fieldBrewWater,
      (e, _) => e.water == null ? null : waterLine(l10n, locale, e.water!),
    ),
    (l10n.brewBloom, (e, _) => _bloom(l10n, e)),
    (l10n.brewComparePourCount, (e, _) => _count(e.brew.timing.pours.length)),
    (l10n.brewTotalTime, (e, _) => _time(e.brew.timing.totalMs)),
    (l10n.guideDrawdown, (e, _) => _time(e.brew.timing.drawdownMs)),
    (
      l10n.ratingOverall,
      (e, r) => switch (r?.rating ?? e.rating) {
        final rating? => l10n.ratingScoreOutOf(rating.overall),
        null => null,
      },
    ),
    for (final attribute in RatingAttribute.values)
      (
        l10n.ratingAttribute(attribute.name),
        (e, r) => switch (r?.scores[attribute]) {
          final score? => l10n.ratingScoreOutOf(score),
          null => null,
        },
      ),
    (l10n.catalogKind('flavor'), (e, r) => _flavors(l10n, r)),
  ];
  final rows = <CompareRow>[];
  for (final (label, text) in lines) {
    final left = text(a, ratingA);
    final right = text(b, ratingB);
    if (left == null && right == null) continue;
    rows.add((label: label, a: left, b: right, differs: left != right));
  }
  return rows;
}

String? _field(AppLocalizations l10n, BrewEntry e, BrewField f) =>
    brewFieldValueText(l10n, e.brew.values, f);

String? _count(int n) => n == 0 ? null : '$n';

String? _time(int? ms) =>
    ms == null ? null : formatBrewDuration(Duration(milliseconds: ms));

String? _ratio(AppLocalizations l10n, BrewEntry e) {
  final ratio = brewEntryRatio(e);
  return ratio == null ? null : brewRatioText(l10n, ratio);
}

String? _tds(AppLocalizations l10n, String locale, BrewEntry e) {
  final tds = e.brew.tdsPercent;
  return tds == null ? null : brewTdsText(l10n, locale, tds);
}

String? _extraction(AppLocalizations l10n, String locale, BrewEntry e) {
  final ey = brewEntryExtraction(e);
  return ey == null ? null : l10n.unitPercent(formatExtraction(locale, ey));
}

/// Whole days between each bag's roast date and the day of the brew, joined
/// with ` + ` (`–` for a bag without a roast date or brewed before it); null
/// when no bag has one.
String? _daysFromRoast(AppLocalizations l10n, BrewEntry e) {
  final day = calendarDateUtc(e.brew.brewedAt.toLocal());
  final texts = [
    for (final p in e.parts)
      switch (p.lot.roastDate) {
        final roast? when !day.isBefore(roast) => l10n.stockDaysOffRoast(
          day.difference(roast).inDays,
        ),
        _ => null,
      },
  ];
  if (texts.every((t) => t == null)) return null;
  return [for (final t in texts) t ?? '–'].join(' + ');
}

String? _bloom(AppLocalizations l10n, BrewEntry e) {
  final timing = e.brew.timing;
  final parts = [
    if (timing.bloomPourGrams case final g?) l10n.unitGramsDecimal(g),
    ?_time(timing.bloomMs),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

String? _flavors(AppLocalizations l10n, RatingEntry? r) {
  final labels = [
    for (final f in r?.flavors ?? const <CatalogItem>[]) catalogLabel(l10n, f),
  ]..sort();
  return labels.isEmpty ? null : labels.join(', ');
}
