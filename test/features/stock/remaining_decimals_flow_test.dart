import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

void main() {
  testWidgets('a bag with 0.4 g left shows the decimal and stays low', (
    tester,
  ) async {
    final db = createTestDb();
    final fx = Fixtures(db);
    final lot = await fx.lot(await fx.coffee(name: 'Kenya AA'), weight: 250);
    await LotsRepository(db).removeGrams(lot, 249.6);
    useTallView(tester);
    await pumpCoffeeDiary(tester, db: db);
    await tapNavDestination(tester, 'Stock');
    await tester.tap(find.text('Kenya AA').first);
    await tester.pumpAndSettle();
    expect(find.text('0.4 of 250 g left'), findsOneWidget);
    expect(find.text('Low'), findsWidgets);
    expect(find.text('Finished'), findsNothing);
  });
}
