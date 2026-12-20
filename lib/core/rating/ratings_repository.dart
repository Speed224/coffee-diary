import 'package:drift/drift.dart';

import '../catalog/catalog_kind.dart';
import '../db/app_database.dart';
import '../db/repository_exceptions.dart';
import 'rating.dart';

/// A rating with its flavor tags (detail, rating screen, share card).
class RatingEntry {
  /// Creates an entry.
  const RatingEntry({required this.rating, required this.flavors});

  /// The rating row.
  final Rating rating;

  /// Its flavor tags (unsorted; sort with `sortCatalog`).
  final List<CatalogItem> flavors;

  /// The attribute scores that are set.
  Map<RatingAttribute, int> get scores => {
    for (final a in RatingAttribute.values)
      if (_scoreOf(rating, a) case final int s) a: s,
  };

  /// The draft that would save this rating unchanged.
  RatingDraft toDraft() => RatingDraft(
    overall: rating.overall,
    scores: scores,
    flavorIds: [for (final f in flavors) f.id],
    notes: rating.notes,
  );
}

/// Attribute to column, read side. With [_scoreColumns] the only place that
/// knows which column holds which attribute.
int? _scoreOf(Rating r, RatingAttribute a) => switch (a) {
  RatingAttribute.aroma => r.aroma,
  RatingAttribute.acidity => r.acidity,
  RatingAttribute.body => r.body,
  RatingAttribute.sweetness => r.sweetness,
  RatingAttribute.aftertaste => r.aftertaste,
};

/// Attribute to column, write side.
({
  Value<int?> aroma,
  Value<int?> acidity,
  Value<int?> body,
  Value<int?> sweetness,
  Value<int?> aftertaste,
})
_scoreColumns(Map<RatingAttribute, int> scores) => (
  aroma: Value(scores[RatingAttribute.aroma]),
  acidity: Value(scores[RatingAttribute.acidity]),
  body: Value(scores[RatingAttribute.body]),
  sweetness: Value(scores[RatingAttribute.sweetness]),
  aftertaste: Value(scores[RatingAttribute.aftertaste]),
);

/// Reads and writes ratings; the only code that writes the `ratings` and
/// `rating_flavor_tags` tables (ADR-0015).
class RatingsRepository {
  /// Creates a repository; [now] is injectable for tests.
  RatingsRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  /// Streams the rating of brew [brewId] with its tags, or null when the
  /// brew is not rated.
  Stream<RatingEntry?> watch(String brewId) {
    final tags = _db.ratingFlavorTags;
    final items = _db.catalogItems;
    final query = _db.select(_db.ratings).join([
      leftOuterJoin(tags, tags.brewId.equalsExp(_db.ratings.brewId)),
      leftOuterJoin(items, items.id.equalsExp(tags.itemId)),
    ])..where(_db.ratings.brewId.equals(brewId));
    return query.watch().map((rows) {
      if (rows.isEmpty) return null;
      return RatingEntry(
        rating: rows.first.readTable(_db.ratings),
        flavors: [for (final r in rows) ?r.readTableOrNull(items)],
      );
    });
  }

  /// Streams, for every rated brew with built-in flavour tags, the
  /// `builtInKey`s of those tags (custom flavours have none and are ignored).
  Stream<Map<String, Set<String>>> watchFlavorKeysByBrew() {
    final tags = _db.ratingFlavorTags;
    final items = _db.catalogItems;
    final query = _db.select(tags).join([
      innerJoin(items, items.id.equalsExp(tags.itemId)),
    ])..where(items.builtInKey.isNotNull());
    return query.watch().map((rows) {
      final out = <String, Set<String>>{};
      for (final r in rows) {
        out
            .putIfAbsent(r.readTable(tags).brewId, () => {})
            .add(r.readTable(items).builtInKey!);
      }
      return out;
    });
  }

  /// Creates or replaces the rating of brew [brewId] and its flavor tags.
  ///
  /// Keeps `createdAt` of an existing rating and bumps `updatedAt`. Throws
  /// [NotFoundException] when the brew or a flavor does not exist, a
  /// [RangeError] for a score outside 1..10 and an [ArgumentError] for an id
  /// that is not a flavor value. Nothing is written on failure.
  Future<void> save(String brewId, RatingDraft draft) =>
      _db.transaction(() async {
        final brews =
            await (_db.selectOnly(_db.brews)
                  ..addColumns([_db.brews.id])
                  ..where(_db.brews.id.equals(brewId))
                  ..limit(1))
                .get();
        if (brews.isEmpty) throw const NotFoundException();
        final d = checkRating(draft);
        final found = await (_db.select(
          _db.catalogItems,
        )..where((t) => t.id.isIn(d.flavorIds))).get();
        if (found.length != d.flavorIds.length) {
          throw const NotFoundException();
        }
        if (found.any((i) => i.kind != CatalogKind.flavor)) {
          throw ArgumentError.value(
            d.flavorIds,
            'flavorIds',
            'not all flavor values',
          );
        }
        final now = _now().toUtc();
        final scores = _scoreColumns(d.scores);
        final existing = await (_db.select(
          _db.ratings,
        )..where((t) => t.brewId.equals(brewId))).getSingleOrNull();
        if (existing == null) {
          await _db
              .into(_db.ratings)
              .insert(
                RatingsCompanion.insert(
                  brewId: brewId,
                  overall: d.overall,
                  aroma: scores.aroma,
                  acidity: scores.acidity,
                  body: scores.body,
                  sweetness: scores.sweetness,
                  aftertaste: scores.aftertaste,
                  notes: Value(d.notes),
                  createdAt: now,
                  updatedAt: now,
                ),
              );
        } else {
          await (_db.update(
            _db.ratings,
          )..where((t) => t.brewId.equals(brewId))).write(
            RatingsCompanion(
              overall: Value(d.overall),
              aroma: scores.aroma,
              acidity: scores.acidity,
              body: scores.body,
              sweetness: scores.sweetness,
              aftertaste: scores.aftertaste,
              notes: Value(d.notes),
              updatedAt: Value(now),
            ),
          );
        }
        await (_db.delete(
          _db.ratingFlavorTags,
        )..where((t) => t.brewId.equals(brewId))).go();
        await _db.batch(
          (b) => b.insertAll(_db.ratingFlavorTags, [
            for (final id in d.flavorIds)
              RatingFlavorTagsCompanion.insert(brewId: brewId, itemId: id),
          ]),
        );
      });

  /// Removes the rating of brew [brewId] and its tags.
  ///
  /// Throws [NotFoundException] when the brew is not rated.
  Future<void> delete(String brewId) => _db.transaction(() async {
    final removed = await (_db.delete(
      _db.ratings,
    )..where((t) => t.brewId.equals(brewId))).go();
    if (removed == 0) throw const NotFoundException();
  });
}
