import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/catalog/catalog_labels.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/choice_sheet.dart';
import '../../../core/ui/section_header.dart';
import '../../../core/ui/snack.dart';
import '../../../core/ui/tokens.dart';
import '../data/origin_stats.dart';
import '../data/stats_models.dart';
import '../data/stats_period.dart';
import '../data/stats_repository.dart';
import '../data/world_map.dart';
import 'keep_last.dart';
import 'map/map_legend.dart';
import 'map/origins_map.dart';
import 'origin_rows.dart';
import 'stats_format.dart';
import 'stats_providers.dart';
import 'widgets/stats_period_bar.dart';

/// Full-screen origins map: shaded countries, the same period bar as the
/// Stats tab, and the countries listed under the map (the accessible way to
/// read it). Tapping a country or row lists its coffees in a sheet.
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
      originId: itemId,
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
    final range = _lastRange = rangeAsync.value ?? _lastRange;
    Widget body = const Center(child: CircularProgressIndicator());
    if (world.hasError || rangeAsync.hasError) {
      body = Center(child: Text(l10n.commonLoadError));
    } else if (range != null && world.hasValue) {
      final (:rows, :items) = watchOriginRows(ref, l10n, range);
      if (rows.hasError) {
        body = Center(child: Text(l10n.commonLoadError));
      } else {
        final data = _rows(rows, range);
        if (data != null) {
          body = _body(context, world.requireValue, _rows.key!, data, items);
        }
      }
    }
    return Scaffold(
      appBar: AppBar(title: Text(l10n.mapTitle)),
      body: body,
      bottomNavigationBar: const SafeArea(child: StatsPeriodBar()),
    );
  }

  Widget _body(
    BuildContext context,
    WorldMap world,
    StatsRange range,
    OriginRows data,
    Map<String, CatalogItem> items,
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
    final empty =
        data.countries.isEmpty && data.custom.isEmpty && data.unknownBrews == 0;
    Widget row(GroupStat r, {bool onMap = false}) => ListTile(
      title: Text(catalogLabel(l10n, items[r.key]!)),
      subtitle: Text(
        '${l10n.statsBrewCount(r.brews)} · ${l10n.mapCoffeeCount(r.coffees)}',
      ),
      trailing: onMap ? MapScaleSwatch(shade: mapScaleClass(r.brews)) : null,
      onTap: () => _select(r.key!, range, data, items),
    );
    return Column(
      children: [
        OriginsMap(
          map: world,
          brewsByIso: data.brewsByIso,
          selected: _selected,
          interactive: true,
          semanticLabel: (iso) => l10n.mapCountrySemantics(
            catalogLabel(l10n, items[idByIso[iso]]!),
            l10n.statsBrewCount(data.brewsByIso[iso] ?? 0),
          ),
          onCountryTap: (iso) {
            final id = idByIso[iso];
            if (id != null) _select(id, range, data, items);
          },
        ),
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: Spacing.m),
                sliver: SliverList.list(
                  children: [
                    const MapLegend(),
                    const SizedBox(height: Spacing.xs),
                    Text(l10n.mapAttribution, style: muted),
                  ],
                ),
              ),
              if (empty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: Text(l10n.statsPeriodEmpty)),
                )
              else
                SliverList.list(
                  children: [
                    if (data.countries.isNotEmpty) ...[
                      SectionHeader(l10n.mapCountries),
                      for (final r in data.countries) row(r, onMap: true),
                    ],
                    if (data.custom.isNotEmpty) ...[
                      SectionHeader(l10n.mapOtherOrigins),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Spacing.m,
                        ),
                        child: Text(l10n.mapOtherOriginsHint, style: muted),
                      ),
                      for (final r in data.custom) row(r),
                    ],
                    if (data.unknownBrews > 0)
                      ListTile(
                        title: Text(l10n.mapUnknownOrigin),
                        subtitle: Text(l10n.statsBrewCount(data.unknownBrews)),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}
