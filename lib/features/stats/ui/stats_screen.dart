import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/settings/settings_providers.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/tokens.dart';
import '../../../core/utils/mass_format.dart';
import '../../../core/utils/numbers.dart';
import '../data/stats_models.dart';
import 'keep_last.dart';
import 'stats_format.dart';
import 'stats_providers.dart';
import 'widgets/average_card.dart';
import 'widgets/brew_time_card.dart';
import 'widgets/consumption_card.dart';
import 'widgets/cup_cost_card.dart';
import 'widgets/origins_card.dart';
import 'widgets/spending_card.dart';
import 'widgets/stats_filters.dart';
import 'widgets/summary_tiles.dart';
import 'widgets/year_review_card.dart';

/// The Stats tab: summary, consumption, best rated, brew time and spending
/// for the chosen period and filters, with the small floating filters button
/// in the thumb zone (handed side).
class StatsScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // A day may have passed while the app was in the background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(statsRangeProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final first = ref.watch(firstBrewAtProvider);
    final hasBrews = first.value != null;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.statsTitle)),
      body: switch (first) {
        AsyncError() => Center(child: Text(l10n.commonLoadError)),
        AsyncData(value: null) => EmptyState(
          icon: Icons.insights_outlined,
          title: l10n.statsEmptyTitle,
          message: l10n.statsEmptyMessage,
        ),
        AsyncData() => const _StatsBody(),
        _ => const Center(child: CircularProgressIndicator()),
      },
      floatingActionButton: hasBrews ? const StatsFiltersButton() : null,
      floatingActionButtonLocation: ref.watch(handednessProvider).fabLocation,
    );
  }
}

class _StatsBody extends ConsumerStatefulWidget {
  const _StatsBody();

  @override
  ConsumerState<_StatsBody> createState() => _StatsBodyState();
}

class _StatsBodyState extends ConsumerState<_StatsBody> {
  // Totals of the previous period, shown while the new one loads so the list
  // (scroll, chips, "Show all") is not remounted.
  final _last = KeepLast<GroupStat, StatsQuery>();

  @override
  Widget build(BuildContext context) {
    final range = watchStatsRange(ref, context);
    if (range.hasError) {
      return Center(child: Text(context.l10n.commonLoadError));
    }
    final r = range.value;
    if (r == null) return const Center(child: CircularProgressIndicator());
    final filter = ref.watch(statsFilterProvider);
    final q = (range: r, filter: filter);
    final async = ref.watch(statsTotalsProvider(q));
    if (async.hasError) {
      return Center(child: Text(context.l10n.commonLoadError));
    }
    final totals = _last(async, q);
    if (totals == null) return const Center(child: CircularProgressIndicator());
    if (totals.brews == 0) {
      final l10n = context.l10n;
      // Empty because of the user's filters: say so and offer to clear them.
      // The year card ignores the filters (BT30), so it stays.
      final message = Center(
        child: Padding(
          padding: const EdgeInsets.all(Spacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: Spacing.m,
            children: [
              Text(
                filter.count == 0
                    ? l10n.statsPeriodEmpty
                    : l10n.mapFiltersEmpty,
                textAlign: TextAlign.center,
              ),
              if (filter.count > 0)
                TextButton(
                  onPressed: () => ref
                      .read(statsFilterProvider.notifier)
                      .select(StatsFilter.none),
                  child: Text(l10n.mapFiltersClear),
                ),
            ],
          ),
        ),
      );
      return Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(Spacing.m, Spacing.m, Spacing.m, 0),
            child: YearReviewCard(),
          ),
          Expanded(child: message),
        ],
      );
    }
    return ListView(
      // The last card ends above the floating filters button.
      padding: const EdgeInsets.fromLTRB(
        Spacing.m,
        Spacing.m,
        Spacing.m,
        Sizes.smallFabClearance,
      ),
      children: [
        const YearReviewCard(),
        SummaryTiles(tiles: _tiles(context, totals)),
        const SizedBox(height: Spacing.m),
        ConsumptionCard(query: q),
        const SizedBox(height: Spacing.m),
        OriginsCard(query: q),
        const SizedBox(height: Spacing.m),
        AverageCard(query: q),
        const SizedBox(height: Spacing.m),
        BrewTimeCard(query: q),
        const SizedBox(height: Spacing.m),
        CupCostCard(query: q),
        const SizedBox(height: Spacing.m),
        SpendingCard(query: q),
      ],
    );
  }

  List<SummaryTile> _tiles(BuildContext context, GroupStat t) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final average = t.averageOverall;
    return [
      SummaryTile(
        label: l10n.statsTileBrews,
        value: formatCount(locale, t.brews),
      ),
      SummaryTile(
        label: l10n.statsTileCoffeeUsed,
        value: formatMass(l10n, t.grams),
      ),
      SummaryTile(
        label: l10n.statsTileAverage,
        value: average == null ? statsNoValue : formatScore(locale, average),
        detail: t.rated > 0 ? l10n.statsRatedCount(t.rated) : null,
      ),
      if (t.pricedBrews > 0)
        SummaryTile(
          label: l10n.statsTileCost,
          value: formatAmount(locale, t.cost),
        ),
    ];
  }
}
