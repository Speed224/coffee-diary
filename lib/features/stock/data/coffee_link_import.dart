import 'package:drift/drift.dart';

import '../../../core/catalog/catalog_kind.dart';
import '../../../core/catalog/catalog_repository.dart';
import '../../../core/coffee_link/coffee_link.dart';
import '../../../core/db/app_database.dart';
import '../../../core/sync/sync_ids.dart';
import '../../../core/utils/fold.dart';
import 'coffees_repository.dart';

/// What importing a coffee link would do; nothing is written to build it.
class CoffeeImportPlan {
  /// Creates a plan.
  const CoffeeImportPlan({
    required this.coffee,
    required this.partial,
    required this.preview,
    required this.newValues,
    required this.existingCoffeeId,
  });

  /// The coffee of the link.
  final CoffeeLink coffee;

  /// Whether the link had unreadable details that were left out.
  final bool partial;

  /// The unsaved coffee (id `''`) with its resolved values, for the header.
  final CoffeeView preview;

  /// Labels that will become custom values, in field order.
  final List<String> newValues;

  /// The coffee you already have with this name and roaster, if any (IM5).
  final String? existingCoffeeId;
}

/// Turns a [CoffeeLink] into a coffee of this database (IM4-IM6, IM19).
class CoffeeLinkImporter {
  /// Creates an importer; [builtInIndex] maps every built-in label in every
  /// locale to its key (`builtInLabelIndex`).
  CoffeeLinkImporter(
    this._db,
    this._coffees,
    this._catalog,
    this._builtInIndex, {
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final CoffeesRepository _coffees;
  final CatalogRepository _catalog;
  final Map<CatalogKind, Map<String, String>> _builtInIndex;
  final DateTime Function() _now;

  /// The link's origin as a draft (blank when the link has none).
  CoffeeOriginDraft _originOf(
    CoffeeLink coffee,
    Map<CatalogKind, List<CatalogItem>> items,
  ) => CoffeeOriginDraft(
    region: coffee.region,
    altitude: coffee.altitude,
    itemIds: {
      for (final e in items.entries)
        if (e.key.perOrigin && e.value.isNotEmpty)
          e.key: [for (final i in e.value) i.id],
    },
  );

  /// What an import would do; reads only.
  Future<CoffeeImportPlan> plan(
    CoffeeLink coffee, {
    bool partial = false,
  }) async {
    final resolved = await _resolve(coffee, create: false);
    final now = _now().toUtc();
    final preview = CoffeeView(
      coffee: Coffee(
        id: '',
        createdAt: now,
        updatedAt: now,
        name: coffee.name,
        roaster: coffee.roaster,
        farm: coffee.farm,
        labelColor: coffee.labelColor?.name,
        favorite: false,
      ),
      items: {
        for (final e in resolved.items.entries)
          if (e.value.isNotEmpty) e.key: e.value,
      },
      // A link carries the first origin only (RB18).
      origins: [
        if (!_originOf(coffee, resolved.items).isEmpty)
          CoffeeOriginView(
            origin: CoffeeOrigin(
              id: '',
              coffeeId: '',
              position: 0,
              region: coffee.region,
              altitudeMinM: coffee.altitude?.minM,
              altitudeMaxM: coffee.altitude?.maxM,
            ),
            items: {
              for (final e in resolved.items.entries)
                if (e.key.perOrigin && e.value.isNotEmpty) e.key: e.value,
            },
          ),
      ],
    );
    return CoffeeImportPlan(
      coffee: coffee,
      partial: partial,
      preview: preview,
      newValues: resolved.newLabels,
      existingCoffeeId: await _existing(coffee),
    );
  }

  /// Resolves the values (creating customs) and creates the coffee in one
  /// transaction; returns its id. No bag, photo or notes.
  Future<String> apply(CoffeeLink coffee) => _db.transaction(() async {
    final resolved = await _resolve(coffee, create: true);
    return _coffees.create(
      CoffeeDraft(
        name: coffee.name,
        roaster: coffee.roaster,
        farm: coffee.farm,
        labelColor: coffee.labelColor?.name,
        itemIds: {
          for (final e in resolved.items.entries)
            if (!e.key.perOrigin && e.value.isNotEmpty)
              e.key: [for (final i in e.value) i.id],
        },
        origins: [_originOf(coffee, resolved.items)],
      ),
    );
  });

  Future<String?> _existing(CoffeeLink coffee) async {
    final name = foldForSearch(coffee.name);
    final roaster = foldForSearch(coffee.roaster ?? '');
    final rows = await (_db.select(
      _db.coffees,
    )..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).get();
    for (final row in rows) {
      if (foldForSearch(row.name) == name &&
          foldForSearch(row.roaster ?? '') == roaster) {
        return row.id;
      }
    }
    return null;
  }

  Future<({Map<CatalogKind, List<CatalogItem>> items, List<String> newLabels})>
  _resolve(CoffeeLink coffee, {required bool create}) async {
    final customs = <CatalogKind, List<CatalogItem>>{
      for (final kind in CatalogKind.values)
        kind:
            await (_db.select(_db.catalogItems)..where(
                  (t) => t.kind.equalsValue(kind) & t.builtInKey.isNull(),
                ))
                .get(),
    };
    final newLabels = <String>[];

    Future<CatalogItem> one(CatalogKind kind, CoffeeLinkValue value) async {
      final key = value.key;
      if (key != null && kind.builtInKeys.contains(key)) {
        return _builtIn(kind, key);
      }
      final label = key != null ? humanizeCatalogKey(key) : value.label!;
      final builtIn = _builtInIndex[kind]?[syncNameKey(label)];
      if (builtIn != null) return _builtIn(kind, builtIn);
      final folded = foldForSearch(label);
      for (final item in customs[kind]!) {
        final existing = item.label;
        if (existing != null && foldForSearch(existing) == folded) return item;
      }
      if (create) {
        final made = await _catalog.createCustom(kind, label);
        customs[kind]!.add(made);
        return made;
      }
      final now = _now().toUtc();
      final transient = CatalogItem(
        id: 'new:${kind.name}:$folded',
        createdAt: now,
        updatedAt: now,
        kind: kind,
        label: label,
      );
      customs[kind]!.add(transient);
      newLabels.add(label);
      return transient;
    }

    Future<List<CatalogItem>> many(
      CatalogKind kind,
      List<CoffeeLinkValue> values,
    ) async {
      final out = <CatalogItem>[];
      for (final value in values) {
        final item = await one(kind, value);
        if (out.every((o) => o.id != item.id)) out.add(item);
      }
      return out;
    }

    Future<List<CatalogItem>> single(
      CatalogKind kind,
      CoffeeLinkValue? v,
    ) async => v == null ? const [] : [await one(kind, v)];

    final items = {
      CatalogKind.origin: await single(CatalogKind.origin, coffee.origin),
      CatalogKind.process: await single(CatalogKind.process, coffee.process),
      CatalogKind.roastLevel: await single(
        CatalogKind.roastLevel,
        coffee.roastLevel,
      ),
      CatalogKind.variety: await many(CatalogKind.variety, coffee.varieties),
      CatalogKind.flavor: await many(CatalogKind.flavor, coffee.flavors),
    };
    return (items: items, newLabels: newLabels);
  }

  CatalogItem _builtIn(CatalogKind kind, String key) => CatalogItem(
    id: CatalogRepository.builtInId(kind, key),
    createdAt: CatalogRepository.builtInTimestamp,
    updatedAt: CatalogRepository.builtInTimestamp,
    kind: kind,
    builtInKey: key,
  );
}

/// "pinkBourbon" to "Pink bourbon": a label for a key this app does not know
/// (IM19).
String humanizeCatalogKey(String key) {
  final words = key
      .replaceAllMapped(
        RegExp(r'(?<=[a-z])(?=[A-Z0-9])|(?<=[0-9])(?=[A-Za-z])'),
        (_) => ' ',
      )
      .toLowerCase();
  return words.isEmpty ? key : words[0].toUpperCase() + words.substring(1);
}
