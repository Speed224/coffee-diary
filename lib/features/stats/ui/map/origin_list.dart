import 'package:material_ui/material_ui.dart';

import '../../../../core/catalog/catalog_labels.dart';
import '../../../../core/db/app_database.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/section_header.dart';
import '../../../../core/ui/tokens.dart';
import '../../data/origin_stats.dart';
import '../../data/stats_models.dart';
import '../origin_rows.dart';
import 'map_legend.dart';

/// The scrolling list under the origins map: countries (with their shade),
/// other origins and the unknown row, described by [metric].
class OriginList extends StatelessWidget {
  /// Creates the list of [data]; [items] names the rows.
  const OriginList({
    required this.data,
    required this.items,
    required this.metric,
    required this.onTap,
    this.shrinkWrap = false,
    this.onClearFilters,
    super.key,
  });

  /// Clears the map filters; non-null while any is active, so an empty list
  /// blames the filters (with this action) rather than the period.
  final VoidCallback? onClearFilters;

  /// Lays the rows out in full inside an outer scroll view (no own
  /// scrolling).
  final bool shrinkWrap;

  /// The rows.
  final OriginRows data;

  /// Origin items by id.
  final Map<String, CatalogItem> items;

  /// The metric that colours the map.
  final MapMetric metric;

  /// Called with the origin item id of a tapped row.
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    if (data.countries.isEmpty &&
        data.custom.isEmpty &&
        data.unknownBrews == 0) {
      final clear = onClearFilters;
      return ListView(
        shrinkWrap: shrinkWrap,
        primary: false,
        physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
        padding: const EdgeInsets.all(Spacing.m),
        children: [
          Text(
            clear == null ? l10n.statsPeriodEmpty : l10n.mapFiltersEmpty,
            textAlign: TextAlign.center,
          ),
          if (clear != null)
            Center(
              child: TextButton(
                onPressed: clear,
                child: Text(l10n.mapFiltersClear),
              ),
            ),
        ],
      );
    }
    Widget row(GroupStat r, {bool onMap = false}) {
      final shade = metric.shadeOf(r);
      final second = metric == MapMetric.brews
          ? l10n.mapCoffeeCount(r.coffees)
          : l10n.statsBrewCount(r.brews);
      return ListTile(
        title: Text(catalogLabel(l10n, items[r.key]!)),
        subtitle: Text('${mapMetricText(l10n, metric, r)} · $second'),
        trailing: onMap && shade > 0 ? MapScaleSwatch(shade: shade) : null,
        onTap: () => onTap(r.key!),
      );
    }

    return ListView(
      shrinkWrap: shrinkWrap,
      primary: false,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      children: [
        if (data.countries.isNotEmpty) ...[
          SectionHeader(l10n.mapCountries),
          for (final r in data.countries) row(r, onMap: true),
        ],
        if (data.custom.isNotEmpty) ...[
          SectionHeader(l10n.mapOtherOrigins),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.m),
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
    );
  }
}
