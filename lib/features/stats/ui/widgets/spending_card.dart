import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/tokens.dart';
import '../../data/stats_models.dart';
import '../keep_last.dart';
import '../stats_format.dart';
import '../stats_providers.dart';
import 'stats_card.dart';

/// Spending: cost of the coffee brewed and bags bought; plain numbers, no
/// currency symbol (ST8).
class SpendingCard extends ConsumerStatefulWidget {
  /// Creates the card for [query].
  const SpendingCard({required this.query, super.key});

  /// The chosen period's range and filters.
  final StatsQuery query;

  @override
  ConsumerState<SpendingCard> createState() => _SpendingCardState();
}

class _SpendingCardState extends ConsumerState<SpendingCard> {
  final _totals = KeepLast<GroupStat, StatsQuery>();
  final _bags = KeepLast<BagsBought, StatsQuery>();

  @override
  Widget build(BuildContext context) {
    final query = widget.query;
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final totalsAsync = ref.watch(statsTotalsProvider(query));
    final bagsAsync = ref.watch(bagsBoughtProvider(query));
    if (totalsAsync.hasError || bagsAsync.hasError) {
      return StatsCard(
        title: l10n.statsSpendingTitle,
        emptyHint: l10n.commonLoadError,
        child: const SizedBox(),
      );
    }
    final totals = _totals(totalsAsync, query);
    final bags = _bags(bagsAsync, query);
    if (totals == null || bags == null) {
      return StatsCard(title: l10n.statsSpendingTitle, child: const SizedBox());
    }
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final big = theme.textTheme.titleLarge;
    final noPrices = totals.pricedBrews == 0 && bags.priced == 0;
    return StatsCard(
      title: l10n.statsSpendingTitle,
      emptyHint: noPrices ? l10n.statsNoPrices : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (totals.pricedBrews > 0) ...[
            Text(l10n.statsCostBrewed, style: muted),
            Text(formatAmount(locale, totals.cost), style: big),
            Text(
              l10n.statsCostPerBrew(
                formatAmount(locale, totals.cost / totals.pricedBrews),
              ),
              style: muted,
            ),
            if (totals.pricedBrews < totals.brews)
              Text(
                l10n.statsPricedShare(totals.pricedBrews, totals.brews),
                style: muted,
              ),
            const SizedBox(height: Spacing.m),
          ],
          Text(l10n.statsBagsBought, style: muted),
          Text(
            bags.priced > 0
                ? '${l10n.statsBagCount(bags.count)} · '
                      '${formatAmount(locale, bags.total)}'
                : l10n.statsBagCount(bags.count),
            style: big,
          ),
        ],
      ),
    );
  }
}
