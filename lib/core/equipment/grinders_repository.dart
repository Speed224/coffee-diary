import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../db/repository_exceptions.dart';
import '../utils/ids.dart';
import '../utils/text.dart';
import 'grind_scale.dart';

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

  /// Throws when the scales break `checkGrinderScales`.
  void _checkScales() => checkGrinderScales(
    clickMin: clickMin,
    clickMax: clickMax,
    clickStep: clickStep,
    rpmMin: rpmMin,
    rpmMax: rpmMax,
  );
}

/// Reads and writes grinders.
class GrindersRepository {
  /// Creates a repository; [now] is injectable for tests.
  GrindersRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  /// Streams every grinder, archived included (unsorted).
  Stream<List<Grinder>> watchAll() => _db.select(_db.grinders).watch();

  /// Streams one grinder, or null when it does not exist.
  Stream<Grinder?> watch(String id) => (_db.select(
    _db.grinders,
  )..where((t) => t.id.equals(id))).watchSingleOrNull();

  /// Adds a grinder and returns the row (for create-on-the-spot pickers).
  Future<Grinder> create(GrinderDraft draft) async {
    final name = requireName(draft.name);
    draft._checkScales();
    final now = _now().toUtc();
    return await _db
        .into(_db.grinders)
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
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  /// Updates a grinder's name, notes and scales (a draft without scales clears
  /// them).
  Future<void> update(String id, GrinderDraft draft) async {
    final name = requireName(draft.name);
    draft._checkScales();
    await (_db.update(_db.grinders)..where((t) => t.id.equals(id))).write(
      GrindersCompanion(
        name: Value(name),
        notes: Value(blankToNull(draft.notes)),
        clickMin: Value(draft.clickMin),
        clickMax: Value(draft.clickMax),
        clickStep: Value(draft.clickStep),
        rpmMin: Value(draft.rpmMin),
        rpmMax: Value(draft.rpmMax),
        updatedAt: Value(_now().toUtc()),
      ),
    );
  }

  /// Archives or restores a grinder.
  Future<void> setArchived(String id, bool archived) =>
      (_db.update(_db.grinders)..where((t) => t.id.equals(id))).write(
        GrindersCompanion(
          archived: Value(archived),
          updatedAt: Value(_now().toUtc()),
        ),
      );

  /// Deletes a grinder; throws [InUseException] when it is referenced.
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
