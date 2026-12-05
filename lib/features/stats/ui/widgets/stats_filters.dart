import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/catalog/catalog_kind.dart';
import '../../../../core/catalog/catalog_labels.dart';
import '../../../../core/catalog/catalog_providers.dart';
import '../../../../core/db/app_database.dart';
import '../../../../core/equipment/equipment_order.dart';
import '../../../../core/equipment/equipment_providers.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/chips_field.dart';
import '../../../../core/ui/filter_button.dart';
import '../../../../core/ui/handed.dart';
import '../../../../core/ui/picker_field.dart';
import '../../../../core/ui/safe_bottom.dart';
import '../../../../core/ui/tokens.dart';
import '../../data/origin_stats.dart';
import '../../data/stats_models.dart';
import '../../data/stats_period.dart';
import '../../data/stats_repository.dart';
import '../stats_format.dart';
import '../stats_providers.dart';

/// How many stats choices differ from the defaults: a period other than
/// [StatsPeriod.initial] counts as one, plus the method, roaster, process
/// and water filters.
int statsActiveFilters(StatsPeriod period, StatsFilter filter) =>
    (period == StatsPeriod.initial ? 0 : 1) + filter.count;

/// The filters button of the Stats tab and the origins map: a small floating
/// [FilterButton] (grey with no filter on, coloured with a count otherwise)
/// whose tooltip names the period; opens [StatsFiltersSheet]. Goes in the
/// Scaffold's `floatingActionButton` at the handedness location.
class StatsFiltersButton extends ConsumerWidget {
  /// Creates the button; [withMetric] adds the map's "Colour by" to the
  /// sheet.
  const StatsFiltersButton({this.withMetric = false, super.key});

  /// Whether the sheet offers the map's colour metric (map only).
  final bool withMetric;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final period = ref.watch(statsPeriodProvider);
    final count = statsActiveFilters(period, ref.watch(statsFilterProvider));
    return FilterButton(
      floating: true,
      count: count,
      tooltip: l10n.mapFiltersButton(l10n.statsPeriod(period.name), count),
      onPressed: () => showSafeSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (_) => StatsFiltersSheet(withMetric: withMetric),
      ),
    );
  }
}

/// The stats filters, applied as they change: period (a row of chips),
/// method, roaster, process and water
/// (all shared by the Stats tab and the map), plus the map's colour
/// metric with [withMetric]. Methods and roasters are those brewed in the
/// period.
class StatsFiltersSheet extends ConsumerWidget {
  /// Creates the sheet.
  const StatsFiltersSheet({this.withMetric = false, super.key});

  /// Whether to offer the map's colour metric.
  final bool withMetric;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final f = ref.watch(statsFilterProvider);
    final filters = ref.read(statsFilterProvider.notifier);
    final period = ref.watch(statsPeriodProvider);
    final periods = ref.read(statsPeriodProvider.notifier);
    final range = watchStatsRange(ref, context).value;
    List<GroupStat> brewed(StatsGroup g) => range == null
        ? const []
        : ref
                  .watch(
                    groupStatsProvider((
                      group: g,
                      range: range,
                      filter: StatsFilter.none,
                    )),
                  )
                  .value ??
              const [];
    final methods = ref.watch(brewMethodsProvider).value ?? const [];
    final waters = ref.watch(watersProvider).value ?? const <Water>[];
    // The user's order, archived waters last.
    final sortedWaters = [
      ...sortByUserOrder(waters.where((w) => !w.archived)),
      ...sortByUserOrder(waters.where((w) => w.archived)),
    ];
    final waterById = {for (final w in waters) w.id: w};
    final processes =
        ref.watch(catalogItemsProvider(CatalogKind.process)).value ?? const [];
    String nameOf(StatsGroup g, String key) {
      final row = brewed(g).where((r) => r.key == key).firstOrNull;
      if (row == null && g == StatsGroup.roaster) return key;
      return groupLabel(
        l10n,
        g,
        row ?? _keyRow(key),
        methods: methods,
        origins: const [],
      );
    }

