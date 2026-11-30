import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/db/repository_exceptions.dart';
import 'package:coffee_diary/core/rating/rating.dart';
import 'package:coffee_diary/core/rating/ratings_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late Fixtures fx;
  late RatingsRepository repo;
  late String brew;
  var clock = DateTime.utc(2026, 4, 1, 9);

  String flavor(String key) =>
      CatalogRepository.builtInId(CatalogKind.flavor, key);

  setUp(() async {
    clock = DateTime.utc(2026, 4, 1, 9);
    db = createTestDb();
    fx = Fixtures(db);
    repo = RatingsRepository(db, now: () => clock);
    brew = await fx.brew(null, 15);
  });

  Future<Rating> row() => db.select(db.ratings).getSingle();

  test('save creates a rating with scores, notes and tags', () async {
    await repo.save(
      brew,
      RatingDraft(
        overall: 8,
        scores: const {RatingAttribute.aroma: 7, RatingAttribute.aftertaste: 9},
        flavorIds: [flavor('berry'), flavor('honey')],
        notes: ' Jammy ',
      ),
    );
    final r = await row();
    expect((r.brewId, r.overall, r.aroma, r.acidity), (brew, 8, 7, null));
    expect((r.body, r.sweetness, r.aftertaste), (null, null, 9));
    expect(r.notes, 'Jammy');
    expect((r.createdAt, r.updatedAt), (clock, clock));
    final entry = (await repo.watch(brew).first)!;
    expect(entry.flavors.map((f) => f.id).toSet(), {
      flavor('berry'),
      flavor('honey'),
    });
    expect(entry.scores, {
      RatingAttribute.aroma: 7,
      RatingAttribute.aftertaste: 9,
    });
    expect(entry.toDraft().notes, 'Jammy');
  });

  test('update keeps createdAt, bumps updatedAt and replaces tags', () async {
    await repo.save(
      brew,
      RatingDraft(
        overall: 5,
        scores: const {RatingAttribute.body: 4},
        flavorIds: [flavor('berry')],
      ),
    );
    final created = clock;
    clock = clock.add(const Duration(hours: 1));
    await repo.save(
      brew,
      RatingDraft(overall: 9, flavorIds: [flavor('cocoa')]),
    );
    final r = await row();
    expect(r.overall, 9);
    expect(r.body, isNull);
    expect(r.createdAt, created);
    expect(r.updatedAt, clock);
    final tags = await db.select(db.ratingFlavorTags).get();
    expect(tags.map((t) => t.itemId), [flavor('cocoa')]);
  });

  test('missing brew throws NotFoundException and writes nothing', () async {
    await expectLater(
      repo.save('nope', const RatingDraft(overall: 5)),
      throwsA(isA<NotFoundException>()),
    );
    expect(await db.select(db.ratings).get(), isEmpty);
  });

  test('invalid drafts write nothing', () async {
    await expectLater(
      repo.save(brew, const RatingDraft(overall: 11)),
      throwsRangeError,
    );
    await expectLater(
      repo.save(brew, const RatingDraft(overall: 5, flavorIds: ['nope'])),
      throwsA(isA<NotFoundException>()),
    );
    await expectLater(
      repo.save(
        brew,
        RatingDraft(
          overall: 5,
          flavorIds: [CatalogRepository.builtInId(CatalogKind.origin, 'ET')],
        ),
      ),
      throwsArgumentError,
    );
    expect(await db.select(db.ratings).get(), isEmpty);
    expect(await db.select(db.ratingFlavorTags).get(), isEmpty);
  });

  test('a failed update leaves the old rating and tags', () async {
    await repo.save(
      brew,
      RatingDraft(overall: 6, flavorIds: [flavor('berry')]),
    );
    await expectLater(
      repo.save(brew, RatingDraft(overall: 0, flavorIds: [flavor('honey')])),
      throwsRangeError,
    );
    expect((await row()).overall, 6);
    expect(
      (await db.select(db.ratingFlavorTags).get()).single.itemId,
      flavor('berry'),
    );
  });

  test('delete removes the rating and its tags; missing throws', () async {
    await repo.save(
      brew,
      RatingDraft(overall: 6, flavorIds: [flavor('berry')]),
    );
    await repo.delete(brew);
    expect(await db.select(db.ratings).get(), isEmpty);
    expect(await db.select(db.ratingFlavorTags).get(), isEmpty);
    await expectLater(repo.delete(brew), throwsA(isA<NotFoundException>()));
  });

  test('deleting the brew cascades the rating and its tags', () async {
    await fx.rating(brew, 7, flavors: ['berry']);
    await (db.delete(db.brews)..where((t) => t.id.equals(brew))).go();
    expect(await db.select(db.ratings).get(), isEmpty);
    expect(await db.select(db.ratingFlavorTags).get(), isEmpty);
  });

  test('watch is null when unrated and emits on save', () async {
    final seen = <RatingEntry?>[];
    final sub = repo.watch(brew).listen(seen.add);
    await pumpEventQueue();
    expect(seen.last, isNull);
    await repo.save(brew, const RatingDraft(overall: 4));
    await pumpEventQueue();
    expect(seen.last!.rating.overall, 4);
    expect(seen.last!.flavors, isEmpty);
    await sub.cancel();
  });

  test('a flavor in use by a rating cannot be deleted (RESTRICT)', () async {
    final custom = await CatalogRepository(db)
        .createCustom(CatalogKind.flavor, 'Jammy');
    await repo.save(brew, RatingDraft(overall: 6, flavorIds: [custom.id]));
    await expectLater(
      db.customStatement('DELETE FROM catalog_items WHERE id = ?', [custom.id]),
      throwsA(anything),
    );
  });
}
