import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/utils/numbers.dart';
import '../../data/stats_models.dart';
import '../../data/stats_providers.dart';
import '../keep_last.dart';
import 'stats_card.dart';

/// Cost per cup (R9): the average cost of a brew and the total spent on the
/// coffee brewed in the period, under every Stats filter. Brews without a
/// priced bag are left out and counted in a note. Plain numbers, no currency
/// symbol (ST8).
class CupCostCard extends ConsumerStatefulWidget {
  /// Creates the card for [query].
  const CupCostCard({required this.query, super.key});

  /// The chosen period's range and filters.
  final StatsQuery query;

  @override
  ConsumerState<CupCostCard> createState() => _CupCostCardState();
}

class _CupCostCardState extends ConsumerState<CupCostCard> {
  final _totals = KeepLast<GroupStat, StatsQuery>();

  @override
  Widget build(BuildContext context) {
    final query = widget.query;
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final async = ref.watch(statsTotalsProvider(query));
    if (async.hasError) {
      return StatsCard(
        title: l10n.statsCupCostTitle,
        emptyHint: l10n.commonLoadError,
        child: const SizedBox(),
      );
    }
    final totals = _totals(async, query);
    if (totals == null) {
      return StatsCard(title: l10n.statsCupCostTitle, child: const SizedBox());
    }
    final cost = CupCost.of(totals);
    final average = cost.average;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return StatsCard(
      title: l10n.statsCupCostTitle,
      emptyHint: average == null ? l10n.statsNoPrices : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (average != null)
            Text(
              formatAmount(locale, average),
              style: theme.textTheme.titleLarge,
            ),
          Text(
            l10n.statsCupCostTotal(formatAmount(locale, cost.total)),
            style: muted,
          ),
          if (cost.unpriced > 0)
            Text(l10n.statsCupCostUnpriced(cost.unpriced), style: muted),
        ],
      ),
    );
  }
}
