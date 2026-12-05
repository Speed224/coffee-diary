import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:material_ui/material_ui.dart';

import '../../../core/db/database_provider.dart';
import '../../../core/utils/clock.dart';
import '../data/origin_stats.dart';
import '../data/stats_models.dart';
import '../data/stats_period.dart';
import '../data/stats_repository.dart';
import '../data/world_map.dart';
import '../data/year_review.dart';

/// The stats repository on the app database.
final statsRepositoryProvider = Provider<StatsRepository>(
  (ref) => StatsRepository(ref.watch(appDatabaseProvider)),
);

/// The chosen period, in memory only; shared with the origins map (ST2).
class StatsPeriodController extends Notifier<StatsPeriod> {
  @override
  StatsPeriod build() => StatsPeriod.initial;

  /// Chooses [period].
  void select(StatsPeriod period) => state = period;
}

/// The chosen [StatsPeriod]; forgotten when the app closes.
final statsPeriodProvider =
    NotifierProvider<StatsPeriodController, StatsPeriod>(
      StatsPeriodController.new,
    );

/// The Consumption card's metric chip; kept while the card is unmounted.
class StatsMetricController extends Notifier<StatsMetric> {
  @override
  StatsMetric build() => StatsMetric.grams;

  /// Chooses [metric].
  void select(StatsMetric metric) => state = metric;
}

/// The chosen Consumption [StatsMetric]; forgotten when the app closes.
final statsMetricProvider =
    NotifierProvider<StatsMetricController, StatsMetric>(
      StatsMetricController.new,
    );

/// The Average card's group chip; kept while the card is unmounted.
class StatsGroupController extends Notifier<StatsGroup> {
  @override
  StatsGroup build() => StatsGroup.coffee;

  /// Chooses [group].
  void select(StatsGroup group) => state = group;
}

/// The chosen Average [StatsGroup]; forgotten when the app closes.
final statsGroupProvider = NotifierProvider<StatsGroupController, StatsGroup>(
  StatsGroupController.new,
);

/// The time of the oldest brew; null while there is none.
final firstBrewAtProvider = StreamProvider<DateTime?>(
  (ref) => ref.watch(statsRepositoryProvider).watchFirstBrewAt(),
);

/// The bucket edges of the chosen period; the key is the first day of the
/// week as a `DateTime.weekday`.
///
/// Loading only while `all` waits for the first brew time; data null when
/// there is no brew. Reads the clock once per build; invalidate on resume.
final statsRangeProvider = Provider.autoDispose
    .family<AsyncValue<StatsRange?>, int>((ref, firstDayOfWeek) {
      final period = ref.watch(statsPeriodProvider);
      final now = ref.read(nowProvider)();
      if (period != StatsPeriod.all) {
        return AsyncData(
          statsRange(period, now: now, firstDayOfWeek: firstDayOfWeek),
        );
      }
      return ref
          .watch(firstBrewAtProvider)
          .whenData(
            (first) => statsRange(
              period,
              now: now,
              firstDayOfWeek: firstDayOfWeek,
              firstBrewAt: first,
            ),
          );
    });

/// Watches [statsRangeProvider] for the locale's first day of the week.
AsyncValue<StatsRange?> watchStatsRange(WidgetRef ref, BuildContext context) {
  final index = MaterialLocalizations.of(context).firstDayOfWeekIndex;
  return ref.watch(statsRangeProvider(index == 0 ? 7 : index));
}

/// What a stats card shows: the chosen period's range and the filters.
typedef StatsQuery = ({StatsRange range, StatsFilter filter});

/// The filters of the Stats tab and the origins map (method, roaster,
/// process), in memory only; shared like [statsPeriodProvider].
class StatsFilterController extends Notifier<StatsFilter> {
  @override
  StatsFilter build() => StatsFilter.none;

  /// Applies [filter].
  void select(StatsFilter filter) => state = filter;
}

/// The chosen [StatsFilter]; forgotten when the app closes.
final statsFilterProvider =
    NotifierProvider<StatsFilterController, StatsFilter>(
      StatsFilterController.new,
    );

/// Totals of a query (always one row).
final statsTotalsProvider = StreamProvider.autoDispose
    .family<GroupStat, StatsQuery>(
      (ref, q) => ref
          .watch(statsRepositoryProvider)
          .watchTotals(q.range, filter: q.filter),
    );

