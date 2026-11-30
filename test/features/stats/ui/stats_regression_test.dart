// Regression tests for Rita's M8 review findings.
import 'dart:async';

import 'package:coffee_diary/core/equipment/equipment_providers.dart';
import 'package:coffee_diary/features/stats/data/stats_models.dart';
import 'package:coffee_diary/features/stats/data/stats_period.dart';
import 'package:coffee_diary/features/stats/data/stats_repository.dart';
import 'package:coffee_diary/features/stats/ui/charts/bar_chart.dart';
import 'package:coffee_diary/features/stats/ui/charts/range_bar.dart';
import 'package:coffee_diary/features/stats/ui/stats_providers.dart';
import 'package:coffee_diary/features/stats/ui/stats_screen.dart';
import 'package:coffee_diary/features/stats/ui/widgets/consumption_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fixtures.dart';
import '../../../helpers/stats_ui.dart';
import '../../../helpers/test_db.dart';

/// A repository whose chosen streams fail.
class _Failing extends StatsRepository {
  _Failing(super.db, {this.totals = false, this.firstBrew = false});

  final bool totals;
  final bool firstBrew;

  @override
  Stream<GroupStat> watchTotals(StatsRange r) =>
      totals ? Stream.error(Exception('boom')) : super.watchTotals(r);

  @override
  Stream<DateTime?> watchFirstBrewAt() =>
      firstBrew ? Stream.error(Exception('boom')) : super.watchFirstBrewAt();
}

/// Three brews in the latest month: a peak of 3 (the old 2.5 gridline case).
Future<void> _threeBrews(Fixtures fx) async {
  final c = await fx.coffee();
  final l = await fx.lot(c);
  for (final day in [3, 10, 17]) {
    await fx.brew(l, 15, brewedAt: DateTime(2026, 11, day, 8).toUtc());
  }
}

Finder get _list => find
    .descendant(of: find.byType(StatsScreen), matching: find.byType(Scrollable))
    .first;

void main() {
  testWidgets('switching the period keeps scroll, group chip and metric', (
    t,
  ) async {
    await openStats(t);
    await t.tap(
      find.descendant(
        of: find.byType(ConsumptionCard),
        matching: find.text('Brews'),
      ),
    );
    await t.pumpAndSettle();
    await scrollStatsTo(t, find.text('Method'));
    await t.tap(find.text('Method'));
    await t.pumpAndSettle();
    await t.drag(_list, const Offset(0, -150));
    await t.pumpAndSettle();
    final before = statsScroll(t);
    expect(before, greaterThan(300));

    for (final period in ['12 weeks', 'All', '12 months']) {
      await t.tap(find.text(period));
      await t.pumpAndSettle();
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

  testWidgets('Brews gridlines are whole numbers', (t) async {
    await openStats(t, seed: _threeBrews);
    await t.tap(
      find.descendant(
        of: find.byType(ConsumptionCard),
        matching: find.text('Brews'),
      ),
    );
    await t.pumpAndSettle();
    final chart = t.widget<BarChart>(find.byType(BarChart));
    expect(chart.integer, isTrue);
    final peak = chart.values.reduce((a, b) => a > b ? a : b);
    expect(peak, 3);
    final max = niceCeil(peak, integer: true);
    for (final v in [0, max / 2, max]) {
      expect(v, v.roundToDouble());
    }
    // Grams keep the free scale.
    await t.tap(
      find.descendant(
        of: find.byType(ConsumptionCard),
        matching: find.text('Grams'),
      ),
    );
    await t.pumpAndSettle();
    expect(t.widget<BarChart>(find.byType(BarChart)).integer, isFalse);
  });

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

    testWidgets('first-brew stream error shows the load error', (t) async {
      final db = createTestDb();
      await openStats(
        t,
        db: db,
        overrides: [
          statsRepositoryProvider.overrideWithValue(
            _Failing(db, firstBrew: true),
          ),
        ],
      );
      expect(find.text('Couldn’t load this. Try again.'), findsOneWidget);
    });

    testWidgets('Italian load error', (t) async {
      final db = createTestDb();
      await openStats(
        t,
        db: db,
        locale: const Locale('it'),
        overrides: [
          statsRepositoryProvider.overrideWithValue(_Failing(db, totals: true)),
        ],
      );
      expect(find.text('Impossibile caricare. Riprova.'), findsOneWidget);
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

  testWidgets('without timed brews the hint shows once methods are known', (
    t,
  ) async {
    await openStats(
      t,
      seed: (fx) async {
        final c = await fx.coffee();
        final l = await fx.lot(c);
        await fx.brew(l, 15, brewedAt: DateTime(2026, 11, 3, 8).toUtc());
      },
    );
    await t.scrollUntilVisible(
      find.text('No timed brews in this period.'),
      200,
      scrollable: _list,
    );
    expect(find.byType(RangeBar), findsNothing);
  });
}
