import 'package:drift/drift.dart';

import 'coffees_table.dart';
import 'entity_columns.dart';

/// A bag of coffee. Remaining grams are derived, never stored.
@DataClassName('Lot')
@TableIndex(name: 'lots_coffee', columns: {#coffeeId})
class Lots extends Table with EntityColumns {
  /// The coffee this bag belongs to.
  TextColumn get coffeeId =>
      text().references(Coffees, #id, onDelete: KeyAction.cascade)();

  /// Bag weight in grams (1-100000).
  IntColumn get weightGrams => integer()();

  /// Roast date, date-only (`DateTime.utc(y, m, d)`).
  DateTimeColumn get roastDate => dateTime().nullable()();

  /// Purchase date, date-only (`DateTime.utc(y, m, d)`).
  DateTimeColumn get purchaseDate => dateTime().nullable()();

  /// Opened date, date-only (`DateTime.utc(y, m, d)`); null = the day of the
  /// first brew counts (ADR-0055).
  DateTimeColumn get openedDate => dateTime().nullable()();

  /// Price as a plain number (no currency).
  RealColumn get price => real().nullable()();

  /// Low-stock threshold in grams; `null` uses the setting, `0` disables.
  IntColumn get lowStockThresholdGrams => integer().nullable()();

  /// Hidden from pickers and the "in stock" list when true.
  BoolColumn get archived => boolean().withDefault(const Constant(false))();

  /// Free notes.
  TextColumn get notes => text().nullable()();
}
