import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/db/repository_exceptions.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/equipment/method_icon.dart';
import 'package:coffee_diary/core/equipment/methods_repository.dart';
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

    test('values of every field the method hides are dropped', () async {
      final g = await fx.grinder();
      final m = await fx.method(fields: {BrewField.dose});
      final id = await repo.create(
        draft(
          m,
          BrewValues(
            doseGrams: 15,
            waterGrams: 200,
            beverageGrams: 30,
            waterTempC: 90,
            grinderId: g,
            grindSetting: '5',
          ),
        ),
      );
      final r = await get(id);
      expect(r.doseGrams, 15);
      expect(r.waterGrams, isNull);
      expect(r.beverageGrams, isNull);
      expect(r.waterTempC, isNull);
      expect(r.grinderId, isNull);
      expect(r.grindSetting, isNull);
      // The dropped grinder is not referenced, so it stays deletable.
      await (db.delete(db.grinders)..where((t) => t.id.equals(g))).go();
    });

    test('hiding a field on the method affects later saves only', () async {
      final methods = MethodsRepository(db, now: () => t);
      final m = await fx.method(fields: {BrewField.dose, BrewField.water});
      final a = await repo.create(
        draft(m, const BrewValues(doseGrams: 15, waterGrams: 250)),
      );
      await methods.update(
        m,
        const MethodDraft(
          name: 'Method',
          icon: MethodIcon.cup,
          fields: {BrewField.dose},
          ratioBasis: RatioBasis.water,
        ),
      );
      expect((await get(a)).waterGrams, 250);
      final b = await repo.create(
        draft(m, const BrewValues(doseGrams: 15, waterGrams: 250)),
      );
      expect((await get(b)).waterGrams, isNull);
    });

    test('dose is required', () async {
      await expectLater(
        repo.create(draft('method:espresso', const BrewValues())),
        throwsArgumentError,
      );
      expect(await db.select(db.recipes).get(), isEmpty);
    });

    test('blank name is an ArgumentError', () async {
      await expectLater(
        repo.create(
          draft('method:v60', const BrewValues(doseGrams: 15), name: '  '),
        ),
        throwsArgumentError,
      );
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

    test('boundary values are accepted', () async {
      final id = await repo.create(
        draft(
          'method:v60',
          const BrewValues(doseGrams: 1, waterGrams: 10000, waterTempC: 0),
        ),
      );
      final r = await get(id);
      expect(r.doseGrams, 1);
      expect(r.waterGrams, 10000);
      expect(r.waterTempC, 0);
    });

    test('an out-of-range value on a hidden field is ignored', () async {
      // Espresso hides water, so a huge water value is dropped, not rejected.
      final id = await repo.create(
        draft(
          'method:espresso',
          const BrewValues(doseGrams: 18, waterGrams: 99999),
        ),
      );
      expect((await get(id)).waterGrams, isNull);
    });

    test('the grinder foreign key holds', () async {
      await expectLater(
        repo.create(
          draft(
            'method:espresso',
            const BrewValues(doseGrams: 18, grinderId: 'missing'),
          ),
        ),
        throwsA(anything),
      );
      expect(await db.select(db.recipes).get(), isEmpty);
    });

    test('an unknown method fails and writes nothing', () async {
      await expectLater(
        repo.create(draft('method:nope', const BrewValues(doseGrams: 18))),
        throwsA(anything),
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

    test('invalid values leave the recipe unchanged', () async {
      final id = await repo.create(
        draft('method:v60', const BrewValues(doseGrams: 15)),
      );
      await expectLater(
        repo.update(id, draft('method:v60', const BrewValues(doseGrams: 0))),
        throwsRangeError,
      );
      expect((await get(id)).doseGrams, 15);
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

    test('watch emits null for a missing recipe', () async {
      expect(await repo.watch('nope').first, isNull);
    });

    test('watch emits on update', () async {
      final id = await repo.create(
        draft('method:v60', const BrewValues(doseGrams: 15)),
      );
      final seen = <double>[];
      final sub = repo.watch(id).listen((r) => seen.add(r!.doseGrams));
      await pumpEventQueue();
      await repo.update(
        id,
        draft('method:v60', const BrewValues(doseGrams: 16)),
      );
      await pumpEventQueue();
      expect(seen, [15, 16]);
      await sub.cancel();
    });

    test('Recipe.values reads back what was stored', () async {
      final id = await repo.create(
        draft(
          'method:v60',
          const BrewValues(doseGrams: 15, waterGrams: 250, waterTempC: 94),
        ),
      );
      final v = (await get(id)).values;
      expect(brewRatio(v, RatioBasis.water), closeTo(16.67, 0.01));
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

    test('out-of-limit values are rejected', () async {
      await expectLater(
        repo.create(
          draft(
            'method:v60',
            const BrewValues(doseGrams: 15, grindClicks: 1000),
          ),
        ),
        throwsRangeError,
      );
      await expectLater(
        repo.create(
          draft('method:v60', const BrewValues(doseGrams: 15, grindRpm: 5)),
        ),
        throwsRangeError,
      );
    });
  });
}
