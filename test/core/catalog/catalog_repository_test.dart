import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/db/repository_exceptions.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  final total = CatalogKind.values.fold<int>(
    0,
    (n, k) => n + k.builtInKeys.length,
  );

  test('builtInId is kind:key', () {
    expect(CatalogRepository.builtInId(CatalogKind.origin, 'ET'), 'origin:ET');
  });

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

  test('every kind has unique built-in keys', () {
    for (final kind in CatalogKind.values) {
      expect(kind.builtInKeys.toSet(), hasLength(kind.builtInKeys.length));
    }
  });

  test('createCustom trims and stores a custom item', () async {
    final db = createTestDb();
    final repo = CatalogRepository(db, now: () => DateTime.utc(2026, 5, 1));
    final item = await repo.createCustom(CatalogKind.process, '  Frozen  ');
    expect(item.label, 'Frozen');
    expect(item.builtInKey, isNull);
    expect(item.kind, CatalogKind.process);
    expect(item.createdAt, DateTime.utc(2026, 5, 1));
    expect(await db.select(db.catalogItems).get(), hasLength(total + 1));
  });

  test('createCustom rejects blank labels', () async {
    final repo = CatalogRepository(createTestDb());
    expect(
      () => repo.createCustom(CatalogKind.process, '   '),
      throwsArgumentError,
    );
    expect(
      () => repo.createCustom(CatalogKind.process, ''),
      throwsArgumentError,
    );
  });

  test('createCustom dedupes case-insensitively within a kind', () async {
    final db = createTestDb();
    final repo = CatalogRepository(db);
    final a = await repo.createCustom(CatalogKind.process, 'Frozen');
    final b = await repo.createCustom(CatalogKind.process, ' fROZEN ');
    expect(b.id, a.id);
    final other = await repo.createCustom(CatalogKind.flavor, 'Frozen');
    expect(other.id, isNot(a.id));
    expect(await db.select(db.catalogItems).get(), hasLength(total + 2));
  });

  test('createCustom does not dedupe against built-in keys', () async {
    final repo = CatalogRepository(createTestDb());
    final item = await repo.createCustom(CatalogKind.process, 'washed');
    expect(item.id, isNot('process:washed'));
    expect(item.label, 'washed');
  });

  test('watch returns only the requested kind and emits on create', () async {
    final db = createTestDb();
    final repo = CatalogRepository(db);
    final emissions = <List<String>>[];
    final sub = repo
        .watch(CatalogKind.roastLevel)
        .listen((l) => emissions.add([for (final i in l) i.id]));
    await pumpEventQueue();
    expect(
      emissions.last,
      hasLength(CatalogKind.roastLevel.builtInKeys.length),
    );
    expect(emissions.last.every((id) => id.startsWith('roastLevel:')), isTrue);
    final custom = await repo.createCustom(CatalogKind.roastLevel, 'Burnt');
    await pumpEventQueue();
    expect(emissions.last, contains(custom.id));
    await sub.cancel();
  });

  group('rename, usage, delete and replace', () {
    test('rename trims, rejects blank, duplicates and built-ins', () async {
      final db = createTestDb();
      final repo = CatalogRepository(db);
      final a = await repo.createCustom(CatalogKind.process, 'Frozen');
      final b = await repo.createCustom(CatalogKind.process, 'Smoked');
      await repo.rename(a.id, '  Iced ');
      final row = await (db.select(
        db.catalogItems,
      )..where((t) => t.id.equals(a.id))).getSingle();
      expect(row.label, 'Iced');
      await expectLater(repo.rename(a.id, ' '), throwsArgumentError);
      await expectLater(
        repo.rename(b.id, 'iced'),
        throwsA(isA<DuplicateNameException>()),
      );
      await expectLater(
        repo.rename('process:washed', 'X'),
        throwsArgumentError,
      );
    });

    test('usage, deleteCustom and replace', () async {
      final db = createTestDb();
      final repo = CatalogRepository(db);
      final fx = Fixtures(db);
      final custom = await repo.createCustom(CatalogKind.process, 'Frozen');
      final c1 = await fx.coffee();
      final c2 = await fx.coffee();
      for (final c in [c1, c2]) {
        await db
            .into(db.coffeeCatalogItems)
            .insert(
              CoffeeCatalogItemsCompanion.insert(
                coffeeId: c,
                itemId: custom.id,
              ),
            );
      }
      expect(await repo.watchUsage(CatalogKind.process).first, {custom.id: 2});
      await expectLater(
        repo.deleteCustom(custom.id),
        throwsA(isA<InUseException>()),
      );
      await expectLater(
        repo.replace(custom.id, 'origin:ET'),
        throwsArgumentError,
      );
      await repo.replace(custom.id, 'process:washed');
      expect(await repo.watchUsage(CatalogKind.process).first, {
        'process:washed': 2,
      });
      final coffee = await (db.select(
        db.coffees,
      )..where((t) => t.id.equals(c1))).getSingle();
      expect(coffee.updatedAt.isAfter(fixtureTime), isTrue);
      final other = await repo.createCustom(CatalogKind.process, 'Other');
      await repo.deleteCustom(other.id);
      await expectLater(
        repo.deleteCustom('process:washed'),
        throwsArgumentError,
      );
    });
  });
}
