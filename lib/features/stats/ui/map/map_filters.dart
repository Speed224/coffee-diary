import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/catalog/catalog_kind.dart';
import '../../../../core/catalog/catalog_labels.dart';
import '../../../../core/catalog/catalog_providers.dart';
import '../../../../core/equipment/equipment_providers.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/choice_sheet.dart';
import '../../../../core/ui/handed.dart';
import '../../../../core/ui/picker_field.dart';
import '../../../../core/ui/tokens.dart';
import '../../data/origin_stats.dart';
import '../../data/stats_models.dart';
import '../../data/stats_period.dart';
import '../../data/stats_repository.dart';
import '../stats_format.dart';
import '../stats_providers.dart';

/// The origins map's bottom bar: one "Filters" button in the thumb zone that
/// names the period and how many filters are on, and opens [MapFiltersSheet].
class MapFiltersBar extends ConsumerWidget {
  /// Creates the bar.
  const MapFiltersBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final period = ref.watch(statsPeriodProvider);
    final count = ref.watch(mapViewProvider).filter.count;
    return HandedActionArea(
      dense: true,
      child: FilledButton.tonalIcon(
        icon: const Icon(Icons.tune),
        label: Text(
          l10n.mapFiltersButton(l10n.statsPeriod(period.name), count),
        ),
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          builder: (_) => const MapFiltersSheet(),
        ),
      ),
    );
  }
}

/// The map's filters, applied as they change: period (shared with the Stats
/// tab), colour metric, method, roaster and process. Methods and roasters are
/// those brewed in the period.
class MapFiltersSheet extends ConsumerWidget {
  /// Creates the sheet.
  const MapFiltersSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final view = ref.watch(mapViewProvider);
    final views = ref.read(mapViewProvider.notifier);
    final f = view.filter;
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
        views.setFilter(
          StatsFilter(methodId: method, roaster: roaster, processId: process),
        );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Spacing.m, 0, Spacing.m, Spacing.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Spacing.m,
        children: [
          Text(
            l10n.mapFiltersTitle,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          _field<StatsPeriod>(
            context,
            label: l10n.mapFilterPeriod,
            options: StatsPeriod.values,
            selected: ref.watch(statsPeriodProvider),
            labelOf: (p) => l10n.statsPeriod(p.name),
            onChanged: ref.read(statsPeriodProvider.notifier).select,
          ),
          _field<MapMetric>(
            context,
            label: l10n.mapFilterMetric,
            options: MapMetric.values,
            selected: view.metric,
            labelOf: (m) => l10n.mapMetric(m.name),
            onChanged: views.setMetric,
          ),
          _field<String?>(
            context,
            label: l10n.fieldMethod,
            options: keys(StatsGroup.method),
            selected: f.methodId,
            labelOf: (k) =>
                all(k == null ? null : nameOf(StatsGroup.method, k)),
            onChanged: (k) =>
                set(method: k, roaster: f.roaster, process: f.processId),
          ),
          _field<String?>(
            context,
            label: l10n.fieldRoaster,
            options: keys(StatsGroup.roaster),
            selected: f.roaster,
            labelOf: (k) =>
                all(k == null ? null : nameOf(StatsGroup.roaster, k)),
            onChanged: (k) =>
                set(method: f.methodId, roaster: k, process: f.processId),
            searchable: true,
          ),
          _field<String?>(
            context,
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
          OverflowBar(
            alignment: MainAxisAlignment.end,
            spacing: Spacing.s,
            overflowAlignment: OverflowBarAlignment.end,
            children: [
              TextButton(
                onPressed: f.count == 0
                    ? null
                    : () => views.setFilter(StatsFilter.none),
                child: Text(l10n.mapFiltersClear),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: Text(MaterialLocalizations.of(context).okButtonLabel),
              ),
            ],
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

/// One filter: a [PickerField] that opens a [showChoiceSheet] of [options].
Widget _field<T>(
  BuildContext context, {
  required String label,
  required List<T> options,
  required T selected,
  required String Function(T) labelOf,
  required ValueChanged<T> onChanged,
  bool searchable = false,
}) => PickerField(
  label: label,
  value: labelOf(selected),
  onTap: () async {
    final picked = await showChoiceSheet<T>(
      context: context,
      title: label,
      options: options,
      selected: selected,
      labelOf: labelOf,
      searchable: searchable,
    );
    if (picked != null) onChanged(picked.value);
  },
);
