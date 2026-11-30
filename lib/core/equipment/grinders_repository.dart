import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../db/repository_exceptions.dart';
import '../utils/ids.dart';
import '../utils/text.dart';

/// Form values of a grinder (immutable).
class GrinderDraft {
  /// Creates a draft.
  const GrinderDraft({required this.name, this.notes});

  /// Display name (required, may repeat across grinders).
  final String name;

  /// Free notes; blank is stored as null.
  final String? notes;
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

  String _name(GrinderDraft d) {
    final name = blankToNull(d.name);
    if (name == null) throw ArgumentError.value(d.name, 'name', 'is blank');
    return name;
  }

  /// Adds a grinder and returns the row (for create-on-the-spot pickers).
  Future<Grinder> create(GrinderDraft draft) async {
    final name = _name(draft);
    final now = _now().toUtc();
    return await _db
        .into(_db.grinders)
        .insertReturning(
          GrindersCompanion.insert(
            id: newId(),
            name: name,
            notes: Value(blankToNull(draft.notes)),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  /// Updates a grinder's name and notes.
  Future<void> update(String id, GrinderDraft draft) async {
    final name = _name(draft);
    await (_db.update(_db.grinders)..where((t) => t.id.equals(id))).write(
      GrindersCompanion(
        name: Value(name),
        notes: Value(blankToNull(draft.notes)),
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
