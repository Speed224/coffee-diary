import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/catalog/catalog_labels.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/choice_sheet.dart';
import '../../../core/ui/snack.dart';
import '../../../core/ui/tokens.dart';
import '../data/origin_stats.dart';
import '../data/stats_models.dart';
import '../data/stats_period.dart';
import '../data/stats_repository.dart';
import '../data/world_map.dart';
import 'keep_last.dart';
import 'map/map_legend.dart';
import 'map/origin_list.dart';
import 'map/origins_map.dart';
import 'origin_rows.dart';
import 'stats_format.dart';
import 'stats_providers.dart';
import 'widgets/stats_filters.dart';

/// Share of the screen height the map takes at least (owner, rc.5).
const double mapScreenShare = 0.5;

/// Height the list under the map always keeps, in dp.
const double mapListMinHeight = 3 * Sizes.minTouch;

/// Full-screen origins map: map data caption, legend, the framed map and the
/// countries listed under it (the accessible way to read it); the filters
/// (period shared with the Stats tab, metric, method, roaster, process) open
/// from the bottom bar. Tapping a coloured country or a row lists its coffees
/// in a sheet; tapping any other country outlines it and says it has no
/// brews.
class OriginsMapScreen extends ConsumerStatefulWidget {
  /// Creates the page.
  const OriginsMapScreen({super.key});

  @override
  ConsumerState<OriginsMapScreen> createState() => _OriginsMapScreenState();
}

class _OriginsMapScreenState extends ConsumerState<OriginsMapScreen> {
  String? _selected;
  bool _opening = false;
  // The previous period's data stays on screen while the new one loads, so
  // the map is not remounted (zoom and scroll are kept).
  StatsRange? _lastRange;
  final _rows = KeepLast<OriginRows, StatsRange>();

