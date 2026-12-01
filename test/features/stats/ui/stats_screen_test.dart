@Timeout(Duration(seconds: 20))
library;

import 'package:coffee_diary/features/stats/ui/charts/bar_chart.dart';
import 'package:coffee_diary/features/stats/ui/stats_screen.dart';
import 'package:coffee_diary/features/stats/ui/widgets/consumption_card.dart';
import 'package:coffee_diary/features/stats/ui/widgets/stats_period_bar.dart';
import 'package:coffee_diary/features/stats/ui/widgets/summary_tiles.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/stats_ui.dart';

void main() {
  testWidgets('no brews: empty state, no period bar, no FAB', (t) async {
    await openStats(t, seed: (_) async {});
    expect(find.text('No statistics yet'), findsOneWidget);
    expect(find.text('Log a brew to see your statistics.'), findsOneWidget);
    expect(find.byType(StatsPeriodBar), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('shows tiles and cards, 4 destinations, no FAB', (t) async {
    await openStats(t);
    expect(find.byType(NavigationDestination), findsNWidgets(4));
    expect(find.byType(SummaryTiles), findsOneWidget);
    expect(find.text('Coffee used'), findsOneWidget);
    expect(find.text('Consumption'), findsOneWidget);
    expect(find.byType(StatsPeriodBar), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  group('chart semantics', () {
    testWidgets('12 bars for 12 weeks and 12 months, n for All', (t) async {
      final handle = t.ensureSemantics();
      await openStats(t);
      expect(barLabels(t), hasLength(12)); // months12 is the default
      await t.tap(find.text('12 weeks'));
      await t.pumpAndSettle();
      expect(barLabels(t), hasLength(12));
      expect(barLabels(t).last, startsWith('Week of'));
      await t.tap(find.text('All'));
      await t.pumpAndSettle();
      expect(barLabels(t), hasLength(11)); // Jan - Nov 2026, by month
      handle.dispose();
    });
  });

  testWidgets('the Grams / Brews switch changes the chart values', (t) async {
    await openStats(t);
    final card = find.byType(ConsumptionCard);
    expect(chipSelected(t, 'Grams'), isTrue);
    await t.tap(find.descendant(of: card, matching: find.text('Brews')));
    await t.pumpAndSettle();
    expect(chipSelected(t, 'Brews'), isTrue);
    expect(chipSelected(t, 'Grams'), isFalse);
    expect(t.takeException(), isNull);
    final chart = t.widget<BarChart>(find.byType(BarChart));
    // Four brews a month (days 3, 10, 17, 24; "now" is 25 Nov): counts, not
    // grams.
    expect(chart.values.every((v) => v == v.roundToDouble()), isTrue);
    expect(chart.values.last, 4);
  });

  group('looks', () {
    for (final locale in const [Locale('it')]) {
      for (final mode in const [ThemeMode.dark]) {
        testWidgets(
          '${locale.languageCode} ${mode.name} at text scale 1.3: no overflow',
          (t) async {
            await openStats(t, locale: locale, themeMode: mode, textScale: 1.3);
            final list = find.descendant(
              of: find.byType(StatsScreen),
              matching: find.byType(Scrollable),
            );
            for (var i = 0; i < 12; i++) {
              expect(t.takeException(), isNull, reason: 'step $i');
              await t.drag(list, const Offset(0, -300));
              await t.pumpAndSettle();
            }
            expect(t.takeException(), isNull);
            expect(statsScroll(t), greaterThan(500)); // it did scroll
          },
        );
      }
    }
  });
}
