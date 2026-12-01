import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/db/repository_exceptions.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/equipment/recipes_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  final t = DateTime.utc(2026, 5, 1);
  late AppDatabase db;
  late RecipesRepository repo;
  late Fixtures fx;

  setUp(() {
    db = createTestDb();
    repo = RecipesRepository(db, now: () => t);
    fx = Fixtures(db);
  });

  Future<Recipe> get(String id) => repo.watch(id).first.then((r) => r!);

  RecipeDraft draft(
    String methodId,
    BrewValues values, {
    String name = 'R',
    String? notes,
  }) =>
      RecipeDraft(methodId: methodId, name: name, values: values, notes: notes);

  group('unknown method', () {
    test(
      'create and update throw NotFoundException and write nothing',
      () async {
        const values = BrewValues(doseGrams: 18);
        await expectLater(
          repo.create(draft('missing', values)),
          throwsA(isA<NotFoundException>()),
        );
        expect(await db.select(db.recipes).get(), isEmpty);

        final id = await repo.create(draft('method:espresso', values));
        await expectLater(
          repo.update(id, draft('missing', values, name: 'Changed')),
          throwsA(isA<NotFoundException>()),
        );
        final r = await get(id);
        expect(r.methodId, 'method:espresso');
        expect(r.name, 'R');
      },
    );
  });

  group('create', () {
    test('espresso drops water; shown values are stored', () async {
      final g = await fx.grinder();
      final id = await repo.create(
        draft(
          'method:espresso',
          BrewValues(
            doseGrams: 18,
            waterGrams: 50,
            beverageGrams: 36,
            waterTempC: 93,
            grinderId: g,
            grindSetting: ' 15 ',
          ),
          name: ' Morning ',
          notes: ' ',
        ),
      );
      final r = await get(id);
      expect(r.name, 'Morning');
      expect(r.notes, isNull);
      expect(r.waterGrams, isNull);
      expect(r.beverageGrams, 36);
      expect(r.doseGrams, 18);
      expect(r.waterTempC, 93);
      expect(r.grinderId, g);
      expect(r.grindSetting, '15');
      expect(r.createdAt, t);
      expect(r.updatedAt, t);
    });

    test('dose is required', () async {
      await expectLater(
        repo.create(draft('method:espresso', const BrewValues())),
        throwsArgumentError,
      );
      expect(await db.select(db.recipes).get(), isEmpty);
    });

    test('ranges are enforced on shown fields', () async {
      Future<void> bad(String method, BrewValues v) =>
          expectLater(repo.create(draft(method, v)), throwsRangeError);
      await bad('method:v60', const BrewValues(doseGrams: 0.5));
      await bad('method:v60', const BrewValues(doseGrams: 1001));
      await bad('method:v60', const BrewValues(doseGrams: 15, waterTempC: 101));
      await bad(
        'method:v60',
        const BrewValues(doseGrams: 15, waterGrams: 10000.1),
      );
      await bad(
        'method:espresso',
        const BrewValues(doseGrams: 18, beverageGrams: 0),
      );
      expect(await db.select(db.recipes).get(), isEmpty);
    });
  });

  group('update', () {
    test('replaces all values and bumps updatedAt', () async {
      var clock = t;
      final r = RecipesRepository(db, now: () => clock);
      final g = await fx.grinder();
      final id = await r.create(
        draft(
          'method:v60',
          BrewValues(
            doseGrams: 15,
            waterGrams: 250,
            waterTempC: 94,
            grinderId: g,
          ),
          notes: 'n',
        ),
      );
      clock = t.add(const Duration(days: 1));
      await r.update(
        id,
        draft(
          'method:espresso',
          const BrewValues(doseGrams: 18, beverageGrams: 36),
          name: 'Shot',
        ),
      );
      final u = await get(id);
      expect(u.methodId, 'method:espresso');
      expect(u.name, 'Shot');
      expect(u.doseGrams, 18);
      expect(u.beverageGrams, 36);
      expect(u.waterGrams, isNull);
      expect(u.waterTempC, isNull);
      expect(u.grinderId, isNull);
      expect(u.notes, isNull);
      expect(u.createdAt, t);
      expect(u.updatedAt, clock);
    });
  });

  group('streams and delete', () {
    test('watchAll emits on insert, update and delete', () async {
      final seen = <int>[];
      final sub = repo.watchAll().listen((l) => seen.add(l.length));
      await pumpEventQueue();
      expect(seen.last, 0);
      final id = await repo.create(
        draft('method:v60', const BrewValues(doseGrams: 15)),
      );
      await pumpEventQueue();
      expect(seen.last, 1);
      await repo.delete(id);
      await pumpEventQueue();
      expect(seen.last, 0);
      await sub.cancel();
    });
  });

  group('grind clicks and RPM', () {
    test('are stored, updated and dropped with the grind setting', () async {
      final id = await repo.create(
        draft(
          'method:v60',
          const BrewValues(doseGrams: 15, grindClicks: 24.5, grindRpm: 1200),
        ),
      );
      var r = await get(id);
      expect((r.grindClicks, r.grindRpm), (24.5, 1200));
      await repo.update(
        id,
        draft('method:v60', const BrewValues(doseGrams: 15, grindClicks: 20)),
      );
      r = await get(id);
      expect((r.grindClicks, r.grindRpm), (20, null));
      final hidden = await fx.method(fields: {BrewField.dose});
      final other = await repo.create(
        draft(
          hidden,
          const BrewValues(doseGrams: 15, grindClicks: 5, grindRpm: 100),
        ),
      );
      expect(
        ((await get(other)).grindClicks, (await get(other)).grindRpm),
        (null, null),
      );
    });
  });
}
