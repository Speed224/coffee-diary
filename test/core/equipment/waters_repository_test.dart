import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/db/repository_exceptions.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/equipment/equipment_order.dart';
import 'package:coffee_diary/core/equipment/water_params.dart';
import 'package:coffee_diary/core/equipment/water_values.dart';
import 'package:coffee_diary/core/equipment/waters_repository.dart';
import 'package:coffee_diary/core/stock/depletion.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  final t = DateTime.utc(2026, 5, 1);
  late AppDatabase db;
  late WatersRepository repo;

  setUp(() {
    db = createTestDb();
    repo = WatersRepository(db, now: () => t);
  });

  Future<Water> get(String id) => repo.watch(id).first.then((w) => w!);

  test('create goes last in the order, trims, stores every value', () async {
    await Fixtures(db).water(name: 'First', sortOrder: 4);
    final w = await repo.create(
      const WaterDraft(
        name: ' Aurora ',
        brand: ' ',
        kind: WaterKind.tap,
        notes: ' Label 2025 ',
        values: {WaterParam.tds: 158, WaterParam.ph: 7.62},
      ),
    );
    expect(
      (w.name, w.brand, w.kind, w.notes),
      ('Aurora', null, WaterKind.tap, 'Label 2025'),
    );
    expect(w.sortOrder, 5);
    expect(w.values, {WaterParam.tds: 158.0, WaterParam.ph: 7.62});
    expect(w.createdAt, t);
  });

  test('update replaces the values; bad values are refused', () async {
    final w = await repo.create(
      const WaterDraft(name: 'A', values: {WaterParam.tds: 100}),
    );
    await repo.update(
      w.id,
      const WaterDraft(name: 'B', values: {WaterParam.calcium: 12.4}),
    );
    final b = await get(w.id);
    expect(b.name, 'B');
    expect(b.values, {WaterParam.calcium: 12.4});
    await expectLater(
      repo.update(
        w.id,
        const WaterDraft(name: 'B', values: {WaterParam.ph: 15}),
      ),
      throwsRangeError,
    );
    await expectLater(
      repo.create(const WaterDraft(name: ' ')),
      throwsArgumentError,
    );
  });

  test('reorder and archive go through the shared OrderedRows', () async {
    final a = await repo.create(const WaterDraft(name: 'A'));
    final b = await repo.create(const WaterDraft(name: 'B'));
    final c = await repo.create(const WaterDraft(name: 'C'));
    final later = WatersRepository(db, now: () => DateTime.utc(2026, 6));
    await later.reorder([c.id]);
    final order = sortByUserOrder(await db.select(db.waters).get());
    expect(order.map((w) => w.name), ['C', 'A', 'B']);
    // Every row moved here; a row that keeps its place keeps its stamp.
    expect(order.first.updatedAt, DateTime.utc(2026, 6));
    await later.reorder([c.id, a.id, b.id]);
    expect((await get(b.id)).updatedAt, DateTime.utc(2026, 6));
    await repo.setArchived(a.id, true);
    expect((await get(a.id)).archived, isTrue);
    expect((await get(a.id)).updatedAt, t);
  });

  test('a water used by a brew cannot be deleted; unused one can', () async {
    final used = await repo.create(const WaterDraft(name: 'Used'));
    final free = await repo.create(const WaterDraft(name: 'Free'));
    await Fixtures(db).brew(null, 15, waterId: used.id);
    await expectLater(repo.delete(used.id), throwsA(isA<InUseException>()));
    await repo.delete(free.id);
    expect(await db.select(db.waters).get(), hasLength(1));
  });

  test('a brew with an unknown water is refused, a known one stored', () async {
    final brews = BrewsRepository(
      db,
      DepletionService(LotsRepository(db), db, autoArchive: () => true),
    );
    BrewDraft draft(String water) => BrewDraft(
      methodId: 'method:v60',
      values: const BrewValues(doseGrams: 15),
      waterId: water,
    );
    await expectLater(
      brews.create(draft('ghost')),
      throwsA(isA<NotFoundException>()),
    );
    final w = await repo.create(const WaterDraft(name: 'Aurora'));
    final (:id, depletion: _) = await brews.create(draft(w.id));
    final entry = (await brews.watch(id).first)!;
    expect((entry.brew.waterId, entry.water?.name), (w.id, 'Aurora'));
  });
}
