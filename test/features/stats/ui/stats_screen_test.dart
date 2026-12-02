@Timeout(Duration(seconds: 20))
library;

import 'package:coffee_diary/features/stats/ui/stats_screen.dart';
import 'package:coffee_diary/features/stats/ui/widgets/brew_time_card.dart';
import 'package:coffee_diary/features/stats/ui/widgets/stats_filters.dart';
import 'package:coffee_diary/features/stats/ui/widgets/summary_tiles.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/stats_ui.dart';

void main() {
  testWidgets('shows tiles and cards, 4 destinations, no FAB', (t) async {
    await openStats(t);
    expect(find.byType(NavigationDestination), findsNWidgets(4));
    expect(find.byType(SummaryTiles), findsOneWidget);
    expect(find.text('Coffee used'), findsOneWidget);
    expect(find.text('Consumption'), findsOneWidget);
    expect(find.text('12 months · Filters'), findsOneWidget);
    expect(find.byType(StatsFiltersBar), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('the cards follow a method filter', (t) async {
    await openStats(t);
    final card = find.byType(BrewTimeCard);
    await scrollStatsTo(t, card);
    expect(
      find.descendant(of: card, matching: find.text('Espresso')),
      findsOneWidget,
    );
    await applyFilter(t, 'Method', 'V60');
    expect(find.text('12 months · 1 filter'), findsOneWidget);
    await scrollStatsTo(t, card);
    expect(
      find.descendant(of: card, matching: find.text('Espresso')),
      findsNothing,
    );
    expect(
      find.descendant(of: card, matching: find.text('V60')),
      findsOneWidget,
    );
  });

  group('chart semantics', () {
    testWidgets('12 bars for 12 weeks and 12 months, n for All', (t) async {
      final handle = t.ensureSemantics();
      await openStats(t);
      expect(barLabels(t), hasLength(12)); // months12 is the default
      await applyFilter(t, 'Period', '12 weeks');
      expect(barLabels(t), hasLength(12));
      expect(barLabels(t).last, startsWith('Week of'));
      await applyFilter(t, 'Period', 'All');
      expect(barLabels(t), hasLength(11)); // Jan - Nov 2026, by month
      handle.dispose();
    });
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
