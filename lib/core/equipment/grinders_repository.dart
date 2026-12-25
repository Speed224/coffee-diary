import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../db/repository_exceptions.dart';
import '../utils/ids.dart';
import '../utils/text.dart';
import 'grind_scale.dart';
import 'grinder_burrs.dart';
import 'ordered_item.dart';
import 'ordered_rows.dart';

/// Form values of a grinder (immutable).
class GrinderDraft {
  /// Creates a draft.
  const GrinderDraft({
    required this.name,
    this.notes,
    this.clickMin,
    this.clickMax,
    this.clickStep,
    this.rpmMin,
    this.rpmMax,
    this.burrType,
    this.burrSizeMm,
    this.keepBurrType,
    this.dialReversed = false,
  });

  /// Display name (required, may repeat across grinders).
  final String name;

  /// Free notes; blank is stored as null.
  final String? notes;

  /// Lowest click position; clicks are all set or all null (ADR-0035).
  final double? clickMin;

  /// Highest click position.
  final double? clickMax;

  /// Distance between click positions (one of `clickSteps`).
  final double? clickStep;

  /// Lowest motor speed in RPM; both RPM values are set or both null.
  final int? rpmMin;

  /// Highest motor speed in RPM.
  final int? rpmMax;

  /// Burr type (ADR-0058); null = not set.
  final BurrType? burrType;

  /// Burr diameter in millimetres (10-150); null = not set, none for a blade.
  final int? burrSizeMm;

  /// A burr type text stored by a newer app that the form could not show
  /// (`burrTypeOf` null): it is kept when [burrType] is null. Null = clear.
  final String? keepBurrType;

  /// Whether higher numbers are finer on this dial.
  final bool dialReversed;

  /// The text stored for the burr type.
  String? get _burrTypeText => burrType?.name ?? keepBurrType;

  /// Throws when the scales or the burrs break their rules. `checkGrinderScales`.
  void _checkScales() {
    checkGrinderScales(
      clickMin: clickMin,
      clickMax: clickMax,
      clickStep: clickStep,
      rpmMin: rpmMin,
      rpmMax: rpmMax,
    );
    checkGrinderBurrs(_burrTypeText, burrSizeMm);
  }
}

/// Reads and writes grinders.
class GrindersRepository implements OrderedItemsRepository<Grinder> {
  /// Creates a repository; [now] is injectable for tests.
  GrindersRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now {
    _order = OrderedRows(_db, _db.grinders, _now);
  }

  final AppDatabase _db;
  final DateTime Function() _now;
  late final OrderedRows<Grinder> _order;

  /// Streams every grinder, archived included (unsorted).
  Stream<List<Grinder>> watchAll() => _db.select(_db.grinders).watch();

  /// Streams one grinder, or null when it does not exist.
  Stream<Grinder?> watch(String id) => (_db.select(
    _db.grinders,
  )..where((t) => t.id.equals(id))).watchSingleOrNull();

  /// Adds a grinder at the end of the user's order and returns the row (for
  /// create-on-the-spot pickers).
  Future<Grinder> create(GrinderDraft draft) async {
    final name = requireName(draft.name);
    draft._checkScales();
    final now = _now().toUtc();
    return _db.transaction(() async {
      final t = _db.grinders;
      return _db
          .into(t)
          .insertReturning(
            GrindersCompanion.insert(
              id: newId(),
              name: name,
              notes: Value(blankToNull(draft.notes)),
              clickMin: Value(draft.clickMin),
              clickMax: Value(draft.clickMax),
              clickStep: Value(draft.clickStep),
              rpmMin: Value(draft.rpmMin),
              rpmMax: Value(draft.rpmMax),
              burrType: Value(draft._burrTypeText),
              burrSizeMm: Value(draft.burrSizeMm),
              dialReversed: Value(draft.dialReversed),
              sortOrder: Value(await _order.next()),
              createdAt: now,
              updatedAt: now,
            ),
          );
    });
  }

  /// Puts [ids] first, in this order; the other grinders follow in their
  /// current order. Only moved rows change (and bump `updatedAt`).
  @override
  Future<void> reorder(List<String> ids) => _order.reorder(ids);

  /// Updates a grinder's name, notes, scales, dial direction and burrs (a
  /// draft without them clears them). The click calibration stays while the
  /// click step is the same, else it is cleared (ADR-0063).
  Future<void> update(String id, GrinderDraft draft) async {
    final name = requireName(draft.name);
    draft._checkScales();
    await _db.transaction(() async {
      final row = _db.select(_db.grinders)..where((t) => t.id.equals(id));
      final stored = await row.getSingleOrNull();
      final keep = stored?.clickStep == draft.clickStep;
      await (_db.update(_db.grinders)..where((t) => t.id.equals(id))).write(
        GrindersCompanion(
          name: Value(name),
          notes: Value(blankToNull(draft.notes)),
          clickMin: Value(draft.clickMin),
          clickMax: Value(draft.clickMax),
          clickStep: Value(draft.clickStep),
          rpmMin: Value(draft.rpmMin),
          rpmMax: Value(draft.rpmMax),
          burrType: Value(draft._burrTypeText),
          burrSizeMm: Value(draft.burrSizeMm),
          dialReversed: Value(draft.dialReversed),
          clickMicrons: keep ? const Value.absent() : const Value(null),
          clicksPerNumber: keep ? const Value.absent() : const Value(null),
          clicksPerTurn: keep ? const Value.absent() : const Value(null),
          updatedAt: Value(_now().toUtc()),
        ),
      );
    });
  }

  /// Archives or restores a grinder.
  @override
  Future<void> setArchived(String id, bool archived) =>
      _order.setArchived(id, archived);

  /// Deletes a grinder; throws [InUseException] when it is referenced.
  @override
  Future<void> delete(String id) => _db.transaction(() async {
    if (await _inUse(id)) throw const InUseException();
    await (_db.delete(_db.grinders)..where((t) => t.id.equals(id))).go();
  });

  Future<bool> _inUse(String id) async {
    final recipe =
        await (_db.select(_db.recipes)
              ..where((t) => t.grinderId.equals(id))
              ..limit(1))
            .get();
    if (recipe.isNotEmpty) return true;
    final brew =
        await (_db.select(_db.brews)
              ..where((t) => t.grinderId.equals(id))
              ..limit(1))
            .get();
    return brew.isNotEmpty;
  }
}
