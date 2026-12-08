import 'package:drift/drift.dart';

import '../../../core/catalog/catalog_kind.dart';
import '../../../core/catalog/catalog_rules.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/repository_exceptions.dart';
import '../../../core/photos/photo_janitor.dart';
import '../../../core/photos/photo_store.dart';
import '../../../core/stock/altitude.dart';
import '../../../core/stock/label_color.dart';
import '../../../core/stock/lots_repository.dart';
import '../../../core/utils/ids.dart';
import '../../../core/utils/text.dart';

/// Form values of a coffee (immutable); validated by the repository.
class CoffeeDraft {
  /// Creates a draft; [itemIds] holds the picked catalog ids per kind.
  const CoffeeDraft({
    required this.name,
    this.roaster,
    this.region,
    this.farm,
    this.notes,
    this.photoPath,
    this.altitude,
    this.labelColor,
    this.itemIds = const {},
  });

  /// Coffee name (required, non-blank).
  final String name;

  /// Roaster name.
  final String? roaster;

  /// Region within the origin country.
  final String? region;

  /// Farm or producer.
  final String? farm;

  /// Free notes.
  final String? notes;

  /// The photo as a relative path `photos/<uuid>.jpg` (null = no photo).
  final String? photoPath;

  /// Growing altitude (null = unknown), checked with [checkAltitude].
  final Altitude? altitude;

  /// The generated label's colour as a `LabelColor` name (null = Automatic,
  /// ADR-0052); checked with [checkLabelColor].
  final String? labelColor;

  /// Selected catalog item ids per kind (at most one for single kinds).
  final Map<CatalogKind, List<String>> itemIds;
}

/// A coffee with its resolved catalog values.
class CoffeeView {
  /// Creates a view.
  const CoffeeView({required this.coffee, required this.items});

  /// The coffee row.
  final Coffee coffee;

  /// Its catalog values per kind (kinds with no value are absent).
  final Map<CatalogKind, List<CatalogItem>> items;
}

/// Reads and writes coffees and their catalog links.
class CoffeesRepository {
  /// Creates a repository; [now] is injectable for tests. With [photos], a
  /// photo file that no coffee uses any more is deleted after the commit.
  CoffeesRepository(this._db, {DateTime Function()? now, this._photos})
    : _now = now ?? DateTime.now,
      _lots = LotsRepository(_db, now: now);

  final AppDatabase _db;
  final PhotoJanitor? _photos;
  final DateTime Function() _now;
  final LotsRepository _lots;

  /// Streams every coffee with its catalog values (unsorted).
  Stream<List<CoffeeView>> watchAll() => _viewsQuery().watch().map(_group);

  /// Streams one coffee; `null` once it no longer exists.
  Stream<CoffeeView?> watch(String id) =>
      _viewsQuery(id).watch().map((rows) => _group(rows).firstOrNull);

  /// Creates a coffee, its links and optionally its first bag; returns its id.
  Future<String> create(CoffeeDraft draft, {LotDraft? firstLot}) async {
    final fields = _checked(draft);
    final id = await _db.transaction(() async {
      final id = newId();
      final now = _now().toUtc();
      await _db
          .into(_db.coffees)
          .insert(
            CoffeesCompanion.insert(
              id: id,
              name: fields.name,
              createdAt: now,
              updatedAt: now,
              roaster: Value(fields.roaster),
              region: Value(fields.region),
              farm: Value(fields.farm),
              notes: Value(fields.notes),
              photoPath: Value(fields.photoPath),
              altitudeMinM: Value(draft.altitude?.minM),
              altitudeMaxM: Value(draft.altitude?.maxM),
              labelColor: Value(draft.labelColor),
            ),
          );
      await _insertLinks(id, draft);
      if (firstLot != null) await _lots.insert(id, firstLot);
      return id;
    });
    _committed(fields.photoPath);
    return id;
  }

  /// Marks coffee [id] as a favourite or not and bumps `updatedAt` (ADR-0058).
  ///
  /// Throws [NotFoundException] when the coffee does not exist.
  Future<void> setFavorite(String id, bool favorite) async {
    final rows = await (_db.update(_db.coffees)..where((t) => t.id.equals(id)))
        .write(
          CoffeesCompanion(
            favorite: Value(favorite),
            updatedAt: Value(_now().toUtc()),
          ),
        );
    if (rows == 0) throw const NotFoundException();
  }

  /// Replaces the fields and links of coffee [id] and bumps `updatedAt`.
  Future<void> update(String id, CoffeeDraft draft) async {
    final fields = _checked(draft);
    final old = await _db.transaction(() async {
      final before = await _photoOf(id);
      await (_db.update(_db.coffees)..where((t) => t.id.equals(id))).write(
        CoffeesCompanion(
          name: Value(fields.name),
          roaster: Value(fields.roaster),
          region: Value(fields.region),
          farm: Value(fields.farm),
          notes: Value(fields.notes),
          photoPath: Value(fields.photoPath),
          altitudeMinM: Value(draft.altitude?.minM),
          altitudeMaxM: Value(draft.altitude?.maxM),
          labelColor: Value(draft.labelColor),
          updatedAt: Value(_now().toUtc()),
        ),
      );
      await (_db.delete(
        _db.coffeeCatalogItems,
      )..where((t) => t.coffeeId.equals(id))).go();
      await _insertLinks(id, draft);
      return before;
    });
    _committed(fields.photoPath);
    if (old != fields.photoPath) await _photos?.release(old);
  }

