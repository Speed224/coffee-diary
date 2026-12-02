import 'package:drift/drift.dart';

import '../db/app_database.dart';
import 'equipment_order.dart';
import 'ordered_item.dart';

/// The user-order and archive writes of one [OrderedItem] table (ADR-0038,
/// ADR-0039), shared by the grinder and water repositories.
class OrderedRows<T extends OrderedItem> {
  /// Works on [table] of [db]; [now] stamps `updatedAt`.
  OrderedRows(this._db, this._table, this._now);

  final AppDatabase _db;
  final TableInfo<Table, T> _table;
  final DateTime Function() _now;

  GeneratedColumn<C> _column<C extends Object>(String sqlName) =>
      _table.$columns.firstWhere((c) => c.name == sqlName)
          as GeneratedColumn<C>;

  /// The position after the last row (0 when empty): new rows go last.
  Future<int> next() => nextSortOrder(_db, _table, _column<int>('sort_order'));

  /// Puts [ids] first, in this order; the other rows follow in their current
  /// order. Only moved rows change (and bump `updatedAt`), in one transaction.
  Future<void> reorder(List<String> ids) => _db.transaction(() async {
    final all = sortByUserOrder(await _db.select(_table).get());
    final now = _now().toUtc();
    for (final MapEntry(key: id, value: order) in reorderedPositions(ids, [
      for (final r in all) (id: r.id, sortOrder: r.sortOrder),
    ]).entries) {
      await _write(id, {'sort_order': Variable<int>(order)}, now);
    }
  });

  /// Archives or restores row [id] (bumps `updatedAt`).
  Future<void> setArchived(String id, bool archived) =>
      _write(id, {'archived': Variable<bool>(archived)}, _now().toUtc());

  Future<void> _write(
    String id,
    Map<String, Expression> values,
    DateTime now,
  ) async {
    final key = _column<String>('id');
    await (_db.update(_table)..where((_) => key.equals(id))).write(
      RawValuesInsertable<T>({
        ...values,
        'updated_at': Variable<DateTime>(now),
      }),
    );
  }
}
