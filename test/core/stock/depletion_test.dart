import 'package:coffee_diary/core/stock/depletion.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  late Fixtures fx;
  late LotsRepository lots;
  late String coffee;

  DepletionService service({required bool auto}) =>
      DepletionService(lots, fx.db, autoArchive: () => auto);

  setUp(() async {
    final db = createTestDb();
    fx = Fixtures(db);
    lots = LotsRepository(db);
    coffee = await fx.coffee();
  });

  test('crossing lot is archived when auto is on', () async {
    final lot = await fx.lot(coffee, weight: 100);
    await fx.brew(lot, 60);
    final r = await service(auto: true).track({lot}, () => fx.brew(lot, 40));
    expect(r.archived, [lot]);
    expect(r.proposed, isEmpty);
    expect((await fx.readLot(lot)).archived, isTrue);
  });

  test('crossing lot is proposed (not archived) when auto is off', () async {
    final lot = await fx.lot(coffee, weight: 100);
    final r = await service(auto: false).track({lot}, () => fx.brew(lot, 120));
    expect(r.proposed, [lot]);
    expect(r.archived, isEmpty);
    expect((await fx.readLot(lot)).archived, isFalse);
  });

  test('no result when the lot stays above zero', () async {
    final lot = await fx.lot(coffee, weight: 100);
    final r = await service(auto: true).track({lot}, () => fx.brew(lot, 99.9));
    expect(r.isEmpty, isTrue);
    expect((await fx.readLot(lot)).archived, isFalse);
  });

  test('no result when already <= 0 before the change', () async {
    final finished = await fx.lot(coffee, weight: 10);
    await fx.brew(finished, 10);
    final over = await fx.lot(coffee, weight: 10);
    await fx.brew(over, 15);
    final r = await service(auto: true).track({finished, over}, () async {
      await fx.brew(finished, 5);
      await fx.brew(over, 5);
    });
    expect(r.isEmpty, isTrue);
  });

  test('no result when the lot is already archived', () async {
    final lot = await fx.lot(coffee, weight: 10, archived: true);
    final r = await service(auto: true).track({lot}, () => fx.brew(lot, 10));
    expect(r.isEmpty, isTrue);
  });

  test('a lot outside the tracked set is ignored', () async {
    final tracked = await fx.lot(coffee, weight: 10);
    final other = await fx.lot(coffee, weight: 10);
    final r = await service(auto: true)
        .track({tracked}, () => fx.brew(other, 10));
    expect(r.isEmpty, isTrue);
    expect((await fx.readLot(other)).archived, isFalse);
  });

  test('weight edit that drops below used grams crosses', () async {
    final lot = await fx.lot(coffee, weight: 100);
    await fx.brew(lot, 40);
    final r = await service(auto: false)
        .track({lot}, () => lots.update(lot, const LotDraft(weightGrams: 40)));
    expect(r.proposed, [lot]);
  });

  test('a throwing change archives nothing and rethrows', () async {
    final lot = await fx.lot(coffee, weight: 10);
    await expectLater(
      service(auto: true).track({lot}, () async {
        await fx.brew(lot, 10);
        throw StateError('boom');
      }),
      throwsStateError,
    );
    expect((await fx.readLot(lot)).archived, isFalse);
    expect(await lots.remainingGrams(lot), 10); // brew rolled back
  });

  test('tracking a deleted/unknown lot id is ignored', () async {
    final r = await service(auto: true).track({'nope'}, () async {});
    expect(r.isEmpty, isTrue);
  });

  test(
    'one change that empties several bags gives one result with all',
    () async {
      final a = await fx.lot(coffee, weight: 10);
      final b = await fx.lot(coffee, weight: 10);
      final keep = await fx.lot(coffee, weight: 100);
      final r = await service(auto: true).track({a, b, keep}, () async {
        await fx.brew(a, 10);
        await fx.brew(b, 12);
        await fx.brew(keep, 10);
      });
      expect(r.archived.toSet(), {a, b});
      expect(r.proposed, isEmpty);
      expect((await fx.readLot(keep)).archived, isFalse);
    },
  );

  test('several bags are all proposed when auto is off', () async {
    final a = await fx.lot(coffee, weight: 10);
    final b = await fx.lot(coffee, weight: 10);
    final r = await service(auto: false).track({a, b}, () async {
      await fx.brew(a, 10);
      await fx.brew(b, 10);
    });
    expect(r.proposed.toSet(), {a, b});
    expect(r.archived, isEmpty);
    expect((await fx.readLot(a)).archived, isFalse);
  });
}