  Future<void> _select(
    String itemId,
    StatsRange range,
    OriginRows data,
    Map<String, CatalogItem> items,
  ) async {
    final item = items[itemId];
    if (item == null || _opening) return;
    _opening = true;
    final l10n = context.l10n;
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _open(item, range, data, l10n, router, messenger);
    } on Exception {
      if (mounted) snackOn(messenger, l10n.commonLoadError);
    } finally {
      _opening = false;
    }
  }

  Future<void> _open(
    CatalogItem item,
    StatsRange range,
    OriginRows data,
    AppLocalizations l10n,
    GoRouter router,
    ScaffoldMessengerState messenger,
  ) async {
    final itemId = item.id;
    final label = catalogLabel(l10n, item);
    setState(() => _selected = item.builtInKey);
    final brews = [
      for (final r in [...data.countries, ...data.custom])
        if (r.key == itemId) r.brews,
    ].firstOrNull;
    if (brews == null) {
      snackOn(messenger, l10n.mapNoBrewsFrom(label));
      return;
    }
    final query = groupStatsProvider((
      group: StatsGroup.coffee,
      range: range,
      filter: ref.read(statsFilterProvider).withOrigin(itemId),
    ));
    // Listening keeps the auto-dispose query alive until it has answered.
    final sub = ref.listenManual(query, (_, _) {});
    final List<GroupStat> rows;
    try {
      rows = await ref.read(query.future);
    } finally {
      sub.close();
    }
    final coffees = rows.where((r) => r.key != null).toList()
      ..sort((a, b) => b.brews.compareTo(a.brews));
    if (!mounted) return;
    final locale = l10n.localeName;
    final picked = await showPickSheet<GroupStat>(
      context: context,
      title: l10n.mapSheetTitle(label, l10n.statsBrewCount(brews)),
      options: coffees,
      labelOf: (r) {
        final name = [r.label, r.detail].nonNulls.join(' · ');
        final count = l10n.statsBrewCount(r.brews);
        final avg = r.averageOverall;
        return avg == null
            ? l10n.mapCoffeeLabelUnrated(name, count)
            : l10n.mapCoffeeLabel(name, count, formatScore(locale, avg));
      },
    );
    if (picked != null) await router.push(AppRoutes.coffee(picked.value.key!));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final rangeAsync = watchStatsRange(ref, context);
    final world = ref.watch(worldMapProvider);
    final filter = ref.watch(statsFilterProvider);
    final metric = ref.watch(mapMetricProvider);
    final range = _lastRange = rangeAsync.value ?? _lastRange;
    Widget body = const Center(child: CircularProgressIndicator());
    if (world.hasError || rangeAsync.hasError) {
      body = Center(child: Text(l10n.commonLoadError));
    } else if (range != null && world.hasValue) {
      final (:rows, :items) = watchOriginRows(
        ref,
        l10n,
        range,
        filter: filter,
        metric: metric,
      );
      if (rows.hasError) {
        body = Center(child: Text(l10n.commonLoadError));
      } else {
        final data = _rows(rows, range);
        if (data != null) {
          body = _body(
            context,
            world.requireValue,
            _rows.key!,
            data,
            items,
            metric,
          );
        }
      }
    }
    return Scaffold(
      appBar: AppBar(title: Text(l10n.mapTitle)),
      body: body,
      bottomNavigationBar: const StatsFiltersBar(withMetric: true),
    );
  }

  /// Caption, legend, the framed map (half the screen at least, never
  /// squeezing the list under [mapListMinHeight]) and the scrolling list.
  Widget _body(
    BuildContext context,
    WorldMap world,
    StatsRange range,
    OriginRows data,
    Map<String, CatalogItem> items,
    MapMetric metric,
  ) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final idByIso = {
      for (final i in items.values)
        if (i.builtInKey != null) i.builtInKey!: i.id,
    };
    final shades = data.shades(metric);
    // build() watches the filter, so reading it here stays current.
    final filterCount = ref.read(statsFilterProvider).count;
    final screen = MediaQuery.sizeOf(context);
    final target = math.max(
      screen.height * mapScreenShare,
      screen.width * world.height / world.width,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.m,
            Spacing.s,
            Spacing.m,
            Spacing.xs,
          ),
          child: Text(l10n.mapAttribution, style: muted),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.m),
          child: MapLegend(metric: metric),
        ),
        const SizedBox(height: Spacing.s),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              final map = Padding(
                padding: const EdgeInsets.symmetric(horizontal: Spacing.m),
                child: OriginsMap(
                  map: world,
                  shades: shades,
                  selected: _selected,
                  interactive: true,
                  hint: l10n.mapTapHint,
                  semanticLabel: (iso) => l10n.mapCountrySemantics(
                    catalogLabel(l10n, items[idByIso[iso]]!),
                    mapMetricText(l10n, metric, data.byIso[iso]!),
                  ),
                  onCountryTap: (iso) {
                    final id = idByIso[iso];
                    if (id != null && data.byIso.containsKey(iso)) {
                      _select(id, range, data, items);
                      return;
                    }
                    setState(() => _selected = iso);
                    snackOn(
                      ScaffoldMessenger.of(context),
                      l10n.mapNoBrewsFrom(mapCountryName(l10n, iso)),
                    );
                  },
                ),
              );
              final list = OriginList(
                data: data,
                items: items,
                metric: metric,
                shrinkWrap: box.maxHeight < 2 * mapListMinHeight,
                onTap: (id) => _select(id, range, data, items),
                onClearFilters: filterCount == 0
                    ? null
                    : () => ref
                          .read(statsFilterProvider.notifier)
                          .select(StatsFilter.none),
              );
              // Very large text: the header leaves no room for both, so map
              // and list scroll together.
              if (list.shrinkWrap) {
                return ListView(
                  children: [
                    SizedBox(height: target, child: map),
                    list,
                  ],
                );
              }
              return Column(
                children: [
                  SizedBox(
                    height: math.min(target, box.maxHeight - mapListMinHeight),
                    child: map,
                  ),
                  Expanded(child: list),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
