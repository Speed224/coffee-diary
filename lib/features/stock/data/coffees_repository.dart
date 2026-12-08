import 'package:drift/drift.dart';

import '../../../core/catalog/catalog_kind.dart';
import '../../../core/catalog/catalog_rules.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/repository_exceptions.dart';
import '../../../core/photos/photo_janitor.dart';
import '../../../core/photos/photo_store.dart';
import '../../../core/stock/altitude.dart';
import '../../../core/stock/coffee_origins.dart';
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
    this.farm,
    this.notes,
    this.photoPath,
    this.labelColor,
    this.itemIds = const {},
    this.origins = const [],
  });

  /// Coffee name (required, non-blank).
  final String name;

  /// Roaster name.
  final String? roaster;

  /// Farm or producer.
  final String? farm;

  /// Free notes.
  final String? notes;

  /// The photo as a relative path `photos/<uuid>.jpg` (null = no photo).
  final String? photoPath;

  /// The generated label's colour as a `LabelColor` name (null = Automatic,
  /// ADR-0052); checked with [checkLabelColor].
  final String? labelColor;

  /// Selected catalog item ids per kind of the coffee itself (roast level,
  /// flavours; at most one for single kinds).
  final Map<CatalogKind, List<String>> itemIds;

  /// The origins in order (R20): 0..[maxCoffeeOrigins]; an origin with no
  /// value at all is not saved (RB6).
  final List<CoffeeOriginDraft> origins;
}

/// Form values of one origin of a coffee (R20, ADR-0060).
class CoffeeOriginDraft {
  /// Creates a draft; [itemIds] holds the picked ids of the origin's kinds.
  const CoffeeOriginDraft({
    this.percent,
    this.region,
    this.altitude,
    this.itemIds = const {},
  });

  /// Whole percent 1-100, only with two or more origins (null = equal share).
  final int? percent;

  /// Region within the country.
  final String? region;

  /// Growing altitude (null = unknown), checked with [checkAltitude].
  final Altitude? altitude;

  /// Picked catalog ids per origin kind (species, country, process,
  /// varieties).
  final Map<CatalogKind, List<String>> itemIds;

  /// Whether nothing is set (RB6).
  bool get isEmpty =>
      percent == null &&
      blankToNull(region) == null &&
      altitude == null &&
      itemIds.values.every((ids) => ids.isEmpty);
}

/// One origin of a coffee with its catalog values (R20).
class CoffeeOriginView {
  /// Creates a view.
  const CoffeeOriginView({required this.origin, required this.items});

  /// The origin row.
  final CoffeeOrigin origin;

  /// Its catalog values per origin kind (kinds with no value are absent).
  final Map<CatalogKind, List<CatalogItem>> items;

  /// Growing altitude, or null.
  Altitude? get altitude =>
      Altitude.of(origin.altitudeMinM, origin.altitudeMaxM);
}

/// A coffee with its resolved catalog values.
class CoffeeView {
  /// Creates a view.
  const CoffeeView({
    required this.coffee,
    required this.items,
    this.origins = const [],
  });

  /// The coffee row.
  final Coffee coffee;

  /// Its catalog values per kind (kinds with no value are absent): the
  /// coffee's own and those of every origin, deduplicated, in origin order.
  final Map<CatalogKind, List<CatalogItem>> items;

  /// Its origins in order (R20); empty = nothing known about the origin.
  final List<CoffeeOriginView> origins;

  /// Whether it is a roaster blend (two or more origins).
  bool get isBlend => origins.length > 1;

  /// The effective share (0-1) of each origin (RB5).
  List<double> get shares =>
      originShares([for (final o in origins) o.origin.percent]);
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
  Stream<List<CoffeeView>> watchAll() => _watchViews();