    List<String?> keys(StatsGroup g) => [
      null,
      for (final r in brewed(g))
        if (r.key != null) r.key,
    ];
    String all(String? label) => label ?? l10n.mapFilterAll;
    void set({String? method, String? roaster, String? process}) =>
        filters.select(
          StatsFilter(
            methodId: method,
            roaster: roaster,
            processId: process,
            waterId: f.waterId,
            favoritesOnly: f.favoritesOnly,
          ),
        );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Spacing.m, 0, Spacing.m, Spacing.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Spacing.m,
        children: [
          Text(
            withMetric ? l10n.mapFiltersTitle : l10n.statsFiltersTitle,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          ChipsField<StatsPeriod>(
            label: l10n.mapFilterPeriod,
            options: StatsPeriod.values,
            selected: {period},
            labelOf: (p) => l10n.statsPeriod(p.name),
            onChanged: (p) => periods.select(p.single),
            scroll: true,
          ),
          if (withMetric)
            ChoicePickerField<MapMetric>(
              label: l10n.mapFilterMetric,
              options: MapMetric.values,
              selected: ref.watch(mapMetricProvider),
              labelOf: (m) => l10n.mapMetric(m.name),
              onChanged: ref.read(mapMetricProvider.notifier).select,
            ),
          ChoicePickerField<String?>(
            label: l10n.fieldMethod,
            options: keys(StatsGroup.method),
            selected: f.methodId,
            labelOf: (k) =>
                all(k == null ? null : nameOf(StatsGroup.method, k)),
            onChanged: (k) =>
                set(method: k, roaster: f.roaster, process: f.processId),
          ),
          // Seeded presets alone do not make a water filter useful.
          if ((ref.watch(anyBrewWaterProvider).value ?? false) ||
              f.waterId != null)
            ChoicePickerField<String?>(
              label: l10n.statsFilterWater,
              options: [null, for (final w in sortedWaters) w.id],
              selected: f.waterId,
              labelOf: (k) => all(waterById[k]?.name),
              onChanged: (k) => filters.select(f.withWater(k)),
              searchable: true,
            ),
          ChoicePickerField<String?>(
            label: l10n.fieldRoaster,
            options: keys(StatsGroup.roaster),
            selected: f.roaster,
            labelOf: (k) =>
                all(k == null ? null : nameOf(StatsGroup.roaster, k)),
            onChanged: (k) =>
                set(method: f.methodId, roaster: k, process: f.processId),
            searchable: true,
          ),
          ChoicePickerField<String?>(
            label: catalogKindTitle(l10n, CatalogKind.process),
            options: [null, for (final p in processes) p.id],
            selected: f.processId,
            labelOf: (k) {
              final item = processes.where((p) => p.id == k).firstOrNull;
              return all(item == null ? null : catalogLabel(l10n, item));
            },
            onChanged: (k) =>
                set(method: f.methodId, roaster: f.roaster, process: k),
            searchable: true,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.statsFilterFavorites),
            value: f.favoritesOnly,
            onChanged: (on) => filters.select(f.withFavorites(on: on)),
          ),
          // Filters apply live; the sheet closes on dismiss (no OK).
          HandedAlign(
            child: TextButton(
              onPressed: statsActiveFilters(period, f) == 0
                  ? null
                  : () {
                      periods.select(StatsPeriod.initial);
                      filters.select(StatsFilter.none);
                    },
              child: Text(l10n.mapFiltersClear),
            ),
          ),
        ],
      ),
    );
  }
}

/// A row carrying only [key], to name a method that has no brews in the
/// period through [groupLabel].
GroupStat _keyRow(String key) => GroupStat(
  key: key,
  label: null,
  detail: null,
  brews: 0,
  coffees: 0,
  grams: 0,
  rated: 0,
  averageOverall: null,
  pricedBrews: 0,
  cost: 0,
);
