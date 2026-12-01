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
}
