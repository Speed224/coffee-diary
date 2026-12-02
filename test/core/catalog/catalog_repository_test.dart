import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/repository_exceptions.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  final total = CatalogKind.values.fold<int>(
    0,
    (n, k) => n + k.builtInKeys.length,
  );

  test(
    'built-ins are present after opening, and seeding is idempotent',
    () async {
      final db = createTestDb();
      final repo = CatalogRepository(db);
      expect((await db.select(db.catalogItems).get()), hasLength(total));
      await repo.seedBuiltIns();
      await repo.seedBuiltIns();
      final rows = await db.select(db.catalogItems).get();
      expect(rows, hasLength(total));
      final et = rows.singleWhere((r) => r.id == 'origin:ET');
      expect(et.kind, CatalogKind.origin);
      expect(et.builtInKey, 'ET');
      expect(et.label, isNull);
      expect(et.createdAt, DateTime.utc(2026));
      expect(et.updatedAt, DateTime.utc(2026));
    },
  );

  group('deleteCustom', () {
    test('a used item is blocked and kept', () async {
      final db = createTestDb();
      final repo = CatalogRepository(db);
      final fx = Fixtures(db);
      final item = await repo.createCustom(CatalogKind.flavor, 'Smoke');
      await fx.link(await fx.coffee(), item.id);
      await expectLater(
        repo.deleteCustom(item.id),
        throwsA(isA<InUseException>()),
      );
      expect(await db.select(db.catalogItems).get(), hasLength(total + 1));
    });
  });

  group('replace', () {
    test('moves links and bumps only the affected coffees', () async {
      final db = createTestDb();
      final t = DateTime.utc(2026, 7, 1);
      final repo = CatalogRepository(db, now: () => t);
      final fx = Fixtures(db);
      final custom = await repo.createCustom(CatalogKind.process, 'Frozen');
      final used = await fx.coffee();
      final other = await fx.coffee();
      await fx.link(used, custom.id);
      await fx.linkBuiltIn(other, CatalogKind.process, 'natural');
      await repo.replace(custom.id, 'process:washed');
      expect(await fx.linksOf(used), {'process:washed'});
      expect(await fx.linksOf(other), {'process:natural'});
      expect((await fx.readCoffee(used)).updatedAt, t);
      expect((await fx.readCoffee(other)).updatedAt, fixtureTime);
      expect(
        await (db.select(
          db.catalogItems,
        )..where((x) => x.id.equals(custom.id))).get(),
        isEmpty,
      );
    });
  });

  test('custom labels are unique ignoring case and accents', () async {
    final repo = CatalogRepository(createTestDb());
    final etiopia = await repo.createCustom(CatalogKind.variety, 'Etiópia');
    final again = await repo.createCustom(CatalogKind.variety, 'etiopia');
    expect(again.id, etiopia.id);
    expect(again.label, 'Etiópia');
    final other = await repo.createCustom(CatalogKind.variety, 'Caffè');
    await expectLater(
      repo.rename(other.id, 'ETIOPIA'),
      throwsA(isA<DuplicateNameException>()),
    );
  });
}
