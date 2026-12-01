import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/catalog/catalog_kind.dart';
import '../../../core/catalog/catalog_labels.dart';
import '../../../core/catalog/catalog_providers.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../data/origin_stats.dart';
import '../data/stats_models.dart';
import '../data/stats_period.dart';
import '../data/stats_repository.dart';
import 'stats_providers.dart';

/// The origin rows of [range] split for the map, with the origin items they
/// were resolved from; loading until both streams answered.
({AsyncValue<OriginRows> rows, Map<String, CatalogItem> items}) watchOriginRows(
  WidgetRef ref,
  AppLocalizations l10n,
  StatsRange range,
) {
  final groups = ref.watch(
    groupStatsProvider((
      group: StatsGroup.origin,
      range: range,
      originId: null,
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
    rows: AsyncData(splitOrigins(groups.requireValue, items, labelOf)),
    items: items,
  );
}
