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

    test('multi kind: coffee already has the target, no PK clash', () async {
      final db = createTestDb();
      final repo = CatalogRepository(db);
      final fx = Fixtures(db);
      expect(CatalogKind.variety.multiple, isTrue);
      final typo = await repo.createCustom(CatalogKind.variety, 'Gesha');
      final both = await fx.coffee();
      final onlyTypo = await fx.coffee();
      await fx.link(both, typo.id);
      await fx.linkBuiltIn(both, CatalogKind.variety, 'gesha');
      await fx.link(onlyTypo, typo.id);
      await repo.replace(typo.id, 'variety:gesha');
      expect(await fx.linksOf(both), {'variety:gesha'});
      expect(await fx.linksOf(onlyTypo), {'variety:gesha'});
      expect(await repo.watchUsage(CatalogKind.variety).first, {
        'variety:gesha': 2,
      });
    });

    test('invalid targets are ArgumentErrors and change nothing', () async {
      final db = createTestDb();
      final repo = CatalogRepository(db);
      final fx = Fixtures(db);
      final custom = await repo.createCustom(CatalogKind.process, 'Frozen');
      final c = await fx.coffee();
      await fx.link(c, custom.id);
      for (final target in ['origin:ET', custom.id, 'nope']) {
        await expectLater(
          repo.replace(custom.id, target),
          throwsArgumentError,
          reason: target,
        );
      }
      await expectLater(
        repo.replace('process:washed', 'process:natural'),
        throwsArgumentError,
      );
      expect(await fx.linksOf(c), {custom.id});
      expect((await fx.readCoffee(c)).updatedAt, fixtureTime);
    });
  });

  group('rating links', () {
    late AppDatabase db;
    late CatalogRepository repo;
    late Fixtures fx;
    late String brew;
    final later = DateTime.utc(2026, 5, 1);

    setUp(() async {
      db = createTestDb();
      repo = CatalogRepository(db, now: () => later);
      fx = Fixtures(db);
      brew = await fx.brew(null, 15);
    });

    Future<void> tag(String brewId, String itemId) => db
        .into(db.ratingFlavorTags)
        .insert(
          RatingFlavorTagsCompanion.insert(brewId: brewId, itemId: itemId),
        );

    Future<Set<String>> tagsOf(String brewId) async => {
      for (final t in await (db.select(
        db.ratingFlavorTags,
      )..where((r) => r.brewId.equals(brewId))).get())
        t.itemId,
    };

    test('deleteCustom is blocked by a rating link', () async {
      final custom = await repo.createCustom(CatalogKind.flavor, 'Jammy');
      await fx.rating(brew, 7);
      await tag(brew, custom.id);
      await expectLater(
        repo.deleteCustom(custom.id),
        throwsA(isA<InUseException>()),
      );
      expect(await tagsOf(brew), {custom.id});
    });
  });
}
