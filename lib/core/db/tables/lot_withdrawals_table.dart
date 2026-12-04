import 'package:drift/drift.dart';

import 'entity_columns.dart';
import 'lots_table.dart';

/// Grams taken out of a bag without a brew (ADR-0054).
@DataClassName('LotWithdrawal')
@TableIndex(name: 'lot_withdrawals_lot', columns: {#lotId})
class LotWithdrawals extends Table with EntityColumns {
  /// The bag; removals are deleted with it.
  TextColumn get lotId =>
      text().references(Lots, #id, onDelete: KeyAction.cascade)();

  /// Grams removed: 0.1-100000, at most 1 decimal.
  RealColumn get grams => real()();

  /// When the grams were removed (UTC); set by the repository.
  DateTimeColumn get removedAt => dateTime()();

  /// Why, free text; trimmed, blank is null, at most 100 characters.
  TextColumn get reason => text().nullable()();
}
