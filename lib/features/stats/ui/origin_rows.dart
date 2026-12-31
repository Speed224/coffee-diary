import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/catalog/catalog_kind.dart';
import '../../../core/catalog/catalog_labels.dart';
import '../../../core/catalog/catalog_providers.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/utils/mass_format.dart';
import '../../../core/utils/numbers.dart';
import '../data/origin_stats.dart';
import '../data/stats_models.dart';
import '../data/stats_period.dart';
import '../data/stats_providers.dart';
import '../data/stats_repository.dart';

/// The origin rows of [range] narrowed by [filter] and ordered by [metric],
/// split for the map, with the origin items they were resolved from; loading
/// until both streams answered.
({AsyncValue<OriginRows> rows, Map<String, CatalogItem> items}) watchOriginRows(
  WidgetRef ref,
  AppLocalizations l10n,
  StatsRange range, {
  StatsFilter filter = StatsFilter.none,
  MapMetric metric = MapMetric.brews,
}) {
  final groups = ref.watch(
    groupStatsProvider((
      group: StatsGroup.origin,
      range: range,
      filter: filter,
    )),
  );
  final catalog = ref.watch(catalogItemsProvider(CatalogKind.origin));
  final items = {for (final i in catalog.value ?? <CatalogItem>[]) i.id: i};
  final err = groups.error ?? catalog.error;
  final stack = groups.stackTrace ?? catalog.stackTrace;
  if (err != null) {
    return (rows: AsyncError(err, stack ?? StackTrace.empty), items: items);
  }
  if (!groups.hasValue || !catalog.hasValue) {
    return (rows: const AsyncLoading(), items: items);
  }
  String labelOf(GroupStat r) {
    final item = items[r.key];
    return item == null ? '' : catalogLabel(l10n, item);
  }

  return (
    rows: AsyncData(
      splitOrigins(groups.requireValue, items, labelOf, metric: metric),
    ),
    items: items,
  );
}

/// Name of the map country [iso]: the coffee origin label, else the
/// other-country name, else the code itself.
String mapCountryName(AppLocalizations l10n, String iso) {
  final origin = l10n.catalogOrigin(iso);
  if (origin.isNotEmpty) return origin;
  final other = l10n.mapCountry(iso);
  return other.isEmpty ? iso : other;
}

/// The [metric] value of [row] as shown in the map list and semantics
/// ("12 brews", "250 g", "3 coffees", "8.4"); "Not rated yet" without a score.
String mapMetricText(AppLocalizations l10n, MapMetric metric, GroupStat row) =>
    switch (metric) {
      MapMetric.brews => l10n.statsBrewCount(row.brews),
      MapMetric.grams => formatMass(l10n, row.grams),
      MapMetric.coffees => l10n.mapCoffeeCount(row.coffees),
      MapMetric.rating =>
        row.rated > 0 && row.averageOverall != null
            ? l10n.mapAverageScore(
                formatOneDecimal(l10n.localeName, row.averageOverall!),
              )
            : l10n.ratingNotRated,
    };