  /// Streams one coffee; `null` once it no longer exists.
  Stream<CoffeeView?> watch(String id) =>
      _watchViews(id).map((views) => views.firstOrNull);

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
              farm: Value(fields.farm),
              notes: Value(fields.notes),
              photoPath: Value(fields.photoPath),
              labelColor: Value(draft.labelColor),
            ),
          );
      await _insertLinks(id, draft, fields.origins);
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
          farm: Value(fields.farm),
          notes: Value(fields.notes),
          photoPath: Value(fields.photoPath),
          labelColor: Value(draft.labelColor),
          updatedAt: Value(_now().toUtc()),
        ),
      );
      await (_db.delete(
        _db.coffeeCatalogItems,
      )..where((t) => t.coffeeId.equals(id))).go();
      // The origin items go with their origins (cascade).
      await (_db.delete(
        _db.coffeeOrigins,
      )..where((t) => t.coffeeId.equals(id))).go();
      await _insertLinks(id, draft, fields.origins);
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
    String? farm,
    String? notes,
    String? photoPath,
    List<({CoffeeOriginDraft draft, String? region, int? percent})> origins,
  })
  _checked(CoffeeDraft draft) {
    final name = requireName(draft.name);
    checkSingleValued(draft.itemIds);
    checkLabelColor(draft.labelColor);
    for (final kind in draft.itemIds.keys) {
      if (kind.perOrigin) {
        throw ArgumentError.value(kind, 'itemIds', 'belongs to an origin');
      }
    }
    final filled = [
      for (final o in draft.origins)
        if (!o.isEmpty) o,
    ];
    // A lone origin has no percentage: a blank second block must not make
    // the first one's percentage fail the save.
    final origins = filled.length == 1 && filled.first.percent != null
        ? [
            CoffeeOriginDraft(
              region: filled.first.region,
              altitude: filled.first.altitude,
              itemIds: filled.first.itemIds,
            ),
          ]
        : filled;
    for (final o in origins) {
      checkSingleValued(o.itemIds);
      checkAltitude(o.altitude?.minM, o.altitude?.maxM);
      for (final kind in o.itemIds.keys) {
        if (!kind.perOrigin) {
          throw ArgumentError.value(kind, 'itemIds', 'belongs to the coffee');
        }
      }
    }
    checkOriginPercents([for (final o in origins) o.percent]);
    final photo = draft.photoPath;
    if (photo != null && !PhotoStore.pathPattern.hasMatch(photo)) {
      throw ArgumentError.value(photo, 'photoPath', 'not a photo path');
    }
    return (
      name: name,
      roaster: blankToNull(draft.roaster),
      farm: blankToNull(draft.farm),
      notes: blankToNull(draft.notes),
      photoPath: photo,
      origins: [
        for (final o in origins)
          (draft: o, region: blankToNull(o.region), percent: o.percent),
      ],
    );
  }

  Future<void> _insertLinks(
    String coffeeId,
    CoffeeDraft draft,
    List<({CoffeeOriginDraft draft, String? region, int? percent})> origins,
  ) async {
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
    for (final (i, o) in origins.indexed) {
      final id = newId();
      await _db
          .into(_db.coffeeOrigins)
          .insert(
            CoffeeOriginsCompanion.insert(
              id: id,
              coffeeId: coffeeId,
              position: i,
              percent: Value(origins.length > 1 ? o.percent : null),
              region: Value(o.region),
              altitudeMinM: Value(o.draft.altitude?.minM),
              altitudeMaxM: Value(o.draft.altitude?.maxM),
            ),
          );
      final itemIds = {for (final list in o.draft.itemIds.values) ...list};
      await _db.batch((batch) {
        batch.insertAll(_db.coffeeOriginItems, [
          for (final itemId in itemIds)
            CoffeeOriginItemsCompanion.insert(originId: id, itemId: itemId),
        ]);
      });
    }
  }

  /// One stream of views: any change to a coffee, an origin or their links
  /// (or the catalog) reloads them (the rows are joined in Dart, so the
  /// coffee's and the origins' link tables do not multiply each other).
  Stream<List<CoffeeView>> _watchViews([String? id]) => _db
      .customSelect(
        'SELECT 1',
        readsFrom: {
          _db.coffees,
          _db.coffeeCatalogItems,
          _db.coffeeOrigins,
          _db.coffeeOriginItems,
          _db.catalogItems,
        },
      )
      .watch()
      .asyncMap((_) => _loadViews(id));

  Future<List<CoffeeView>> _loadViews(String? id) async {
    final coffeeQuery = _db.select(_db.coffees).join([
      leftOuterJoin(
        _db.coffeeCatalogItems,
        _db.coffeeCatalogItems.coffeeId.equalsExp(_db.coffees.id),
      ),
      leftOuterJoin(
        _db.catalogItems,
        _db.catalogItems.id.equalsExp(_db.coffeeCatalogItems.itemId),
      ),
    ]);
    final originQuery = _db.select(_db.coffeeOrigins).join([
      leftOuterJoin(
        _db.coffeeOriginItems,
        _db.coffeeOriginItems.originId.equalsExp(_db.coffeeOrigins.id),
      ),
      leftOuterJoin(
        _db.catalogItems,
        _db.catalogItems.id.equalsExp(_db.coffeeOriginItems.itemId),
      ),
    ])..orderBy([OrderingTerm.asc(_db.coffeeOrigins.position)]);
    if (id != null) {
      coffeeQuery.where(_db.coffees.id.equals(id));
      originQuery.where(_db.coffeeOrigins.coffeeId.equals(id));
    }
    final coffeeRows = await coffeeQuery.get();
    final originRows = await originQuery.get();

    final coffees = <String, Coffee>{};
    final own = <String, List<CatalogItem>>{};
    for (final row in coffeeRows) {
      final coffee = row.readTable(_db.coffees);
      coffees[coffee.id] = coffee;
      final list = own.putIfAbsent(coffee.id, () => []);
      if (row.readTableOrNull(_db.catalogItems) case final item?) {
        list.add(item);
      }
    }
    final origins = <String, Map<String, CoffeeOrigin>>{};
    final originItems = <String, List<CatalogItem>>{};
    for (final row in originRows) {
      final origin = row.readTable(_db.coffeeOrigins);
      (origins[origin.coffeeId] ??= {})[origin.id] = origin;
      final list = originItems.putIfAbsent(origin.id, () => []);
      if (row.readTableOrNull(_db.catalogItems) case final item?) {
        list.add(item);
      }
    }
    return [
      for (final e in coffees.entries)
        _view(e.value, own[e.key]!, [
          for (final o in (origins[e.key] ?? const {}).values)
            CoffeeOriginView(
              origin: o,
              items: _byKind(originItems[o.id] ?? const []),
            ),
        ]),
    ];
  }

  Map<CatalogKind, List<CatalogItem>> _byKind(Iterable<CatalogItem> items) {
    final byKind = <CatalogKind, List<CatalogItem>>{};
    for (final item in items) {
      (byKind[item.kind] ??= []).add(item);
    }
    return byKind;
  }

  CoffeeView _view(
    Coffee coffee,
    List<CatalogItem> own,
    List<CoffeeOriginView> origins,
  ) {
    final seen = <String>{};
    final union = [
      for (final item in [
        ...own,
        for (final o in origins)
          for (final list in o.items.values) ...list,
      ])
        if (seen.add(item.id)) item,
    ];
    return CoffeeView(coffee: coffee, items: _byKind(union), origins: origins);
  }
}
