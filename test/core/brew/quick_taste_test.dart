import 'package:coffee_diary/core/brew/brew_defaults.dart';
import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/brew/cup_taste.dart';
import 'package:coffee_diary/core/db/repository_exceptions.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/stock/depletion.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

// "How was it?" (R22, DI19): written only by setQuickTaste.
void main() {
  late BrewsRepository repo;
  late String lot;
  late String brewId;
  var clock = DateTime.utc(2026, 4, 1, 9);

  setUp(() async {
    clock = DateTime.utc(2026, 4, 1, 9);
    final db = createTestDb();
    final fx = Fixtures(db);
    repo = BrewsRepository(
      db,
      DepletionService(LotsRepository(db), db, autoArchive: () => false),
      now: () => clock,
    );
    lot = await fx.lot(await fx.coffee(name: 'Kenya'));
    brewId = await fx.brew(lot, 15, water: 250);
  });

  Future<BrewEntry> entry(String id) async => (await repo.watch(id).first)!;

  test(
    'sets, changes and clears the taste, bumping updatedAt each time',
    () async {
      final before = (await entry(brewId)).brew;
      expect(before.quickTaste, isNull);

      clock = DateTime.utc(2026, 4, 2, 10);
      await repo.setQuickTaste(brewId, CupTaste.sour);
      var brew = (await entry(brewId)).brew;
      expect(brew.quickTaste, 'sour');
      expect(brew.updatedAt, clock);
      expect(brew.doseGrams, 15); // nothing else changed
      expect(brew.waterGrams, 250);

      clock = DateTime.utc(2026, 4, 3, 10);
      await repo.setQuickTaste(brewId, CupTaste.good);
      brew = (await entry(brewId)).brew;
      expect((brew.quickTaste, brew.updatedAt), ('good', clock));

      clock = DateTime.utc(2026, 4, 4, 10);
      await repo.setQuickTaste(brewId, null);
      brew = (await entry(brewId)).brew;
      expect((brew.quickTaste, brew.updatedAt), (null, clock));
    },
  );

  test('a missing brew is not found', () async {
    await expectLater(
      repo.setQuickTaste('nope', CupTaste.sour),
      throwsA(isA<NotFoundException>()),
    );
  });

  test('the brew form (update) keeps the taste', () async {
    await repo.setQuickTaste(brewId, CupTaste.bitter);
    await repo.update(
      brewId,
      BrewDraft(
        methodId: 'method:v60',
        parts: [(lotId: lot, grams: null)],
        values: const BrewValues(doseGrams: 16, waterGrams: 260),
      ),
    );
    final brew = (await entry(brewId)).brew;
    expect(brew.doseGrams, 16);
    expect(brew.quickTaste, 'bitter');
  });

  test('Brew again does not copy the taste', () async {
    await repo.setQuickTaste(brewId, CupTaste.weak);
    final start = brewAgainStart(await entry(brewId), const [], const []);
    final created = await repo.create(
      BrewDraft(
        methodId: start.methodId,
        parts: [for (final p in start.parts) (lotId: p.lotId, grams: null)],
        values: start.values,
      ),
    );
    final again = (await entry(created.id)).brew;
    expect(again.waterGrams, 250); // the numbers are copied
    expect(again.quickTaste, isNull);
    expect((await entry(brewId)).brew.quickTaste, 'weak');
  });

  test('an unknown stored value reads as not given', () {
    expect(parseCupTaste('zesty'), isNull);
    expect(parseCupTaste(null), isNull);
    expect(parseCupTaste('flat'), CupTaste.flat);
  });
}
