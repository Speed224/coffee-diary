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

  group('rename details', () {
    test('bumps updatedAt, keeps createdAt and kind', () async {
      final db = createTestDb();
      final t = DateTime.utc(2026, 6, 1);
      final repo = CatalogRepository(db, now: () => t);
      final a = await repo.createCustom(CatalogKind.process, 'Frozen');
      final clock = t.add(const Duration(days: 2));
      await CatalogRepository(db, now: () => clock).rename(a.id, 'Iced');
      final row = await (db.select(
        db.catalogItems,
      )..where((x) => x.id.equals(a.id))).getSingle();
      expect(row.updatedAt, clock);
      expect(row.createdAt, t);
      expect(row.kind, CatalogKind.process);
    });

    test('renaming to its own label with other case is allowed', () async {
      final db = createTestDb();
      final repo = CatalogRepository(db);
      final a = await repo.createCustom(CatalogKind.process, 'frozen');
      await repo.rename(a.id, 'Frozen');
      final row = await (db.select(
        db.catalogItems,
      )..where((x) => x.id.equals(a.id))).getSingle();
      expect(row.label, 'Frozen');
    });

    test('the same label in another kind is not a duplicate', () async {
      final repo = CatalogRepository(createTestDb());
      final a = await repo.createCustom(CatalogKind.process, 'Frozen');
      await repo.createCustom(CatalogKind.flavor, 'Iced');
      await repo.rename(a.id, 'ICED');
    });

    test('duplicate is case-insensitive and keeps the old label', () async {
      final db = createTestDb();
      final repo = CatalogRepository(db);
      await repo.createCustom(CatalogKind.variety, 'Mine');
      final b = await repo.createCustom(CatalogKind.variety, 'Other');
      await expectLater(
        repo.rename(b.id, '  MINE '),
        throwsA(isA<DuplicateNameException>()),
      );
      final row = await (db.select(
        db.catalogItems,
      )..where((x) => x.id.equals(b.id))).getSingle();
      expect(row.label, 'Other');
    });

    test('unknown id is an ArgumentError', () async {
      final repo = CatalogRepository(createTestDb());
      await expectLater(repo.rename('nope', 'X'), throwsArgumentError);
    });

    test('exception types and messages', () {
      expect(const DuplicateNameException().toString(), contains('exists'));
      expect(const InUseException(), isA<Exception>());
      expect(const InUseException(), isNot(isA<DuplicateNameException>()));
    });
  });

  group('watchUsage', () {
    test('counts per item, per kind, and updates live', () async {
      final db = createTestDb();
      final repo = CatalogRepository(db);
      final fx = Fixtures(db);
      final c1 = await fx.coffee();
      final c2 = await fx.coffee();
      await fx.linkBuiltIn(c1, CatalogKind.flavor, 'honey');
      await fx.linkBuiltIn(c2, CatalogKind.flavor, 'honey');
      await fx.linkBuiltIn(c1, CatalogKind.flavor, 'cocoa');
      await fx.linkBuiltIn(c1, CatalogKind.origin, 'ET');
      final seen = <Map<String, int>>[];
      final sub = repo.watchUsage(CatalogKind.flavor).listen(seen.add);
      await pumpEventQueue();
      expect(seen.last, {'flavor:honey': 2, 'flavor:cocoa': 1});
      await fx.linkBuiltIn(c2, CatalogKind.flavor, 'cocoa');
      await pumpEventQueue();
      expect(seen.last, {'flavor:honey': 2, 'flavor:cocoa': 2});
      await sub.cancel();
    });

    test('is empty when nothing is used', () async {
      final repo = CatalogRepository(createTestDb());
      expect(await repo.watchUsage(CatalogKind.origin).first, isEmpty);
    });

    test('a deleted coffee stops counting', () async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final c = await fx.coffee();
      await fx.linkBuiltIn(c, CatalogKind.process, 'washed');
      await (db.delete(db.coffees)..where((t) => t.id.equals(c))).go();
      expect(
        await CatalogRepository(db).watchUsage(CatalogKind.process).first,
        isEmpty,
      );
    });
  });

  group('deleteCustom', () {
    test('removes an unused custom item', () async {
      final db = createTestDb();
      final repo = CatalogRepository(db);
      final item = await repo.createCustom(CatalogKind.flavor, 'Smoke');
      await repo.deleteCustom(item.id);
      expect(await db.select(db.catalogItems).get(), hasLength(total));
    });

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

    test('a built-in or unknown id is an ArgumentError', () async {
      final repo = CatalogRepository(createTestDb());
      await expectLater(repo.deleteCustom('flavor:honey'), throwsArgumentError);
      await expectLater(repo.deleteCustom('nope'), throwsArgumentError);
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

    test('with null removes the links and the value', () async {
      final db = createTestDb();
      final repo = CatalogRepository(db, now: () => DateTime.utc(2026, 7, 1));
      final fx = Fixtures(db);
      final custom = await repo.createCustom(CatalogKind.flavor, 'Smoke');
      final c = await fx.coffee();
      await fx.link(c, custom.id);
      await fx.linkBuiltIn(c, CatalogKind.flavor, 'honey');
      await repo.replace(custom.id, null);
      expect(await fx.linksOf(c), {'flavor:honey'});
      expect((await fx.readCoffee(c)).updatedAt, DateTime.utc(2026, 7, 1));
      expect(await db.select(db.catalogItems).get(), hasLength(total));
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

    test('multi kind: other values of the coffee are kept', () async {
      final db = createTestDb();
      final repo = CatalogRepository(db);
      final fx = Fixtures(db);
      final a = await repo.createCustom(CatalogKind.flavor, 'A');
      final b = await repo.createCustom(CatalogKind.flavor, 'B');
      final c = await fx.coffee();
      await fx.link(c, a.id);
      await fx.link(c, b.id);
      await fx.linkBuiltIn(c, CatalogKind.flavor, 'honey');
      await repo.replace(a.id, b.id);
      expect(await fx.linksOf(c), {b.id, 'flavor:honey'});
    });

    test('an unused value is simply deleted', () async {
      final db = createTestDb();
      final repo = CatalogRepository(db);
      final custom = await repo.createCustom(CatalogKind.process, 'Frozen');
      await repo.replace(custom.id, 'process:washed');
      expect(await db.select(db.catalogItems).get(), hasLength(total));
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

    test('usage counts coffees and ratings together', () async {
      final c = await fx.coffee();
      await fx.linkBuiltIn(c, CatalogKind.flavor, 'honey');
      await fx.rating(brew, 7, flavors: ['honey', 'berry']);
      final other = await fx.brew(null, 15);
      await fx.rating(other, 5, flavors: ['honey']);
      expect(await repo.watchUsage(CatalogKind.flavor).first, {
        'flavor:honey': 3,
        'flavor:berry': 1,
      });
      expect(await repo.watchUsage(CatalogKind.origin).first, isEmpty);
    });

    test('usage updates when a rating is added', () async {
      final seen = <Map<String, int>>[];
      final sub = repo.watchUsage(CatalogKind.flavor).listen(seen.add);
      await pumpEventQueue();
      expect(seen.last, isEmpty);
      await fx.rating(brew, 7, flavors: ['berry']);
      await pumpEventQueue();
      expect(seen.last, {'flavor:berry': 1});
      await sub.cancel();
    });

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

    test('replace moves rating links and bumps the rating updatedAt', () async {
      final a = await repo.createCustom(CatalogKind.flavor, 'A');
      final c = await fx.coffee();
      await fx.link(c, a.id);
      await fx.rating(brew, 7);
      await tag(brew, a.id);
      final untouched = await fx.brew(null, 10);
      await fx.rating(untouched, 4, flavors: ['berry']);
      await repo.replace(a.id, 'flavor:berry');
      expect(await tagsOf(brew), {'flavor:berry'});
      expect(await fx.linksOf(c), {'flavor:berry'});
      final ratings = await db.select(db.ratings).get();
      final byBrew = {for (final r in ratings) r.brewId: r.updatedAt};
      expect(byBrew[brew], later);
      expect(byBrew[untouched], fixtureTime);
      expect((await fx.readCoffee(c)).updatedAt, later);
    });

    test('replace without a target drops rating links', () async {
      final a = await repo.createCustom(CatalogKind.flavor, 'A');
      await fx.rating(brew, 7, flavors: ['berry']);
      await tag(brew, a.id);
      await repo.replace(a.id, null);
      expect(await tagsOf(brew), {'flavor:berry'});
      expect((await db.select(db.ratings).getSingle()).updatedAt, later);
    });

    test(
      'replace onto a value the rating already has keeps one link',
      () async {
        final a = await repo.createCustom(CatalogKind.flavor, 'A');
        await fx.rating(brew, 7, flavors: ['berry']);
        await tag(brew, a.id);
        await repo.replace(a.id, 'flavor:berry');
        expect(await tagsOf(brew), {'flavor:berry'});
      },
    );
  });
}
