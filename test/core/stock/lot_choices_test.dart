import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:coffee_diary/core/stock/stock_math.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  late Fixtures fx;
  late LotsRepository lots;

  setUp(() {
    fx = Fixtures(createTestDb());
    lots = LotsRepository(fx.db);
  });

  test('lastBrewedAt is the latest brew, null when never used', () async {
    final c = await fx.coffee();
    final used = await fx.lot(c);
    final fresh = await fx.lot(c);
    await fx.brew(used, 10, brewedAt: DateTime.utc(2026, 1, 1));
    await fx.brew(used, 10, brewedAt: DateTime.utc(2026, 2, 1));
    final stocks = await lots.watchAll().first;
    expect(
      stocks.firstWhere((s) => s.lot.id == used).lastBrewedAt,
      DateTime.utc(2026, 2, 1),
    );
    expect(stocks.firstWhere((s) => s.lot.id == fresh).lastBrewedAt, isNull);
    expect(stocks.firstWhere((s) => s.lot.id == used).usedGrams, 20);
  });

  test('watchChoices joins the coffee of each bag', () async {
    final a = await fx.coffee(name: 'A');
    final b = await fx.coffee(name: 'B');
    final la = await fx.lot(a, archived: true);
    final lb = await fx.lot(b);
    await fx.brew(lb, 12, brewedAt: DateTime.utc(2026, 5, 1));
    final choices = await lots.watchChoices().first;
    expect(choices, hasLength(2));
    final ca = choices.firstWhere((c) => c.stock.lot.id == la);
    final cb = choices.firstWhere((c) => c.stock.lot.id == lb);
    expect((ca.coffee.name, ca.stock.lot.archived), ('A', true));
    expect((cb.coffee.name, cb.stock.usedGrams), ('B', 12));
    expect(cb.stock.lastBrewedAt, DateTime.utc(2026, 5, 1));
  });

  test(
    'remainingAfterBrew counts the dose already used when editing',
    () async {
      final c = await fx.coffee();
      final lot = await fx.lot(c, weight: 100);
      await fx.brew(lot, 18);
      final s = (await lots.watchAll().first).single;
      expect(remainingAfterBrew(s, dose: 20), 62);
      expect(remainingAfterBrew(s, dose: 20, counted: 18), 80);
      expect(remainingAfterBrew(s, dose: 90), -8);
      expect(remainingAfterBrew(s, dose: 0.1), 81.9);
    },
  );
}
