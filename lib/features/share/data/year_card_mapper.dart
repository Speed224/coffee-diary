import '../../../core/catalog/catalog_labels.dart';
import '../../../core/db/app_database.dart';
import '../../../core/equipment/brew_method_config.dart';
import '../../../core/equipment/method_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/utils/mass_format.dart';
import '../../../core/utils/numbers.dart';
import '../../stats/data/year_review.dart';
import '../../stats/ui/stats_format.dart';
import '../ui/year_card.dart';

/// The year card of [review] (BT29): every value formatted for [locale];
/// what the year does not have is left out.
///
/// [methods] and [origins] name the groups (hidden methods included); a group
/// that cannot be named is left out. Money is the Stats cost card's, plain
/// numbers without a currency symbol (ST8), shown only when a bag has a price.
YearCardData yearCardData(
  AppLocalizations l10n,
  String locale,
  YearReview review, {
  required List<BrewMethod> methods,
  required List<CatalogItem> origins,
}) {
  final totals = review.totals;
  final average = totals.averageOverall;
  final best = review.bestCoffee;
  final top = review.topMethod;
  final topMethod = top == null
      ? null
      : methods.where((m) => m.id == top.key).firstOrNull;
  final cost = review.cost;
  final perCup = cost.average;
  final names = {for (final o in origins) o.id: catalogLabel(l10n, o)};
  return YearCardData(
    year: review.year,
    brews: totals.brews,
    mass: totals.grams > 0 ? formatMass(l10n, totals.grams) : null,
    topCoffee: review.topCoffee?.label,
    coffees: totals.coffees,
    origins: review.origins.length,
    roasters: review.roasters,
    average: average == null ? null : formatScore(locale, average),
    bestCoffee: best?.label,
    bestScore: best == null ? null : formatScore(locale, best.averageOverall!),
    topMethod: topMethod == null ? null : methodLabel(l10n, topMethod),
    topMethodIcon: topMethod?.methodIcon,
    topMethodPercent: topMethod == null ? null : review.topMethodPercent,
    countries: [
      for (final o in review.origins)
        if ((names[o.key] ?? '').isNotEmpty) names[o.key]!,
    ],
    spend: perCup == null ? null : formatAmount(locale, cost.total),
    perCup: perCup == null ? null : formatAmount(locale, perCup),
    months: review.months,
  );
}
