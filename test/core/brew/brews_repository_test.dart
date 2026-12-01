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

    test('uses the given brewedAt', () async {
      final at = DateTime.utc(2026, 3, 31, 7);
      final r = await repo.create(draft(), brewedAt: at);
      expect((await repo.watch(r.id).first)!.brew.brewedAt, at);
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

    test('a failed create archives nothing', () async {
      final lot = await fx.lot(coffee, weight: 10);
      await expectLater(
        repo.create(draft(lotId: lot, values: const BrewValues(doseGrams: 0))),
        throwsRangeError,
      );
      expect((await fx.readLot(lot)).archived, isFalse);
    });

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

    test('moving a brew between bags tracks both', () async {
      final a = await fx.lot(coffee, weight: 100);
      final b = await fx.lot(coffee, weight: 15);
      final id = (await repo.create(
        draft(lotId: a, values: const BrewValues(doseGrams: 15)),
      )).id;
      expect(
        (await lots.watchAll().first)
            .firstWhere((s) => s.lot.id == a)
            .usedGrams,
        15,
      );
      final r = await repo.update(
        id,
        draft(lotId: b, values: const BrewValues(doseGrams: 15)),
      );
      expect(r.archived, [b]);
      final stocks = await lots.watchAll().first;
      expect(stocks.firstWhere((s) => s.lot.id == a).usedGrams, 0);
      expect(stocks.firstWhere((s) => s.lot.id == b).usedGrams, 15);
    });

    test('missing brew throws NotFoundException', () async {
      await expectLater(
        repo.update('nope', draft()),
        throwsA(isA<NotFoundException>()),
      );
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

  test('entries join the rating; unrated brews have none', () async {
    final rated = await fx.brew(null, 15, brewedAt: DateTime.utc(2026, 2, 1));
    final bare = await fx.brew(null, 15, brewedAt: DateTime.utc(2026, 1, 1));
    await fx.rating(rated, 8);
    final entries = await repo.watchDiary().first;
    expect(entries.map((e) => e.brew.id), [rated, bare]);
    expect(entries[0].rating?.overall, 8);
    expect(entries[1].rating, isNull);
    expect((await repo.watch(rated).first)!.rating?.overall, 8);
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

  test('watchUnratedSince emits when a brew gets rated', () async {
    final id = await fx.brew(null, 15);
    final seen = <int>[];
    final sub = repo
        .watchUnratedSince(DateTime.utc(2026))
        .listen((l) => seen.add(l.length));
    await pumpEventQueue();
    await fx.rating(id, 7);
    await pumpEventQueue();
    await sub.cancel();
    expect(seen, [1, 0]);
  });

  test('watchMethodLastUsed gives the latest brew per method', () async {
    final m = await fx.method();
    await fx.brew(null, 10, brewedAt: DateTime.utc(2026, 1, 1));
    await fx.brew(null, 10, brewedAt: DateTime.utc(2026, 3, 1));
    await fx.brew(null, 10, methodId: m, brewedAt: DateTime.utc(2026, 2, 1));
    final last = await repo.watchMethodLastUsed().first;
    expect(last, {v60: DateTime.utc(2026, 3, 1), m: DateTime.utc(2026, 2, 1)});
  });

  test('streams emit when brews change', () async {
    final emissions = <int>[];
    final sub = repo.watchDiary().listen((l) => emissions.add(l.length));
    await pumpEventQueue();
    await repo.create(draft());
    await pumpEventQueue();
    await sub.cancel();
    expect(emissions, [0, 1]);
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

    test('a lot with brews is still blocked', () async {
      final lot = await fx.lot(coffee);
      await fx.brew(lot, 10);
      await expectLater(lots.delete(lot), throwsA(isA<StockInUseException>()));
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
    test('a non-UTC brewedAt is stored as the same UTC instant', () async {
      final local = DateTime(2026, 3, 30, 7, 15);
      final r = await repo.create(draft(), brewedAt: local);
      final b = (await repo.watch(r.id).first)!.brew;
      expect(b.brewedAt, local.toUtc());
      expect(b.brewedAt.isUtc, isTrue);
    });

    test(
      'without a timer brewedAt is the save time, not createdAt drift',
      () async {
        final r = await repo.create(draft());
        clock = DateTime.utc(2026, 4, 5);
        final later = await repo.create(draft());
        final entries = await repo.watchDiary().first;
        expect(entries.map((e) => e.brew.id), [later.id, r.id]);
        expect(entries.last.brew.brewedAt, DateTime.utc(2026, 4, 1, 9));
      },
    );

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

    test(
      'a timer started in the past orders the diary by that start',
      () async {
        await repo.create(draft(), brewedAt: DateTime.utc(2026, 4, 1, 8, 50));
        clock = DateTime.utc(2026, 4, 1, 9, 5);
        final early = await repo.create(
          draft(),
          brewedAt: DateTime.utc(2026, 4, 1, 8, 0),
        );
        final entries = await repo.watchDiary().first;
        expect(entries.last.brew.id, early.id);
      },
    );
  });

  group('references and validation on missing rows', () {
    test('create and update with a missing grinder throw NotFound', () async {
      const ghost = BrewValues(doseGrams: 15, grinderId: 'ghost');
      await expectLater(
        repo.create(draft(values: ghost)),
        throwsA(isA<NotFoundException>()),
      );
      final id = (await repo.create(draft())).id;
      await expectLater(
        repo.update(id, draft(values: ghost)),
        throwsA(isA<NotFoundException>()),
      );
      await expectLater(
        repo.update(id, draft(lotId: 'ghost')),
        throwsA(isA<NotFoundException>()),
      );
      await expectLater(
        repo.update(id, draft(methodId: 'ghost')),
        throwsA(isA<NotFoundException>()),
      );
      final b = (await repo.watch(id).first)!.brew;
      expect((b.lotId, b.grinderId, b.methodId), (null, null, v60));
    });

    test('an archived grinder or bag can still be chosen by id', () async {
      final g = await fx.grinder(archived: true);
      final lot = await fx.lot(coffee, archived: true);
      final r = await repo.create(
        draft(
          lotId: lot,
          values: BrewValues(doseGrams: 15, grinderId: g),
        ),
      );
      final e = (await repo.watch(r.id).first)!;
      expect((e.grinder?.id, e.lot?.id), (g, lot));
    });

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

    test('blank notes are stored as null', () async {
      final r = await repo.create(draft(notes: '   '));
      expect((await repo.watch(r.id).first)!.brew.notes, isNull);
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

    test(
      'editing a kept mark or value changes it, clearing removes it',
      () async {
        final id = await full();
        await repo.update(
          id,
          draft(
            methodId: lean,
            values: const BrewValues(doseGrams: 15, waterGrams: 260),
            timing: const BrewTiming(
              totalMs: 100000,
              bloomEndMs: 20000,
              pourMs: [60000],
            ),
          ),
        );
        final b = (await repo.watch(id).first)!.brew;
        expect((b.waterGrams, b.waterTempC, b.grindSetting), (260, null, null));
        expect(b.pourMarksMs, [60000]);
        expect(b.bloomEndMs, 20000);
      },
    );

    test('a field the brew never had is dropped on the lean method', () async {
      final id = (await repo.create(
        draft(values: const BrewValues(doseGrams: 15)),
      )).id;
      await repo.update(
        id,
        draft(
          methodId: lean,
          values: const BrewValues(doseGrams: 15, waterGrams: 200),
          timing: const BrewTiming(totalMs: 5000, bloomEndMs: 1000),
        ),
      );
      final b = (await repo.watch(id).first)!.brew;
      expect(b.waterGrams, isNull);
      expect((b.totalTimeMs, b.bloomEndMs), (5000, null));
    });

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

    test(
      'stored grinder survives a method without the grinder field',
      () async {
        final g = await fx.grinder();
        final id = (await repo.create(
          draft(values: BrewValues(doseGrams: 15, grinderId: g)),
        )).id;
        final stored = (await repo.watch(id).first)!.brew;
        await repo.update(id, draft(methodId: lean, values: stored.values));
        expect((await repo.watch(id).first)!.brew.grinderId, g);
      },
    );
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

    test('with auto off the bag is proposed and left active', () async {
      auto = false;
      final lot = await fx.lot(coffee, weight: 15);
      final r = await repo.create(draft(lotId: lot));
      expect(r.depletion.proposed, [lot]);
      expect(r.depletion.archived, isEmpty);
      expect((await fx.readLot(lot)).archived, isFalse);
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

    test(
      'an empty bag (0 g left) does not report again for another brew',
      () async {
        final lot = await fx.lot(coffee, weight: 15);
        await repo.create(draft(lotId: lot));
        final r = await repo.create(draft(lotId: lot));
        expect(r.depletion.isEmpty, isTrue);
      },
    );

    test('moving a brew off an archived bag leaves the bag archived', () async {
      final a = await fx.lot(coffee, weight: 15);
      final b = await fx.lot(coffee, weight: 500);
      final id = (await repo.create(draft(lotId: a))).id;
      expect((await fx.readLot(a)).archived, isTrue);
      final r = await repo.update(id, draft(lotId: b));
      expect(r.isEmpty, isTrue);
      expect((await fx.readLot(a)).archived, isTrue);
      expect(
        (await lots.watchAll().first)
            .firstWhere((s) => s.lot.id == a)
            .usedGrams,
        0,
      );
    });

    test('delete gives the grams back and archived stays archived', () async {
      final lot = await fx.lot(coffee, weight: 15);
      final id = (await repo.create(draft(lotId: lot))).id;
      await repo.delete(id);
      expect((await lots.watchAll().first).single.remainingGrams, 15);
      expect((await fx.readLot(lot)).archived, isTrue);
    });

    test('a brew without a bag tracks nothing', () async {
      final r = await repo.create(draft());
      expect(r.depletion.isEmpty, isTrue);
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
      'an archived grinder with brews is in use; archiving is allowed',
      () async {
        final g = await fx.grinder();
        await fx.brew(null, 10, grinderId: g);
        await GrindersRepository(fx.db).setArchived(g, true);
        await expectLater(
          GrindersRepository(fx.db).delete(g),
          throwsA(isA<InUseException>()),
        );
      },
    );

    test('a lot becomes deletable once its brews are deleted', () async {
      final lot = await fx.lot(coffee);
      final id = (await repo.create(draft(lotId: lot))).id;
      await expectLater(lots.delete(lot), throwsA(isA<StockInUseException>()));
      await repo.delete(id);
      await lots.delete(lot);
    });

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

    test('a recipe name appears in the diary entry', () async {
      final recipe = await fx.recipe(v60, name: 'Morning');
      await fx.brew(null, 10, recipeId: recipe);
      expect((await repo.watchDiary().first).single.recipe?.name, 'Morning');
    });
  });

  group('streams and recency', () {
    test('empty diary and missing brew', () async {
      expect(await repo.watchDiary().first, isEmpty);
      expect(await repo.watch('ghost').first, isNull);
      expect(await repo.watchMethodLastUsed().first, isEmpty);
    });

    test('watch(id) emits null after the brew is deleted', () async {
      final id = (await repo.create(draft())).id;
      final seen = <bool>[];
      final sub = repo.watch(id).listen((e) => seen.add(e != null));
      await pumpEventQueue();
      await repo.delete(id);
      await pumpEventQueue();
      await sub.cancel();
      expect(seen, [true, false]);
    });

    test('watchMethodLastUsed follows brewedAt, not createdAt', () async {
      await fx.brew(
        null,
        10,
        brewedAt: DateTime.utc(2026, 1, 1),
        createdAt: DateTime.utc(2026, 9, 1),
      );
      await fx.brew(
        null,
        10,
        brewedAt: DateTime.utc(2026, 2, 1),
        createdAt: DateTime.utc(2026, 1, 1),
      );
      expect(await repo.watchMethodLastUsed().first, {
        v60: DateTime.utc(2026, 2, 1),
      });
    });

    test('watchMethodLastUsed updates after a create and a delete', () async {
      final seen = <Map<String, DateTime>>[];
      final sub = repo.watchMethodLastUsed().listen(seen.add);
      await pumpEventQueue();
      final id = (await repo.create(draft())).id;
      await pumpEventQueue();
      await repo.delete(id);
      await pumpEventQueue();
      await sub.cancel();
      expect(seen.first, isEmpty);
      expect(seen[1], {v60: DateTime.utc(2026, 4, 1, 9)});
      expect(seen.last, isEmpty);
    });

    test(
      'the diary keeps entries of hidden methods and unlinked bags',
      () async {
        final m = await fx.method(archived: true);
        await fx.brew(null, 10, methodId: m);
        final e = (await repo.watchDiary().first).single;
        expect(
          (e.method.archived, e.lot, e.coffee, e.grinder),
          (true, null, null, null),
        );
      },
    );
  });

  test('BrewValues.present lists fields with a value', () {
    expect(
      const BrewValues(
        doseGrams: 15,
        grindSetting: 'x',
        grinderId: 'g',
      ).present,
      {BrewField.dose, BrewField.grindSetting, BrewField.grinder},
    );
    expect(const BrewValues(waterTempC: 90, beverageGrams: 30).present, {
      BrewField.temperature,
      BrewField.beverage,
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

    test('a method without the grind setting does not store them', () async {
      final lean = await fx.method(fields: {BrewField.dose});
      final id = (await repo.create(
        draft(
          methodId: lean,
          values: const BrewValues(
            doseGrams: 15,
            grindClicks: 3,
            grindRpm: 100,
          ),
        ),
      )).id;
      final b = (await repo.watch(id).first)!.brew;
      expect((b.grindClicks, b.grindRpm), (null, null));
    });

    test('out-of-limit values are rejected', () async {
      await expectLater(
        repo.create(
          draft(values: const BrewValues(doseGrams: 15, grindClicks: 1000)),
        ),
        throwsRangeError,
      );
    });
  });
}
