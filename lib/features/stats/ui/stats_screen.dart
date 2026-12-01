import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/tokens.dart';
import '../data/stats_models.dart';
import '../data/stats_period.dart';
import 'keep_last.dart';
import 'stats_format.dart';
import 'stats_providers.dart';
import 'widgets/average_card.dart';
import 'widgets/brew_time_card.dart';
import 'widgets/consumption_card.dart';
import 'widgets/origins_card.dart';
import 'widgets/spending_card.dart';
import 'widgets/stats_period_bar.dart';
import 'widgets/summary_tiles.dart';

/// The Stats tab: summary, consumption, best rated, brew time and spending
/// for the chosen period, with the period bar in the thumb zone.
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
      bottomNavigationBar: hasBrews ? const StatsPeriodBar() : null,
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
  final _last = KeepLast<GroupStat, StatsRange>();

  @override
  Widget build(BuildContext context) {
    final index = MaterialLocalizations.of(context).firstDayOfWeekIndex;
    final range = ref.watch(statsRangeProvider(index == 0 ? 7 : index));
    if (range.hasError) {
      return Center(child: Text(context.l10n.commonLoadError));
    }
    final r = range.value;
    if (r == null) return const Center(child: CircularProgressIndicator());
    final async = ref.watch(statsTotalsProvider(r));
    if (async.hasError) {
      return Center(child: Text(context.l10n.commonLoadError));
    }
    final totals = _last(async, r);
    if (totals == null) return const Center(child: CircularProgressIndicator());
    if (totals.brews == 0) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Spacing.xl),
          child: Text(context.l10n.statsPeriodEmpty),
        ),
      );
    }
    return ListView(
      // Keeps the Consumption card (chip state) built when scrolled away.
      scrollCacheExtent: const ScrollCacheExtent.pixels(1500),
      padding: const EdgeInsets.all(Spacing.m),
      children: [
        SummaryTiles(tiles: _tiles(context, totals)),
        const SizedBox(height: Spacing.m),
        ConsumptionCard(range: r),
        const SizedBox(height: Spacing.m),
        OriginsCard(range: r),
        const SizedBox(height: Spacing.m),
        AverageCard(range: r),
        const SizedBox(height: Spacing.m),
        BrewTimeCard(range: r),
        const SizedBox(height: Spacing.m),
        SpendingCard(range: r),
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
