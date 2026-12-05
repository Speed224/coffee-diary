import 'package:coffee_diary/core/ui/favorite_star.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/equipment_ui.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

// R19: favourite coffee, end to end (detail toggle -> Stock star and filter).
void main() {
  testWidgets('star in the detail, then the Stock star and Favourites filter', (
    tester,
  ) async {
    useTallView(tester);
    final db = createTestDb();
    final fx = Fixtures(db);
    await fx.lot(await fx.coffee(name: 'Kenya'));
    await fx.lot(await fx.coffee(name: 'Guji'));
    await pumpCoffeeDiary(tester, db: db);
    await tapNavDestination(tester, 'Stock');
    expect(find.byType(FavoriteStar), findsNothing);

    await tapText(tester, 'Kenya');
    await tapAndSettle(tester, find.byTooltip('Add to favourites'));
    expect(find.byTooltip('Remove from favourites'), findsOneWidget);
    final stored = await db.select(db.coffees).get();
    expect(
      [
        for (final c in stored)
          if (c.favorite) c.name,
      ],
      ['Kenya'],
    );
    await tapAndSettle(tester, find.byType(BackButton));
    expect(find.byType(FavoriteStar), findsOneWidget);

    await tapAndSettle(tester, find.byTooltip('Filters'));
    await tapAndSettle(tester, find.text('Favourites'));
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Kenya'), findsOneWidget);
    expect(find.text('Guji'), findsNothing);
  });
}
