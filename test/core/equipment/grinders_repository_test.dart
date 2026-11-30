import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/db/repository_exceptions.dart';
import 'package:coffee_diary/core/equipment/grinders_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  final t = DateTime.utc(2026, 5, 1);
  late AppDatabase db;
  late GrindersRepository repo;

  setUp(() {
    db = createTestDb();
    repo = GrindersRepository(db, now: () => t);
  });

  Future<Grinder> get(String id) => repo.watch(id).first.then((g) => g!);

  group('create', () {
    test('returns the stored row, trimmed, with stamps', () async {
      final g = await repo.create(
        const GrinderDraft(name: ' Niche ', notes: ' Zero '),
      );
      expect(g.name, 'Niche');
      expect(g.notes, 'Zero');
      expect(g.archived, isFalse);
      expect(g.createdAt, t);
      expect(g.updatedAt, t);
      expect(await get(g.id), g);
    });

    test('blank notes are null, blank name is an ArgumentError', () async {
      final g = await repo.create(const GrinderDraft(name: 'A', notes: '  '));
      expect(g.notes, isNull);
      expect((await repo.create(const GrinderDraft(name: 'B'))).notes, isNull);
      await expectLater(
        repo.create(const GrinderDraft(name: ' ')),
        throwsArgumentError,
      );
      expect(await db.select(db.grinders).get(), hasLength(2));
    });

    test('the same name may repeat', () async {
      final a = await repo.create(const GrinderDraft(name: 'Same'));
      final b = await repo.create(const GrinderDraft(name: 'Same'));
      expect(a.id, isNot(b.id));
    });

    test('create-on-the-spot rows appear on the stream', () async {
      final seen = <List<String>>[];
      final sub = repo.watchAll().listen(
        (l) => seen.add([for (final g in l) g.id]),
      );
      await pumpEventQueue();
      expect(seen.last, isEmpty);
      final g = await repo.create(const GrinderDraft(name: 'New'));
      await pumpEventQueue();
      expect(seen.last, [g.id]);
      await sub.cancel();
    });
  });

  test('update changes name and notes, bumps updatedAt', () async {
    var clock = t;
    final r = GrindersRepository(db, now: () => clock);
    final g = await r.create(const GrinderDraft(name: 'A', notes: 'n'));
    clock = t.add(const Duration(days: 1));
    await r.update(g.id, const GrinderDraft(name: ' B ', notes: ' '));
    final u = await get(g.id);
    expect(u.name, 'B');
    expect(u.notes, isNull);
    expect(u.createdAt, t);
    expect(u.updatedAt, clock);
    await expectLater(
      r.update(g.id, const GrinderDraft(name: '')),
      throwsArgumentError,
    );
  });

  test('archive and restore bump updatedAt and keep the row', () async {
    var clock = t;
    final r = GrindersRepository(db, now: () => clock);
    final g = await r.create(const GrinderDraft(name: 'A'));
    clock = t.add(const Duration(hours: 2));
    await r.setArchived(g.id, true);
    var u = await get(g.id);
    expect(u.archived, isTrue);
    expect(u.updatedAt, clock);
    clock = t.add(const Duration(hours: 3));
    await r.setArchived(g.id, false);
    u = await get(g.id);
    expect(u.archived, isFalse);
    expect(u.updatedAt, clock);
  });

  group('delete', () {
    test('an unused grinder is deleted', () async {
      final g = await repo.create(const GrinderDraft(name: 'A'));
      await repo.delete(g.id);
      expect(await repo.watch(g.id).first, isNull);
    });

    test('a grinder used by a recipe is blocked', () async {
      final fx = Fixtures(db);
      final g = await repo.create(const GrinderDraft(name: 'A'));
      final method = await fx.method();
      final recipe = await fx.recipe(method, grinderId: g.id);
      await expectLater(repo.delete(g.id), throwsA(isA<InUseException>()));
      expect(await get(g.id), isNotNull);
      await (db.delete(db.recipes)..where((t) => t.id.equals(recipe))).go();
      await repo.delete(g.id);
      expect(await db.select(db.grinders).get(), isEmpty);
    });

    test('an archived grinder in use is still blocked', () async {
      final fx = Fixtures(db);
      final id = await fx.grinder(archived: true);
      await fx.recipe(await fx.method(), grinderId: id);
      await expectLater(repo.delete(id), throwsA(isA<InUseException>()));
    });

    test('another grinder in use does not block this one', () async {
      final fx = Fixtures(db);
      final used = await fx.grinder();
      final free = await fx.grinder();
      await fx.recipe(await fx.method(), grinderId: used);
      await repo.delete(free);
      expect(await db.select(db.grinders).get(), hasLength(1));
    });
  });

  group('scales (ADR-0035)', () {
    test('create and update store and clear the scales', () async {
      final g = await repo.create(
        const GrinderDraft(
          name: 'Comandante',
          clickMin: 0,
          clickMax: 40,
          clickStep: 0.5,
          rpmMin: 400,
          rpmMax: 1200,
        ),
      );
      expect(
        (g.clickMin, g.clickMax, g.clickStep, g.rpmMin, g.rpmMax),
        (0, 40, 0.5, 400, 1200),
      );
      await repo.update(
        g.id,
        const GrinderDraft(
          name: 'Comandante',
          clickMin: 1,
          clickMax: 3,
          clickStep: 1,
        ),
      );
      final u = await get(g.id);
      expect((u.clickMin, u.clickMax, u.clickStep), (1, 3, 1));
      expect((u.rpmMin, u.rpmMax), (null, null));
      await repo.update(g.id, const GrinderDraft(name: 'Comandante'));
      final c = await get(g.id);
      expect((c.clickMin, c.clickMax, c.clickStep), (null, null, null));
    });

    test('invalid scales are rejected and nothing is written', () async {
      await expectLater(
        repo.create(const GrinderDraft(name: 'A', clickMin: 0, clickMax: 10)),
        throwsArgumentError,
      );
      await expectLater(
        repo.create(const GrinderDraft(name: 'A', rpmMin: 500, rpmMax: 100)),
        throwsRangeError,
      );
      expect(await repo.watchAll().first, isEmpty);
      final g = await repo.create(const GrinderDraft(name: 'B'));
      await expectLater(
        repo.update(
          g.id,
          const GrinderDraft(
            name: 'B',
            clickMin: 0,
            clickMax: 10,
            clickStep: 0.3,
          ),
        ),
        throwsArgumentError,
      );
      expect((await get(g.id)).clickStep, isNull);
    });
  });
}
