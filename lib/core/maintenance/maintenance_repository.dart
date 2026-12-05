import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../db/repository_exceptions.dart';
import '../utils/ids.dart';
import 'maintenance_math.dart';
import 'maintenance_rules.dart';

/// Form values of a maintenance item (immutable); validated by the
/// repository with `checkMaintenance`.
class MaintenanceDraft {
  /// Creates a draft.
  const MaintenanceDraft({
    required this.name,
    this.grinderId,
    this.intervalDays,
    this.intervalGrams,
    required this.lastDoneAt,
  });

  /// What to do (1-60 characters once trimmed).
  final String name;

  /// The grinder; required with [intervalGrams].
  final String? grinderId;

  /// Every N days; exactly one interval is set.
  final int? intervalDays;

  /// Every N grams ground (a multiple of 100).
  final int? intervalGrams;

  /// When it was last done (an instant).
  final DateTime lastDoneAt;
}

/// One brew's moment and coffee dose.
typedef _Dose = ({DateTime brewedAt, double doseGrams});

/// Reads and writes maintenance items; the only writer of the table
/// (ADR-0057).
class MaintenanceRepository {
  /// Creates a repository; [now] is injectable for tests.
  MaintenanceRepository(this._db, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _now;

  /// Streams every item with its derived state at [now], due ones first (by
  /// due moment), then by progress and name. Re-emits when items or brews
  /// change.
  Stream<List<MaintenanceStatus>> watchAll(DateTime Function() now) => _db
      .customSelect(
        'SELECT * FROM maintenance_items',
        readsFrom: {_db.maintenanceItems, _db.brews},
      )
      .watch()
      .asyncMap((rows) async {
        final items = [for (final r in rows) _db.maintenanceItems.map(r.data)];
        return _statuses(items, now());
      });

  Future<List<MaintenanceStatus>> _statuses(
    List<MaintenanceItem> items,
    DateTime now,
  ) async {
    final byGrinder = await _doses(items);
    final statuses = [
      for (final i in items)
        maintenanceStatus(i, [
          if (i.intervalGrams != null)
            for (final b in byGrinder[i.grinderId] ?? const <_Dose>[])
              if (b.brewedAt.isAfter(i.lastDoneAt)) b,
        ], now),
    ]..sort(_compare);
    return statuses;
  }

  /// The doses of the grinders of the kg items, per grinder in time order,
  /// from the earliest `lastDoneAt` on (one query, ADR-0057).
  Future<Map<String, List<_Dose>>> _doses(List<MaintenanceItem> items) async {
    final byGrinder = <String, List<_Dose>>{};
    final gramItems = items.where((i) => i.intervalGrams != null).toList();
    if (gramItems.isEmpty) return byGrinder;
    final earliest = gramItems
        .map((i) => i.lastDoneAt)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final grinders = {for (final i in gramItems) i.grinderId!}.toList();
    final marks = List.filled(grinders.length, '?').join(', ');
    final rows = await _db
        .customSelect(
          'SELECT grinder_id, brewed_at, dose_grams FROM brews '
          'WHERE grinder_id IN ($marks) AND brewed_at > ? '
          'ORDER BY brewed_at',
          variables: [
            for (final g in grinders) Variable.withString(g),
            Variable<DateTime>(earliest.toUtc()),
          ],
          readsFrom: {_db.brews},
        )
        .get();
    for (final r in rows) {
      byGrinder.putIfAbsent(r.read<String>('grinder_id'), () => []).add((
        brewedAt: r.read<DateTime>('brewed_at'),
        doseGrams: r.read<double>('dose_grams'),
      ));
    }
    return byGrinder;
  }

  static int _compare(MaintenanceStatus a, MaintenanceStatus b) {
    if (a.due != b.due) return a.due ? -1 : 1;
    if (a.due) {
      final byDue = a.dueAt!.compareTo(b.dueAt!);
      if (byDue != 0) return byDue;
    }
    final byProgress = b.progress.compareTo(a.progress);
    if (byProgress != 0) return byProgress;
    return a.item.name.toLowerCase().compareTo(b.item.name.toLowerCase());
  }

  /// Adds an item and returns its row.
  Future<MaintenanceItem> insert(MaintenanceDraft d) async {
    final c = _checked(d);
    await _requireGrinder(d.grinderId);
    final now = _now().toUtc();
    return _db
        .into(_db.maintenanceItems)
        .insertReturning(
          MaintenanceItemsCompanion.insert(
            id: newId(),
            name: c.name,
            grinderId: Value(d.grinderId),
            intervalDays: Value(c.days),
            intervalGrams: Value(c.grams),
            lastDoneAt: d.lastDoneAt.toUtc(),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  /// Replaces the values of item [id] and bumps `updatedAt`.
  ///
  /// Throws [NotFoundException] when it does not exist.
  Future<void> update(String id, MaintenanceDraft d) async {
    final c = _checked(d);
    await _requireGrinder(d.grinderId);
    await _write(
      id,
      MaintenanceItemsCompanion(
        name: Value(c.name),
        grinderId: Value(d.grinderId),
        intervalDays: Value(c.days),
        intervalGrams: Value(c.grams),
        lastDoneAt: Value(d.lastDoneAt.toUtc()),
      ),
    );
  }

  /// Deletes item [id]; throws [NotFoundException] when it does not exist.
  Future<void> delete(String id) async {
    final rows = await (_db.delete(
      _db.maintenanceItems,
    )..where((t) => t.id.equals(id))).go();
    if (rows == 0) throw const NotFoundException();
  }

  /// Sets `lastDoneAt` to now; returns the previous value (for Undo).
  Future<DateTime> markDone(String id) => _db.transaction(() async {
    final row = await (_db.select(
      _db.maintenanceItems,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row == null) throw const NotFoundException();
    await setLastDone(id, _now());
    return row.lastDoneAt;
  });

  /// Sets `lastDoneAt` of item [id] to [at] and bumps `updatedAt`.
  Future<void> setLastDone(String id, DateTime at) =>
      _write(id, MaintenanceItemsCompanion(lastDoneAt: Value(at.toUtc())));

  Future<void> _write(String id, MaintenanceItemsCompanion values) async {
    final rows =
        await (_db.update(_db.maintenanceItems)..where((t) => t.id.equals(id)))
            .write(values.copyWith(updatedAt: Value(_now().toUtc())));
    if (rows == 0) throw const NotFoundException();
  }

  ({String name, int? days, int? grams}) _checked(MaintenanceDraft d) =>
      checkMaintenance(
        name: d.name,
        intervalDays: d.intervalDays,
        intervalGrams: d.intervalGrams,
        grinderId: d.grinderId,
      );

  Future<void> _requireGrinder(String? id) async {
    if (id == null) return;
    final rows =
        await (_db.selectOnly(_db.grinders)
              ..addColumns([_db.grinders.id])
              ..where(_db.grinders.id.equals(id))
              ..limit(1))
            .get();
    if (rows.isEmpty) throw const NotFoundException();
  }
}
