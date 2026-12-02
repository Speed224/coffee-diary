// Regression tests for Rita's M8 review findings.
import 'dart:async';

import 'package:coffee_diary/core/equipment/equipment_providers.dart';
import 'package:coffee_diary/features/stats/data/stats_models.dart';
import 'package:coffee_diary/features/stats/data/stats_period.dart';
import 'package:coffee_diary/features/stats/data/stats_repository.dart';
import 'package:coffee_diary/features/stats/ui/charts/range_bar.dart';
import 'package:coffee_diary/features/stats/ui/stats_providers.dart';
import 'package:coffee_diary/features/stats/ui/stats_screen.dart';
import 'package:coffee_diary/features/stats/ui/widgets/consumption_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/stats_ui.dart';
import '../../../helpers/test_db.dart';

/// A repository whose chosen streams fail.
class _Failing extends StatsRepository {
  _Failing(super.db, {this.totals = false}) : firstBrew = false;

  final bool totals;
  final bool firstBrew;

  @override
  Stream<GroupStat> watchTotals(
    StatsRange r, {
    StatsFilter filter = StatsFilter.none,
  }) => totals
      ? Stream.error(Exception('boom'))
      : super.watchTotals(r, filter: filter);

  @override
  Stream<DateTime?> watchFirstBrewAt() =>
      firstBrew ? Stream.error(Exception('boom')) : super.watchFirstBrewAt();
}

Finder get _list => find
    .descendant(of: find.byType(StatsScreen), matching: find.byType(Scrollable))
    .first;

void main() {
  for (final scale in [1.0, 1.3]) {
    testWidgets('switching the period keeps scroll, group chip and metric '
        '(text scale $scale)', (t) async {
      await openStats(t, textScale: scale);
      final brews = find.descendant(
        of: find.byType(ConsumptionCard),
        matching: find.text('Brews'),
      );
      await scrollStatsTo(t, brews);
      await t.tap(brews);
      await t.pumpAndSettle();
      await scrollStatsTo(t, find.text('Method'));
      await t.tap(find.text('Method'));
      await t.pumpAndSettle();
      await t.drag(_list, const Offset(0, -150));
      await t.pumpAndSettle();
      final before = statsScroll(t);
      expect(before, greaterThan(300));

      for (final period in ['12 weeks', 'All', '12 months']) {
        await applyFilter(t, 'Period', period);
        expect(
          statsScroll(t),
          moreOrLessEquals(before, epsilon: 1),
          reason: period,
        );
        expect(chipSelected(t, 'Method'), isTrue, reason: period);
      }
      // The Consumption chips are far above the viewport: bring them back.
      await t.drag(_list, const Offset(0, 3000));
      await t.pumpAndSettle();
      expect(chipSelected(t, 'Brews'), isTrue);
      expect(t.takeException(), isNull);
    });
  }

  group('load errors', () {
    testWidgets('totals stream error shows the load error', (t) async {
      final db = createTestDb();
      await openStats(
        t,
        db: db,
        overrides: [
          statsRepositoryProvider.overrideWithValue(_Failing(db, totals: true)),
        ],
      );
      expect(find.text('Couldn’t load this. Try again.'), findsOneWidget);
      expect(find.byType(ConsumptionCard), findsNothing);
    });
  });

  testWidgets('no "No timed brews" hint while the methods load', (t) async {
    final db = createTestDb();
    final gate = Completer<void>();
    await openStats(
      t,
      db: db,
      overrides: [
        brewMethodsProvider.overrideWith((ref) async* {
          await gate.future;
          yield* ref.watch(methodsRepositoryProvider).watchAll();
        }),
      ],
    );
    await t.scrollUntilVisible(find.text('Brew time'), 200, scrollable: _list);
    expect(find.text('No timed brews in this period.'), findsNothing);
    expect(find.byType(RangeBar), findsNothing);
    gate.complete();
    await t.pumpAndSettle();
    expect(find.text('No timed brews in this period.'), findsNothing);
    expect(find.byType(RangeBar), findsWidgets);
  });
}
