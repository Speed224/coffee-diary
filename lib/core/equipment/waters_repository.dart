import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../db/repository_exceptions.dart';
import '../utils/ids.dart';
import '../utils/text.dart';
import 'ordered_item.dart';
import 'ordered_rows.dart';
import 'water_params.dart';
import 'water_values.dart';

/// Form values of a water (immutable).
class WaterDraft {
  /// Creates a draft.
  const WaterDraft({
    required this.name,
    this.brand,
    this.kind = WaterKind.bottled,
    this.notes,
    this.values = const {},
  });

  /// Display name (required, may repeat across waters).
  final String name;

  /// Brand; blank is stored as null.
  final String? brand;

  /// Bottled, tap, filtered or recipe.
  final WaterKind kind;

  /// Free notes; blank is stored as null.
  final String? notes;

  /// The analysis values (absent = not known).
  final WaterValues values;
}

/// Reads and writes waters (ADR-0039).
class WatersRepository implements OrderedItemsRepository<Water> {
  /// Creates a repository; [now] is injectable for tests.
  WatersRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now {
    _order = OrderedRows(_db, _db.waters, _now);
  }

  final AppDatabase _db;
  final DateTime Function() _now;
  late final OrderedRows<Water> _order;

  /// Streams every water, archived included (unsorted).
  Stream<List<Water>> watchAll() => _db.select(_db.waters).watch();

  /// Streams whether at least one brew has a water.
  Stream<bool> watchAnyBrewed() {
    final water = _db.brews.waterId;
    return (_db.selectOnly(_db.brews)
          ..addColumns([water])
          ..where(water.isNotNull())
          ..limit(1))
        .watch()
        .map((rows) => rows.isNotEmpty);
  }

  /// Streams one water, or null when it does not exist.
  Stream<Water?> watch(String id) => (_db.select(
    _db.waters,
  )..where((t) => t.id.equals(id))).watchSingleOrNull();

  /// The checked columns of [d] (every value column set).
  WatersCompanion _columns(WaterDraft d) {
    final name = requireName(d.name);
    checkWaterValues(d.values);
    return waterValuesCompanion(d.values).copyWith(
      name: Value(name),
      brand: Value(blankToNull(d.brand)),
      kind: Value(d.kind),
      notes: Value(blankToNull(d.notes)),
    );
  }

  /// Adds a water at the end of the user's order and returns the row (for
  /// create-on-the-spot pickers).
  Future<Water> create(WaterDraft draft) async {
    final columns = _columns(draft);
    final now = _now().toUtc();
    return _db.transaction(
      () async => _db
          .into(_db.waters)
          .insertReturning(
            columns.copyWith(
              id: Value(newId()),
              sortOrder: Value(await _order.next()),
              createdAt: Value(now),
              updatedAt: Value(now),
            ),
          ),
    );
  }

  /// Replaces the name, brand, type, values and notes of water [id].
  Future<void> update(String id, WaterDraft draft) async {
    final columns = _columns(draft);
    await (_db.update(_db.waters)..where((t) => t.id.equals(id))).write(
      columns.copyWith(updatedAt: Value(_now().toUtc())),
    );
  }

  @override
  Future<void> reorder(List<String> ids) => _order.reorder(ids);

  @override
  Future<void> setArchived(String id, bool archived) =>
      _order.setArchived(id, archived);

  /// Deletes a water; throws [InUseException] when a brew uses it.
  @override
  Future<void> delete(String id) => _db.transaction(() async {
    final brew =
        await (_db.select(_db.brews)
              ..where((t) => t.waterId.equals(id))
              ..limit(1))
            .get();
    if (brew.isNotEmpty) throw const InUseException();
    await (_db.delete(_db.waters)..where((t) => t.id.equals(id))).go();
  });
}
