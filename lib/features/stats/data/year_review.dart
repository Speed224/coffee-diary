import 'stats_models.dart';

/// The newest year that can be reviewed (BT28): last year, or the current
/// year in December.
int lastReviewYear(DateTime now) => now.month == 12 ? now.year : now.year - 1;

/// Everything the year in review shows, from the Stats aggregates of one
/// calendar year with no filter (BT29, BT30). Pure: names, icons and money
/// formatting are the screen's job.
class YearReview {
  /// Creates a review from its parts.
  const YearReview({
    required this.year,
    required this.totals,
    required this.topMethod,
    required this.bestCoffee,
    required this.topCoffee,
    required this.origins,
    required this.roasters,
    required this.months,
  });

  /// Builds the review of [year] from the year's Stats rows: [totals] (the
  /// whole year), [methods], [coffees], [origins] and [roasters] (one row per
  /// group) and [months] (the twelve month buckets).
  factory YearReview.from({
    required int year,
    required GroupStat totals,
    required List<GroupStat> methods,
    required List<GroupStat> coffees,
    required List<GroupStat> origins,
    required List<GroupStat> roasters,
    required List<BucketStat> months,
  }) {
    // Brews without a bag or origin have no key: not a coffee or a country.
    final keyedMethods = [
      for (final m in methods)
        if (m.key != null) m,
    ]..sort(_byBrews);
    final keyedCoffees = [
      for (final c in coffees)
        if (c.key != null) c,
    ]..sort(_byBrews);
    final ratedCoffees = rankByAverage([
      for (final c in coffees)
        if (c.key != null && c.rated >= minRatedForBest) c,
    ], (g) => g.label ?? '');
    return YearReview(
      year: year,
      totals: totals,
      topMethod: keyedMethods.firstOrNull,
      bestCoffee: ratedCoffees.firstOrNull,
      topCoffee: keyedCoffees.firstOrNull,
      origins: [
        for (final o in origins)
          if (o.key != null) o,
      ]..sort(_byBrews),
      roasters: roasters.where((r) => r.key != null).length,
      months: [for (final b in months) b.brews],
    );
  }

  /// Rated brews a coffee needs to be the best rated of the year.
  static const int minRatedForBest = 2;

  static int _byBrews(GroupStat a, GroupStat b) {
    final byBrews = b.brews.compareTo(a.brews);
    return byBrews != 0 ? byBrews : a.key!.compareTo(b.key!);
  }

  /// Calendar year.
  final int year;

  /// The whole year: brews, grams, coffees, average, priced brews and cost.
  final GroupStat totals;

  /// The method with the most brews; null without brews.
  final GroupStat? topMethod;

  /// The best rated coffee among those with at least [minRatedForBest] rated
  /// brews; null when none.
  final GroupStat? bestCoffee;

  /// The coffee with the most brews; null when no brew has a bag.
  final GroupStat? topCoffee;

  /// The origins brewed (custom ones included), most brewed first.
  final List<GroupStat> origins;

  /// Different roasters brewed.
  final int roasters;

  /// Brews per month, January first (12 values).
  final List<int> months;

  /// Share of the brews made with [topMethod], in whole percent.
  int? get topMethodPercent {
    final top = topMethod;
    if (top == null || totals.brews == 0) return null;
    return (top.brews * 100 / totals.brews).round();
  }

  /// Spend and cost per cup under the Stats cost rule: only brews whose bag
  /// has a price count.
  CupCost get cost => CupCost.of(totals);
}