/// Brews and grams per bucket.
final consumptionProvider = StreamProvider.autoDispose
    .family<List<BucketStat>, StatsQuery>(
      (ref, q) => ref
          .watch(statsRepositoryProvider)
          .watchConsumption(q.range, filter: q.filter),
    );

/// Group aggregates of a range, narrowed by a [StatsFilter].
final groupStatsProvider = StreamProvider.autoDispose
    .family<
      List<GroupStat>,
      ({StatsGroup group, StatsRange range, StatsFilter filter})
    >(
      (ref, q) => ref
          .watch(statsRepositoryProvider)
          .watchGroups(q.group, q.range, filter: q.filter),
    );

/// What colours the origins map, in memory only (period and filters are the
/// shared [statsPeriodProvider] and [statsFilterProvider]).
class MapMetricController extends Notifier<MapMetric> {
  @override
  MapMetric build() => MapMetric.brews;

  /// Colours the map by [metric].
  void select(MapMetric metric) => state = metric;
}

/// The chosen [MapMetric]; forgotten when the app closes.
final mapMetricProvider = NotifierProvider<MapMetricController, MapMetric>(
  MapMetricController.new,
);

/// Brew-time quartiles per method.
final brewTimesProvider = StreamProvider.autoDispose
    .family<List<TimeStat>, StatsQuery>(
      (ref, q) => ref
          .watch(statsRepositoryProvider)
          .watchBrewTimes(q.range, filter: q.filter),
    );

/// Bags bought in a range (the method filter does not apply to bags).
final bagsBoughtProvider = StreamProvider.autoDispose
    .family<BagsBought, StatsQuery>(
      (ref, q) => ref
          .watch(statsRepositoryProvider)
          .watchBagsBought(q.range, filter: q.filter),
    );

/// The years the year in review offers, newest first (BT28): only years
/// with at least one brew; empty without brews. Reads the clock once per
/// build.
final reviewYearsProvider = StreamProvider.autoDispose<List<int>>((ref) {
  final now = ref.read(nowProvider)();
  return ref
      .watch(statsRepositoryProvider)
      .watchYearsWithBrews(lastReviewYear(now));
});

/// The year in review of a calendar year: the existing Stats queries over
/// that year with no filters, so the Stats tab's period and filters do not
/// apply (BT30). Loading until every query answered.
final yearReviewProvider = Provider.autoDispose
    .family<AsyncValue<YearReview>, int>((ref, year) {
      final q = (range: yearRange(year), filter: StatsFilter.none);
      AsyncValue<List<GroupStat>> groups(StatsGroup g) => ref.watch(
        groupStatsProvider((group: g, range: q.range, filter: q.filter)),
      );
      final totals = ref.watch(statsTotalsProvider(q));
      final methods = groups(StatsGroup.method);
      final coffees = groups(StatsGroup.coffee);
      final origins = groups(StatsGroup.origin);
      final roasters = groups(StatsGroup.roaster);
      final months = ref.watch(consumptionProvider(q));
      final all = <AsyncValue<Object?>>[
        totals,
        methods,
        coffees,
        origins,
        roasters,
        months,
      ];
      for (final a in all) {
        if (a.hasError) {
          return AsyncError(a.error!, a.stackTrace ?? StackTrace.empty);
        }
      }
      if (all.any((a) => !a.hasValue)) return const AsyncLoading();
      return AsyncData(
        YearReview.from(
          year: year,
          totals: totals.requireValue,
          methods: methods.requireValue,
          coffees: coffees.requireValue,
          origins: origins.requireValue,
          roasters: roasters.requireValue,
          months: months.requireValue,
        ),
      );
    });

/// The decoded world map; decoded once per app run.
final worldMapProvider = FutureProvider<WorldMap>(
  (ref) async => WorldMap.decode(await rootBundle.load(worldMapAsset)),
);

/// The Stats choices held in memory (period, metric, grouping, filters, map
/// colouring); a local reset forgets them (ADR-0041).
final List<ProviderOrFamily> statsSessionProviders = [
  statsPeriodProvider,
  statsMetricProvider,
  statsGroupProvider,
  statsFilterProvider,
  mapMetricProvider,
];
