@Timeout(Duration(seconds: 20))
library;

import 'package:coffee_diary/core/equipment/waters_repository.dart';
import 'package:coffee_diary/features/stats/ui/stats_screen.dart';
import 'package:coffee_diary/features/stats/ui/widgets/brew_time_card.dart';
import 'package:coffee_diary/features/stats/ui/widgets/stats_filters.dart';
import 'package:coffee_diary/features/stats/ui/widgets/summary_tiles.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fixtures.dart';
import '../../../helpers/stats_ui.dart';
import '../../../helpers/test_db.dart';

void main() {
  testWidgets('shows tiles and cards, 4 destinations, only the small '
      'filters FAB, grey and unlabelled on the right', (t) async {
    await openStats(t);
    expect(find.byType(NavigationDestination), findsNWidgets(4));
    expect(find.byType(SummaryTiles), findsOneWidget);
    expect(find.text('Coffee used'), findsOneWidget);
    expect(find.text('Consumption'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.byTooltip('12m · Filters'), findsOneWidget);
    final fab = t.widget<FloatingActionButton>(
      find.byType(FloatingActionButton),
    );
    final scheme = Theme.of(t.element(find.byType(StatsScreen))).colorScheme;
    expect(fab.backgroundColor, scheme.surfaceContainerHighest);
    expect(
      find.descendant(
        of: find.byType(StatsFiltersButton),
        matching: find.byType(Text),
      ),
      findsNothing,
    );
    final rect = t.getRect(find.byType(FloatingActionButton));
    expect(rect.right, greaterThan(300)); // right-handed by default
    expect(rect.bottom, lessThan(t.getRect(find.byType(NavigationBar)).top));
  });

  testWidgets('the cards follow a method filter; the button turns coloured '
      'with a count', (t) async {
    await openStats(t);
    final card = find.byType(BrewTimeCard);
    await scrollStatsTo(t, card);
    expect(
      find.descendant(of: card, matching: find.text('Espresso')),
      findsOneWidget,
    );
    await applyFilter(t, 'Method', 'V60');
    expect(find.byTooltip('12m · 1 filter'), findsOneWidget);
    final scheme = Theme.of(t.element(find.byType(StatsScreen))).colorScheme;
    expect(
      t
          .widget<FloatingActionButton>(find.byType(FloatingActionButton))
          .backgroundColor,
      scheme.primaryContainer,
    );
    expect(
      find.descendant(
        of: find.byType(StatsFiltersButton),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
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

  testWidgets('the water filter shows once a brew has a water, not for an '
      'unused water alone; IT labels it "Acqua" (R9)', (t) async {
    final source = createTestDb();
    final waterId = (await WatersRepository(
      source,
    ).create(const WaterDraft(name: 'Panna'))).id;
    final db = await openStats(t, db: source, locale: const Locale('it'));
    await t.tap(find.byType(StatsFiltersButton));
    await t.pumpAndSettle();
    Finder inSheet(String text) => find.descendant(
      of: find.byType(StatsFiltersSheet),
      matching: find.text(text),
    );
    expect(inSheet('Acqua'), findsNothing);
    await Fixtures(db).brew(null, 15, waterId: waterId);
    await t.pumpAndSettle();
    expect(inSheet('Acqua'), findsOneWidget);
    // "Acqua" is the water picked, as on the brew form; the grams field
    // ("Grammi acqua") is never a filter (R9).
    expect(inSheet('Grammi acqua'), findsNothing);
  });

  group('chart semantics', () {
    testWidgets('bars per period: days, weeks, months; a period counts as '
        'a filter', (t) async {
      final handle = t.ensureSemantics();
      await openStats(t);
      expect(barLabels(t), hasLength(12)); // 12m is the default
      await applyFilter(t, 'Period', '1m');
      expect(barLabels(t), hasLength(30));
      expect(barLabels(t).last, startsWith('Wed, Nov 25'));
      expect(find.byTooltip('1m · 1 filter'), findsOneWidget);
      await applyFilter(t, 'Period', '3m');
      expect(barLabels(t), hasLength(13));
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
