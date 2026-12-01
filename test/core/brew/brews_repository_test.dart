import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/db/repository_exceptions.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/equipment/grinders_repository.dart';
import 'package:coffee_diary/core/equipment/methods_repository.dart';
import 'package:coffee_diary/core/equipment/recipes_repository.dart';
import 'package:coffee_diary/core/stock/depletion.dart';
import 'package:coffee_diary/core/stock/lots_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  late Fixtures fx;
  late BrewsRepository repo;
  late LotsRepository lots;
  late String coffee;
  var clock = DateTime.utc(2026, 4, 1, 9);
  var auto = true;

  const v60 = 'method:v60';
  BrewDraft draft({
    String methodId = v60,
    String? lotId,
    String? recipeId,
    BrewValues values = const BrewValues(doseGrams: 15),
    BrewTiming timing = const BrewTiming(),
    String? notes,
  }) => BrewDraft(
    methodId: methodId,
    lotId: lotId,
    recipeId: recipeId,
    values: values,
    timing: timing,
    notes: notes,
  );

  setUp(() async {
    auto = true;
    clock = DateTime.utc(2026, 4, 1, 9);
    final db = createTestDb();
    fx = Fixtures(db);
    lots = LotsRepository(db);
    repo = BrewsRepository(
      db,
      DepletionService(lots, db, autoArchive: () => auto),
      now: () => clock,
    );
    coffee = await fx.coffee(name: 'Kenya');
  });

  group('create', () {
    test('stores values, timing and defaults brewedAt to now', () async {
      final lot = await fx.lot(coffee);
      final r = await repo.create(
        draft(
          lotId: lot,
          values: const BrewValues(
            doseGrams: 15,
            waterGrams: 250,
            waterTempC: 93,
            grindSetting: ' 14 ',
          ),
          timing: const BrewTiming(
            totalMs: 180000,
            bloomEndMs: 40000,
            pourMs: [110000, 70000],
          ),
          notes: '  sweet ',
        ),
      );
      final b = (await repo.watch(r.id).first)!.brew;
      expect((b.doseGrams, b.waterGrams, b.waterTempC), (15, 250, 93));
      expect((b.grindSetting, b.notes), ('14', 'sweet'));
      expect((b.totalTimeMs, b.bloomEndMs), (180000, 40000));
      expect(b.pourMarksMs, [70000, 110000]);
      expect(b.brewedAt, clock);
      expect(b.createdAt, clock);
    });

    test('drops fields and phases the method lacks', () async {
      final m = await fx.method(fields: {BrewField.dose, BrewField.water});
      final r = await repo.create(
        draft(
          methodId: m,
          values: const BrewValues(
            doseGrams: 15,
            waterGrams: 200,
            waterTempC: 90,
            grindSetting: 'x',
          ),
          timing: const BrewTiming(
            totalMs: 100000,
            bloomEndMs: 20000,
            pourMs: [50000],
          ),
        ),
      );
      final b = (await repo.watch(r.id).first)!.brew;
      expect((b.waterGrams, b.waterTempC, b.grindSetting), (200, null, null));
      expect((b.totalTimeMs, b.bloomEndMs), (100000, null));
      expect(b.pourMarksMs, isEmpty);
    });

    test('validates before writing', () async {
      await expectLater(
        repo.create(draft(values: const BrewValues())),
        throwsArgumentError,
      );
      await expectLater(
        repo.create(draft(values: const BrewValues(doseGrams: 5000))),
        throwsRangeError,
      );
      await expectLater(
        repo.create(draft(timing: const BrewTiming(bloomEndMs: 10))),
        throwsArgumentError,
      );
      await expectLater(
        repo.create(draft(methodId: 'missing')),
        throwsA(isA<NotFoundException>()),
      );
      await expectLater(
        repo.create(draft(lotId: 'missing')),
        throwsA(isA<NotFoundException>()),
      );
      expect(await repo.watchDiary().first, isEmpty);
    });

    test(
      'recipe of another method is rejected, missing recipe is null',
      () async {
        final other = await fx.method();
        final recipe = await fx.recipe(other);
        await expectLater(
          repo.create(draft(recipeId: recipe)),
          throwsArgumentError,
        );
        final r = await repo.create(draft(recipeId: 'gone'));
        expect((await repo.watch(r.id).first)!.brew.recipeId, isNull);
        final own = await fx.recipe(v60);
        final r2 = await repo.create(draft(recipeId: own));
        expect((await repo.watch(r2.id).first)!.recipe?.id, own);
      },
    );

    test('depletion: crossing zero archives once (auto) or proposes', () async {
      final lot = await fx.lot(coffee, weight: 20);
      final first = await repo.create(
        draft(lotId: lot, values: const BrewValues(doseGrams: 15)),
      );
      expect(first.depletion.isEmpty, isTrue);
      final second = await repo.create(
        draft(lotId: lot, values: const BrewValues(doseGrams: 15)),
      );
      expect(second.depletion.archived, [lot]);
      final third = await repo.create(draft(lotId: lot));
      expect(third.depletion.isEmpty, isTrue);

      auto = false;
      final lot2 = await fx.lot(coffee, weight: 10);
      final r = await repo.create(draft(lotId: lot2));
      expect(r.depletion.proposed, [lot2]);
    });
  });

  group('update', () {
    test('keeps stored extra fields, marks, brewedAt and createdAt (B11)', () async {
      final at = DateTime.utc(2026, 3, 30, 6);
      final created = (await repo.create(
        draft(
          values: const BrewValues(
            doseGrams: 15,
            waterGrams: 250,
            grindSetting: '12',
          ),
          timing: const BrewTiming(
            totalMs: 100000,
            bloomEndMs: 20000,
            pourMs: [60000],
          ),
        ),
        brewedAt: at,
      )).id;
      final lean = await fx.method(fields: {BrewField.dose});
      clock = DateTime.utc(2026, 4, 2);
      await repo.update(
        created,
        draft(
          methodId: lean,
          values: const BrewValues(
            doseGrams: 16,
            waterGrams: 260,
            waterTempC: 90,
            grindSetting: '13',
          ),
          timing: const BrewTiming(
            totalMs: 110000,
            bloomEndMs: 25000,
            pourMs: [70000],
          ),
        ),
      );
      final b = (await repo.watch(created).first)!.brew;
      expect(b.methodId, lean);
      // Stored extras survive; the new temperature is not shown by the method.
      expect((b.doseGrams, b.waterGrams, b.grindSetting), (16, 260, '13'));
      expect(b.waterTempC, isNull);
      expect((b.bloomEndMs, b.totalTimeMs), (25000, 110000));
      expect(b.pourMarksMs, [70000]);
      expect(b.brewedAt, at);
      expect(b.createdAt, DateTime.utc(2026, 4, 1, 9));
      expect(b.updatedAt, clock);
    });

    test('invalid timing is rejected and nothing changes', () async {
      final id = (await repo.create(draft())).id;
      await expectLater(
        repo.update(id, draft(timing: const BrewTiming(totalMs: 0))),
        throwsRangeError,
      );
      expect((await repo.watch(id).first)!.brew.totalTimeMs, isNull);
    });
  });

  test('delete removes the brew; missing throws NotFoundException', () async {
    final lot = await fx.lot(coffee, weight: 100);
    final id = (await repo.create(draft(lotId: lot))).id;
    await repo.delete(id);
    expect(await repo.watch(id).first, isNull);
    expect((await lots.watchAll().first).single.usedGrams, 0);
    await expectLater(repo.delete(id), throwsA(isA<NotFoundException>()));
  });

  test('diary order and joins', () async {
    final lot = await fx.lot(coffee);
    final grinder = await fx.grinder(name: 'Niche', archived: true);
    final old = await fx.brew(null, 10, brewedAt: DateTime.utc(2026, 1, 1));
    final tieA = await fx.brew(
      lot,
      15,
      grinderId: grinder,
      brewedAt: DateTime.utc(2026, 2, 1),
      createdAt: DateTime.utc(2026, 2, 1, 1),
    );
    final tieB = await fx.brew(
      lot,
      15,
      brewedAt: DateTime.utc(2026, 2, 1),
      createdAt: DateTime.utc(2026, 2, 1, 2),
    );
    final entries = await repo.watchDiary().first;
    expect(entries.map((e) => e.brew.id), [tieB, tieA, old]);
    expect(entries[1].grinder?.name, 'Niche');
    expect(entries[1].coffee?.name, 'Kenya');
    expect(entries[1].lot?.id, lot);
    expect(entries[2].lot, isNull);
    expect(entries[2].coffee, isNull);
    expect(entries[2].method.id, v60);
  });

  test('watchUnratedSince skips rated and older brews, oldest first', () async {
    final since = DateTime.utc(2026, 3, 1, 12);
    final old = await fx.brew(
      null,
      15,
      createdAt: DateTime.utc(2026, 3, 1, 11),
    );
    final rated = await fx.brew(
      null,
      15,
      createdAt: DateTime.utc(2026, 3, 1, 12, 5),
    );
    final b2 = await fx.brew(null, 15, createdAt: DateTime.utc(2026, 3, 1, 13));
    final edge = await fx.brew(null, 15, createdAt: since);
    await fx.rating(rated, 6);
    final ids = (await repo.watchUnratedSince(since).first).map(
      (e) => e.brew.id,
    );
    expect(ids, [edge, b2]);
    expect(ids, isNot(contains(old)));
  });

  group('references', () {
    test('a method or grinder with brews is in use', () async {
      final db = fx.db;
      final m = await fx.method();
      final g = await fx.grinder();
      await fx.brew(null, 10, methodId: m, grinderId: g);
      await expectLater(
        MethodsRepository(db).delete(m),
        throwsA(isA<InUseException>()),
      );
      await expectLater(
        GrindersRepository(db).delete(g),
        throwsA(isA<InUseException>()),
      );
    });

    test('deleting a recipe unlinks its brews and bumps updatedAt', () async {
      final recipe = await fx.recipe(v60);
      final id = await fx.brew(null, 10, recipeId: recipe);
      final other = await fx.brew(null, 10);
      final later = DateTime.utc(2026, 6, 1);
      await RecipesRepository(fx.db, now: () => later).delete(recipe);
      final entry = (await repo.watch(id).first)!;
      expect(entry.brew.recipeId, isNull);
      expect(entry.recipe, isNull);
      expect(entry.brew.updatedAt, later);
      expect((await repo.watch(other).first)!.brew.updatedAt, fixtureTime);
    });
  });

  group('brewedAt rules', () {
    test(
      'update never touches brewedAt, even for a changed lot or method',
      () async {
        final at = DateTime.utc(2026, 1, 2, 3);
        final lot = await fx.lot(coffee);
        final other = await fx.method();
        final id = (await repo.create(draft(), brewedAt: at)).id;
        clock = DateTime.utc(2026, 5, 1);
        await repo.update(id, draft(methodId: other, lotId: lot));
        final b = (await repo.watch(id).first)!.brew;
        expect((b.brewedAt, b.createdAt.isBefore(b.updatedAt)), (at, true));
      },
    );
  });

  group('references and validation on missing rows', () {
    test(
      'update: recipe of another method is rejected, a missing one unlinks',
      () async {
        final own = await fx.recipe(v60);
        final other = await fx.recipe(await fx.method());
        final id = (await repo.create(draft(recipeId: own))).id;
        await expectLater(
          repo.update(id, draft(recipeId: other)),
          throwsArgumentError,
        );
        expect((await repo.watch(id).first)!.brew.recipeId, own);
        await repo.update(id, draft(recipeId: 'gone'));
        expect((await repo.watch(id).first)!.brew.recipeId, isNull);
      },
    );

    test('a bad value in update leaves every column untouched', () async {
      final id = (await repo.create(
        draft(
          values: const BrewValues(doseGrams: 15, waterGrams: 250),
          notes: 'keep',
        ),
      )).id;
      clock = DateTime.utc(2026, 6, 1);
      await expectLater(
        repo.update(
          id,
          draft(
            values: const BrewValues(doseGrams: 16, waterGrams: -1),
            notes: 'lost',
          ),
        ),
        throwsRangeError,
      );
      final b = (await repo.watch(id).first)!.brew;
      expect((b.doseGrams, b.waterGrams, b.notes), (15, 250, 'keep'));
      expect(b.updatedAt, DateTime.utc(2026, 4, 1, 9));
    });
  });

  group('B11: editing never drops what the brew has', () {
    late String lean;
    late String rich;
    setUp(() async {
      lean = await fx.method(fields: {BrewField.dose});
      rich = await fx.method(fields: BrewField.values.toSet());
    });

    Future<String> full() async => (await repo.create(
      draft(
        methodId: rich,
        values: const BrewValues(
          doseGrams: 15,
          waterGrams: 250,
          beverageGrams: 40,
          waterTempC: 92,
          grindSetting: '12',
        ),
        timing: const BrewTiming(
          totalMs: 100000,
          bloomEndMs: 20000,
          pourMs: [50000, 70000],
        ),
      ),
    )).id;

    test(
      'saving unchanged on a method that lacks the fields keeps all',
      () async {
        final id = await full();
        final before = (await repo.watch(id).first)!.brew;
        await repo.update(
          id,
          draft(methodId: lean, values: before.values, timing: before.timing),
        );
        final b = (await repo.watch(id).first)!.brew;
        expect(b.values.present, before.values.present);
        expect(
          (b.waterGrams, b.beverageGrams, b.waterTempC, b.grindSetting),
          (250, 40, 92, '12'),
        );
        expect((b.totalTimeMs, b.bloomEndMs), (100000, 20000));
        expect(b.pourMarksMs, [50000, 70000]);
      },
    );

    test('moving to a method that has the field shows it again', () async {
      final id = await full();
      await repo.update(
        id,
        draft(
          methodId: lean,
          values: const BrewValues(
            doseGrams: 15,
            waterGrams: 250,
            waterTempC: 92,
            beverageGrams: 40,
            grindSetting: '12',
          ),
        ),
      );
      final back = await repo.watch(id).first;
      await repo.update(
        id,
        draft(
          methodId: rich,
          values: back!.brew.values,
          timing: back.brew.timing,
        ),
      );
      final b = (await repo.watch(id).first)!.brew;
      expect((b.methodId, b.waterTempC, b.grindSetting), (rich, 92, '12'));
    });
  });

  group('depletion through update and delete', () {
    test('a dose edit crossing zero archives once', () async {
      final lot = await fx.lot(coffee, weight: 30);
      final id = (await repo.create(draft(lotId: lot))).id;
      final r = await repo.update(
        id,
        draft(lotId: lot, values: const BrewValues(doseGrams: 30)),
      );
      expect(r.archived, [lot]);
      final again = await repo.update(
        id,
        draft(lotId: lot, values: const BrewValues(doseGrams: 31)),
      );
      expect(again.isEmpty, isTrue);
      expect((await fx.readLot(lot)).archived, isTrue);
    });

    test(
      'negative stock: a brew over the remaining grams is still saved',
      () async {
        final lot = await fx.lot(coffee, weight: 10);
        final r = await repo.create(
          draft(lotId: lot, values: const BrewValues(doseGrams: 25)),
        );
        expect(r.depletion.archived, [lot]);
        expect((await lots.watchAll().first).single.remainingGrams, -15);
      },
    );

    test('delete gives the grams back and archived stays archived', () async {
      final lot = await fx.lot(coffee, weight: 15);
      final id = (await repo.create(draft(lotId: lot))).id;
      await repo.delete(id);
      expect((await lots.watchAll().first).single.remainingGrams, 15);
      expect((await fx.readLot(lot)).archived, isTrue);
    });
  });

  group('references (more)', () {
    test(
      'an archived method with brews is still in use; unused can go',
      () async {
        final db = fx.db;
        final used = await fx.method();
        final unused = await fx.method();
        await fx.brew(null, 10, methodId: used);
        await MethodsRepository(db).setArchived(used, true);
        await expectLater(
          MethodsRepository(db).delete(used),
          throwsA(isA<InUseException>()),
        );
        await MethodsRepository(db).delete(unused);
        expect((await repo.watchDiary().first).single.method.id, used);
      },
    );

    test(
      'a recipe with brews can be deleted; every brew is unlinked',
      () async {
        final recipe = await fx.recipe(v60);
        final keep = await fx.recipe(v60);
        final a = await fx.brew(null, 10, recipeId: recipe);
        final b = await fx.brew(null, 10, recipeId: recipe);
        final c = await fx.brew(null, 10, recipeId: keep);
        final later = DateTime.utc(2026, 7, 1);
        await RecipesRepository(fx.db, now: () => later).delete(recipe);
        for (final id in [a, b]) {
          final brew = (await repo.watch(id).first)!.brew;
          expect((brew.recipeId, brew.updatedAt), (null, later));
        }
        final kept = (await repo.watch(c).first)!.brew;
        expect((kept.recipeId, kept.updatedAt), (keep, fixtureTime));
      },
    );
  });

  group('streams and recency', () {
    test('empty diary and missing brew', () async {
      expect(await repo.watchDiary().first, isEmpty);
      expect(await repo.watch('ghost').first, isNull);
      expect(await repo.watchMethodLastUsed().first, isEmpty);
    });
  });

  group('grind clicks and RPM', () {
    test(
      'are stored, survive a method without them and are editable',
      () async {
        final rich = await fx.method(fields: BrewField.values.toSet());
        final lean = await fx.method(fields: {BrewField.dose});
        final id = (await repo.create(
          draft(
            methodId: rich,
            values: const BrewValues(
              doseGrams: 15,
              grindClicks: 24.5,
              grindRpm: 1200,
            ),
          ),
        )).id;
        var b = (await repo.watch(id).first)!.brew;
        expect((b.grindClicks, b.grindRpm), (24.5, 1200));
        await repo.update(id, draft(methodId: lean, values: b.values));
        b = (await repo.watch(id).first)!.brew;
        expect((b.grindClicks, b.grindRpm), (24.5, 1200));
        await repo.update(
          id,
          draft(
            methodId: lean,
            values: const BrewValues(doseGrams: 15, grindClicks: 10),
          ),
        );
        b = (await repo.watch(id).first)!.brew;
        expect((b.grindClicks, b.grindRpm), (10, null));
      },
    );
  });
}
