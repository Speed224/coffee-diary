import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/routes.dart';
import '../../../../core/catalog/catalog_kind.dart';
import '../../../../core/catalog/catalog_providers.dart';
import '../../../../core/equipment/equipment_providers.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/chips_field.dart';
import '../../../../core/ui/handed.dart';
import '../../../../core/utils/numbers.dart';
import '../../data/stats_models.dart';
import '../../data/stats_providers.dart';
import '../../data/stats_repository.dart';
import '../keep_last.dart';
import '../stats_format.dart';
import 'ranking_row.dart';
import 'stats_card.dart';

/// Best rated: average score per coffee, method, origin or roaster, best
/// first; top five, then "Show all" (ST6).
class AverageCard extends ConsumerStatefulWidget {
  /// Creates the card for [query].
  const AverageCard({required this.query, super.key});

  /// The chosen period's range and filters.
  final StatsQuery query;

  @override
  ConsumerState<AverageCard> createState() => _AverageCardState();
}

class _AverageCardState extends ConsumerState<AverageCard> {
  static const _topCount = 5;

  bool _expanded = false;
  final _rows = KeepLast<List<GroupStat>, StatsQuery>();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final group = ref.watch(statsGroupProvider);
    final locale = Localizations.localeOf(context).toString();
    final methods = ref.watch(brewMethodsProvider).value ?? const [];
    final origins =
        ref.watch(catalogItemsProvider(CatalogKind.origin)).value ?? const [];
    final rows = _rows(
      ref.watch(
        groupStatsProvider((
          group: group,
          range: widget.query.range,
          filter: widget.query.filter,
        )),
      ),
      widget.query,
    );
    String nameOf(GroupStat s) =>
        groupLabel(l10n, group, s, methods: methods, origins: origins);
    final ranked = rankByAverage(rows ?? const [], nameOf);
    final shown = _expanded ? ranked : ranked.take(_topCount).toList();
    return StatsCard(
      title: l10n.statsAverageTitle,
      emptyHint: rows != null && ranked.isEmpty ? l10n.statsNoRatings : null,
      header: ChipsField<StatsGroup>(
        label: l10n.statsGroupBy,
        options: StatsGroup.values,
        selected: {group},
        labelOf: (g) => l10n.statsGroup(g.name),
        onChanged: (s) {
          ref.read(statsGroupProvider.notifier).select(s.first);
          setState(() => _expanded = false);
        },
      ),
      child: Column(
        children: [
          for (final s in shown)
            RankingRow(
              label: nameOf(s),
              detail: s.detail,
              fraction: s.averageOverall! / 10,
              value: formatOneDecimal(locale, s.averageOverall!),
              caption: l10n.statsRatedCount(s.rated),
              onTap: group.opensCoffee && s.key != null
                  ? () => context.push(AppRoutes.coffee(s.key!))
                  : null,
            ),
          if (ranked.length > _topCount)
            HandedAlign(
              child: TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                child: Text(
                  _expanded
                      ? l10n.statsShowLess
                      : l10n.statsShowAll(ranked.length),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
