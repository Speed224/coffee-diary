import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/utils/numbers.dart';
import '../../data/stats_models.dart';
import '../../data/stats_providers.dart';
import '../keep_last.dart';
import 'stats_card.dart';

/// Spending: the bags bought in the period and what they cost; plain numbers,
/// no currency symbol (ST8). The coffee brewed is on `CupCostCard` (R9).
class SpendingCard extends ConsumerStatefulWidget {
  /// Creates the card for [query].
  const SpendingCard({required this.query, super.key});

  /// The chosen period's range and filters.
  final StatsQuery query;

  @override
  ConsumerState<SpendingCard> createState() => _SpendingCardState();
}

class _SpendingCardState extends ConsumerState<SpendingCard> {
  final _bags = KeepLast<BagsBought, StatsQuery>();

  @override
  Widget build(BuildContext context) {
    final query = widget.query;
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final bagsAsync = ref.watch(bagsBoughtProvider(query));
    if (bagsAsync.hasError) {
      return StatsCard(
        title: l10n.statsSpendingTitle,
        emptyHint: l10n.commonLoadError,
        child: const SizedBox(),
      );
    }
    final bags = _bags(bagsAsync, query);
    if (bags == null) {
      return StatsCard(title: l10n.statsSpendingTitle, child: const SizedBox());
    }
    final theme = Theme.of(context);
    return StatsCard(
      title: l10n.statsSpendingTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.statsBagsBought,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            bags.priced > 0
                ? '${l10n.statsBagCount(bags.count)} · '
                      '${formatAmount(locale, bags.total)}'
                : l10n.statsBagCount(bags.count),
            style: theme.textTheme.titleLarge,
          ),
        ],
      ),
    );
  }
}
