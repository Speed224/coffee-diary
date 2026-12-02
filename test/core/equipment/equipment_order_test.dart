import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/built_in_method.dart';
import 'package:coffee_diary/core/equipment/equipment_order.dart';
import 'package:coffee_diary/core/equipment/grinders_repository.dart';
import 'package:coffee_diary/core/equipment/methods_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_db.dart';

// User order of methods and grinders (ADR-0038): new rows go last, reorder
// writes only the rows that move and bumps their updatedAt.
void main() {
  final created = DateTime.utc(2026, 5, 1);
  final moved = DateTime.utc(2026, 5, 2);

  test('methods: built-ins first, a new one last, reorder', () async {
    final db = createTestDb();
    var now = created;
    final repo = MethodsRepository(db, now: () => now);
    await repo.seedBuiltIns();
    const initial = MethodDraft.initial;
    final kalita = await repo.create(
      MethodDraft(
        name: 'Kalita',
        icon: initial.icon,
        fields: initial.fields,
        ratioBasis: initial.ratioBasis,
      ),
    );
    Future<List<BrewMethod>> sorted() async =>
        (await db.select(db.brewMethods).get())..sort(compareMethods);

    final before = await sorted();
    expect(before.map((m) => m.builtInKey).take(BuiltInMethod.values.length), [
      for (final m in BuiltInMethod.values) m.name,
    ]);
    expect(before.last.id, kalita);
    expect(before.last.sortOrder, BuiltInMethod.values.length);

    now = moved;
    final espresso = MethodsRepository.builtInId(BuiltInMethod.espresso);
    await repo.reorder([espresso]);
    final after = await sorted();
    expect(after.take(3).map((m) => m.builtInKey), [
      'espresso',
      'v60',
      'chemex',
    ]);
    expect(
      [for (final m in after) m.sortOrder],
      [for (var i = 0; i < after.length; i++) i],
    );
    expect(after.first.updatedAt, moved);
    // Rows that keep their place are untouched.
    expect((after.last.id, after.last.updatedAt), (kalita, created));
  });

  test('grinders: a new one last, unknown ids ignored on reorder', () async {
    final db = createTestDb();
    final repo = GrindersRepository(db, now: () => created);
    final z = await repo.create(const GrinderDraft(name: 'Zeta'));
    final a = await repo.create(const GrinderDraft(name: 'alpha'));
    final c = await repo.create(const GrinderDraft(name: 'Comandante'));
    expect([z.sortOrder, a.sortOrder, c.sortOrder], [0, 1, 2]);

    await repo.reorder([c.id, 'gone', c.id, z.id]);
    final ids = sortByUserOrder(await db.select(db.grinders).get())
        .map((g) => g.id);
    expect(ids, [c.id, z.id, a.id]);
  });
}