  /// Adds a bag to coffee [id]; [photoPath] becomes its photo only if it has
  /// none (otherwise the file is released). Returns the bag id.
  Future<String> addBag(String id, LotDraft lot, {String? photoPath}) async {
    if (photoPath != null && !PhotoStore.pathPattern.hasMatch(photoPath)) {
      throw ArgumentError.value(photoPath, 'photoPath', 'not a photo path');
    }
    var kept = false;
    final lotId = await _db.transaction(() async {
      final lotId = await _lots.insert(id, lot);
      if (photoPath != null) {
        kept =
            await (_db.update(
              _db.coffees,
            )..where((t) => t.id.equals(id) & t.photoPath.isNull())).write(
              CoffeesCompanion(
                photoPath: Value(photoPath),
                updatedAt: Value(_now().toUtc()),
              ),
            ) >
            0;
      }
      return lotId;
    });
    if (kept) {
      _committed(photoPath);
    } else if (photoPath != null) {
      // The coffee got a photo meanwhile: this one is nobody's.
      _photos?.store.unpin(photoPath);
      await _photos?.release(photoPath);
    }
    return lotId;
  }

  /// Deletes coffee [id] with its bags and links; throws
  /// [CoffeeInUseException] (with the brew count) if any of its bags has
  /// brews.
  Future<void> delete(String id) async {
    final old = await _db.transaction(() async {
      final count = _db.brewLots.brewId.count(distinct: true);
      final used =
          await (_db.selectOnly(_db.brewLots).join([
                  innerJoin(
                    _db.lots,
                    _db.lots.id.equalsExp(_db.brewLots.lotId),
                  ),
                ])
                ..addColumns([count])
                ..where(_db.lots.coffeeId.equals(id)))
              .map((r) => r.read(count) ?? 0)
              .getSingle();
      if (used > 0) throw CoffeeInUseException(used);
      final photo = await _photoOf(id);
      await (_db.delete(_db.coffees)..where((t) => t.id.equals(id))).go();
      return photo;
    });
    await _photos?.release(old);
  }

  Future<String?> _photoOf(String id) async {
    final row =
        await (_db.selectOnly(_db.coffees)
              ..addColumns([_db.coffees.photoPath])
              ..where(_db.coffees.id.equals(id)))
            .getSingleOrNull();
    return row?.read(_db.coffees.photoPath);
  }

  /// The saved photo is referenced now: it no longer needs its pin.
  void _committed(String? photoPath) {
    if (photoPath != null) _photos?.store.unpin(photoPath);
  }

  ({
    String name,
    String? roaster,
    String? region,
    String? farm,
    String? notes,
    String? photoPath,
  })
  _checked(CoffeeDraft draft) {
    final name = requireName(draft.name);
    checkSingleValued(draft.itemIds);
    checkAltitude(draft.altitude?.minM, draft.altitude?.maxM);
    checkLabelColor(draft.labelColor);
    final photo = draft.photoPath;
    if (photo != null && !PhotoStore.pathPattern.hasMatch(photo)) {
      throw ArgumentError.value(photo, 'photoPath', 'not a photo path');
    }
    return (
      name: name,
      roaster: blankToNull(draft.roaster),
      region: blankToNull(draft.region),
      farm: blankToNull(draft.farm),
      notes: blankToNull(draft.notes),
      photoPath: photo,
    );
  }

  Future<void> _insertLinks(String coffeeId, CoffeeDraft draft) async {
    final ids = {for (final list in draft.itemIds.values) ...list};
    await _db.batch((batch) {
      batch.insertAll(_db.coffeeCatalogItems, [
        for (final itemId in ids)
          CoffeeCatalogItemsCompanion.insert(
            coffeeId: coffeeId,
            itemId: itemId,
          ),
      ]);
    });
  }

  JoinedSelectStatement<HasResultSet, dynamic> _viewsQuery([String? id]) {
    final query = _db.select(_db.coffees).join([
      leftOuterJoin(
        _db.coffeeCatalogItems,
        _db.coffeeCatalogItems.coffeeId.equalsExp(_db.coffees.id),
      ),
      leftOuterJoin(
        _db.catalogItems,
        _db.catalogItems.id.equalsExp(_db.coffeeCatalogItems.itemId),
      ),
    ]);
    if (id != null) query.where(_db.coffees.id.equals(id));
    return query;
  }

  List<CoffeeView> _group(List<TypedResult> rows) {
    final coffees = <String, Coffee>{};
    final items = <String, Map<CatalogKind, List<CatalogItem>>>{};
    for (final row in rows) {
      final coffee = row.readTable(_db.coffees);
      coffees[coffee.id] = coffee;
      final byKind = items.putIfAbsent(coffee.id, () => {});
      final item = row.readTableOrNull(_db.catalogItems);
      if (item != null) (byKind[item.kind] ??= []).add(item);
    }
    return [
      for (final e in coffees.entries)
        CoffeeView(coffee: e.value, items: items[e.key]!),
    ];
  }
}
