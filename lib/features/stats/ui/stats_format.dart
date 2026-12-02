import 'package:intl/intl.dart';

import '../../../core/catalog/catalog_labels.dart';
import '../../../core/db/app_database.dart';
import '../../../core/equipment/method_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../data/stats_models.dart';
import '../data/stats_period.dart';
import '../data/stats_repository.dart';

/// Grams below 1,000 as "850 g" / "18.5 g", from 1,000 as "1.2 kg" (ST10).
/// The value is rounded to one decimal first, so 999.96 g reads "1.0 kg".
String formatMass(AppLocalizations l10n, double grams) {
  final rounded = (grams * 10).round() / 10;
  if (rounded >= 1000) return l10n.unitKilogramsDecimal(rounded / 1000);
  return l10n.unitGramsDecimal(rounded);
}

/// Shown where a value is missing.
const statsNoValue = '–';

/// A score with one decimal in [locale]'s format ("8.4" / "8,4").
String formatScore(String locale, double value) =>
    NumberFormat('0.0', locale).format(value);

/// A price or cost with two decimals in [locale]'s format; no currency symbol.
String formatAmount(String locale, double value) =>
    NumberFormat.decimalPatternDigits(
      locale: locale,
      decimalDigits: 2,
    ).format(value);

/// A whole number in [locale]'s format ("1,234" / "1.234").
String formatCount(String locale, int value) =>
    NumberFormat.decimalPattern(locale).format(value);

/// Short axis label of the bucket starting at [start]: "3 Nov", "Nov", "2026".
String bucketAxisLabel(String locale, StatsBucket bucket, DateTime start) =>
    switch (bucket) {
      StatsBucket.day ||
      StatsBucket.week => DateFormat.MMMd(locale).format(start),
      StatsBucket.month => DateFormat.MMM(locale).format(start),
      StatsBucket.year => DateFormat.y(locale).format(start),
    };

/// Full name of the bucket starting at [start]: "Tue, 3 Nov",
/// "Week of 3 Nov", "November 2026", "2026".
String bucketLabel(
  AppLocalizations l10n,
  String locale,
  StatsBucket bucket,
  DateTime start,
) => switch (bucket) {
  StatsBucket.day => DateFormat.MMMEd(locale).format(start),
  StatsBucket.week => l10n.statsWeekOf(DateFormat.MMMd(locale).format(start)),
  StatsBucket.month => DateFormat.yMMMM(locale).format(start),
  StatsBucket.year => DateFormat.y(locale).format(start),
};

/// Display name of a group row (ST6).
///
/// Coffee and roaster rows carry their text; method and origin rows are
/// named from [methods] (hidden ones included) and [origins]. A null key is
/// "No bag" for coffees and "Not set" otherwise.
String groupLabel(
  AppLocalizations l10n,
  StatsGroup group,
  GroupStat stat, {
  required List<BrewMethod> methods,
  required List<CatalogItem> origins,
}) {
  final key = stat.key;
  if (key == null) {
    return group == StatsGroup.coffee ? l10n.brewNoLot : l10n.commonNotSet;
  }
  switch (group) {
    case StatsGroup.coffee:
    case StatsGroup.roaster:
      return stat.label ?? l10n.commonNotSet;
    case StatsGroup.method:
      for (final m in methods) {
        if (m.id == key) return methodLabel(l10n, m);
      }
      return l10n.statsUnknownMethod;
    case StatsGroup.origin:
      for (final o in origins) {
        if (o.id == key) return catalogLabel(l10n, o);
      }
      return l10n.commonNotSet;
  }
}
