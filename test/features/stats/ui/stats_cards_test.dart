import 'package:coffee_diary/features/stats/ui/widgets/ranking_row.dart';
import 'package:coffee_diary/features/stock/ui/coffee_detail_screen.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
