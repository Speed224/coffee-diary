import 'package:coffee_diary/features/stats/ui/widgets/ranking_row.dart';
import 'package:coffee_diary/features/stock/ui/coffee_detail_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/fixtures.dart';
import '../../../helpers/stats_ui.dart';

/// Seven coffees, each with one rated brew in November 2026.
Future<void> _sevenCoffees(Fixtures fx) async {
  for (var i = 0; i < 7; i++) {
    final c = await fx.coffee(name: 'Coffee $i');
    final l = await fx.lot(c);
    final id = await fx.brew(
      l,
      15,
      brewedAt: DateTime(2026, 11, 10, 8).toUtc(),
    );
    await fx.rating(id, 3 + i);
  }
}

/// One brew from a bag without a price.
Future<void> _noPrices(Fixtures fx) async {
  final c = await fx.coffee();
  final l = await fx.lot(c);
  await fx.brew(l, 15, brewedAt: DateTime(2026, 11, 10, 8).toUtc());
}

Finder get _rows => find.byType(RankingRow);

void main() {
  testWidgets('top 5 rows, Show all (N) expands and Show less collapses', (
    t,
  ) async {
    await openStats(t, seed: _sevenCoffees);
    await scrollStatsTo(t, find.text('Show all (7)'));
    expect(_rows, findsNWidgets(5));
    // Best first: Coffee 6 (score 9) leads, the two lowest are hidden.
    expect(find.text('Coffee 6'), findsOneWidget);
    expect(find.text('Coffee 0'), findsNothing);
    await t.tap(find.text('Show all (7)'));
    await t.pumpAndSettle();
    expect(_rows, findsNWidgets(7));
    expect(find.text('Show less'), findsOneWidget);
    await t.tap(find.text('Show less'));
    await t.pumpAndSettle();
    expect(_rows, findsNWidgets(5));
    expect(find.text('Show all (7)'), findsOneWidget);
  });

  testWidgets('Show all is absent with 5 rows or fewer', (t) async {
    await openStats(t);
    await scrollStatsTo(t, find.text('Average score'));
    expect(find.textContaining('Show all'), findsNothing);
  });

  testWidgets('group chips regroup the ranking', (t) async {
    await openStats(t);
    await scrollStatsTo(t, find.text('Method'));
    expect(chipSelected(t, 'Coffee'), isTrue);
    expect(find.text('No bag'), findsOneWidget); // the bag-less brews
    await t.tap(find.text('Method'));
    await t.pumpAndSettle();
    expect(chipSelected(t, 'Method'), isTrue);
    expect(find.text('Kenya AA'), findsNothing);
    expect(find.text('No bag'), findsNothing);
    await t.tap(find.text('Roaster'));
    await t.pumpAndSettle();
    // "Rossi" and "rossi" are one roaster; no roaster or no bag is "Not set".
    expect(find.text('Rossi'), findsOneWidget);
    expect(find.text('rossi'), findsNothing);
    expect(find.text('Not set'), findsOneWidget);
  });

  testWidgets('a coffee row opens the coffee detail', (t) async {
    await openStats(t);
    await scrollStatsTo(t, find.text('Kenya AA'));
    await t.tap(find.text('Kenya AA'));
    await t.pumpAndSettle();
    expect(find.byType(CoffeeDetailScreen), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(CoffeeDetailScreen),
        matching: find.text('Kenya AA'),
      ),
      findsWidgets,
    );
  });

  testWidgets('a method row is not tappable', (t) async {
    await openStats(t);
    await scrollStatsTo(t, find.text('Method'));
    await t.tap(find.text('Method'));
    await t.pumpAndSettle();
    final row = t.widget<RankingRow>(_rows.first);
    expect(row.onTap, isNull);
  });

  testWidgets('no prices: one hint instead of costs, no Cost tile', (t) async {
    await openStats(t, seed: _noPrices);
    expect(find.text('Cost'), findsNothing);
    await scrollStatsTo(t, find.text('Add a price to your bags to see costs.'));
    expect(find.text('Coffee brewed'), findsNothing);
  });

  testWidgets('with prices: costs and the priced share', (t) async {
    await openStats(t);
    expect(find.text('Cost'), findsOneWidget);
    await scrollStatsTo(t, find.text('Coffee brewed'));
    expect(
      find.textContaining('of 44 brews have a priced bag'),
      findsOneWidget,
    );
    expect(find.text('Add a price to your bags to see costs.'), findsNothing);
  });

  testWidgets('Italian: ranking and spending texts', (t) async {
    await openStats(t, locale: const Locale('it'), seed: _noPrices);
    await scrollStatsTo(
      t,
      find.text('Aggiungi un prezzo ai sacchetti per vedere i costi.'),
    );
  });
}
