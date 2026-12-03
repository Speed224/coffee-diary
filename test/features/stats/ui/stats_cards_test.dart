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

/// Two 15 g brews of a coffee at 80 per kg (1.20 each) and one without a
/// bag, in November 2026.
Future<void> _pricedBrews(Fixtures fx) async {
  // 250 g at 20 = 80 per kg.
  final priced = await fx.lot(await fx.coffee(name: 'A'), price: 20);
  for (final day in [10, 11]) {
    await fx.brew(priced, 15, brewedAt: DateTime(2026, 11, day, 8).toUtc());
  }
  await fx.brew(null, 15, brewedAt: DateTime(2026, 11, 12, 8).toUtc());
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

  testWidgets('cost per cup: average, total, brews without price (R9)', (
    t,
  ) async {
    await openStats(t, locale: const Locale('it'), seed: _pricedBrews);
    final total = find.text('Caffè estratto in totale: 2,40');
    await scrollStatsTo(t, total);
    expect(find.text('Costo per tazza'), findsOneWidget);
    expect(find.text('1,20'), findsOneWidget);
    expect(total, findsOneWidget);
    expect(find.text('1 estrazione senza prezzo'), findsOneWidget);
  });

  testWidgets('cost per cup in English', (t) async {
    await openStats(t, seed: _pricedBrews);
    final total = find.text('Brewed coffee in total: 2.40');
    await scrollStatsTo(t, total);
    expect(find.text('Cost per cup'), findsOneWidget);
    expect(find.text('1 brew without price'), findsOneWidget);
  });
}
