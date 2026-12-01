import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/database_provider.dart';
import '../../../core/utils/clock.dart';
import '../data/stats_models.dart';
import '../data/stats_period.dart';
import '../data/stats_repository.dart';
import '../data/world_map.dart';

/// The stats repository on the app database.
final statsRepositoryProvider = Provider<StatsRepository>(
  (ref) => StatsRepository(ref.watch(appDatabaseProvider)),
);

/// The chosen period, in memory only; shared with the origins map (ST2).
class StatsPeriodController extends Notifier<StatsPeriod> {
  @override
  StatsPeriod build() => StatsPeriod.months12;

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

/// Totals of a range (always one row).
final statsTotalsProvider = StreamProvider.autoDispose
    .family<GroupStat, StatsRange>(
      (ref, range) => ref.watch(statsRepositoryProvider).watchTotals(range),
    );

/// Brews and grams per bucket.
final consumptionProvider = StreamProvider.autoDispose
    .family<List<BucketStat>, StatsRange>(
      (ref, range) =>
          ref.watch(statsRepositoryProvider).watchConsumption(range),
    );

/// Group aggregates of a range (M10 passes [originId]).
final groupStatsProvider = StreamProvider.autoDispose
    .family<
      List<GroupStat>,
      ({StatsGroup group, StatsRange range, String? originId})
    >(
      (ref, q) => ref
          .watch(statsRepositoryProvider)
          .watchGroups(q.group, q.range, originId: q.originId),
    );

/// Brew-time quartiles per method.
final brewTimesProvider = StreamProvider.autoDispose
    .family<List<TimeStat>, StatsRange>(
      (ref, range) => ref.watch(statsRepositoryProvider).watchBrewTimes(range),
    );

/// Bags bought in a range.
final bagsBoughtProvider = StreamProvider.autoDispose
    .family<BagsBought, StatsRange>(
      (ref, range) => ref.watch(statsRepositoryProvider).watchBagsBought(range),
    );

/// The decoded world map; decoded once per app run.
final worldMapProvider = FutureProvider<WorldMap>(
  (ref) async => WorldMap.decode(await rootBundle.load(worldMapAsset)),
);
