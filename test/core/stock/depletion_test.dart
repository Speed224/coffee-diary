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
}
