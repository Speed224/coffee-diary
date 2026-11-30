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

  test('remainingAfterBrew: empty lot, exact fit and rounding', () async {
    final c = await fx.coffee();
    final empty = await fx.lot(c, weight: 0);
    final exact = await fx.lot(c, weight: 18);
    final stocks = await lots.watchAll().first;
    final e = stocks.firstWhere((s) => s.lot.id == empty);
    final x = stocks.firstWhere((s) => s.lot.id == exact);
    expect(remainingAfterBrew(e, dose: 15), -15);
    expect(remainingAfterBrew(x, dose: 18), 0);
    expect(remainingAfterBrew(x, dose: 17.95), 0.1);
    expect(remainingAfterBrew(x, dose: 0), 18);
  });

  test('remainingAfterBrew with a negative stock stays negative', () async {
    final c = await fx.coffee();
    final lot = await fx.lot(c, weight: 10);
    await fx.brew(lot, 25);
    final s = (await lots.watchAll().first).single;
    expect(s.remainingGrams, -15);
    expect(remainingAfterBrew(s, dose: 5), -20);
    expect(remainingAfterBrew(s, dose: 25, counted: 25), -15);
  });
}
