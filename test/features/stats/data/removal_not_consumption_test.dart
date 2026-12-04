import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:coffee_diary/features/stats/data/stats_period.dart';
import 'package:coffee_diary/features/stats/data/stats_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fixtures.dart';
import '../../../helpers/test_db.dart';

// Grams removed from a bag are not consumption (ADR-0054, RG10).
void main() {
  test(
    'a removal changes no stat: brews, grams, cost, chart, spending',
    () async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final range = StatsRange(
        bucket: StatsBucket.month,
        edges: [DateTime(2026, 1), DateTime(2026, 2), DateTime(2026, 3)],
      );
      final c = await fx.coffee(name: 'A');
      final lot = await fx.lot(
        c,
        weight: 200,
        price: 10,
        purchaseDate: DateTime.utc(2026, 1, 3),
      );
      await fx.brew(lot, 20, brewedAt: DateTime(2026, 1, 5, 9).toUtc());
      final repo = StatsRepository(db);

      Future<List<Object?>> snapshot() async {
        final t = await repo.watchTotals(range).first;
        return [
          (t.brews, t.grams, t.coffees, t.cost),
          [
            for (final b in await repo.watchConsumption(range).first)
              (b.brews, b.grams),
          ],
          (await repo.watchBagsBought(range).first).toString(),
        ];
      }

      final before = await snapshot();
      await LotsRepository(db).removeGrams(lot, 50, reason: 'Gift');
      expect(await snapshot(), before);
    },
  );
}
