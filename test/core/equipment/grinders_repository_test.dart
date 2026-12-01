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
  });

  group('delete', () {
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
  });
}
