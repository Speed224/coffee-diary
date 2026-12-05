import 'package:drift/drift.dart';

import '../../equipment/ordered_item.dart';
import 'entity_columns.dart';

/// A grinder the user owns. Names may repeat (P12).
@DataClassName('Grinder', extending: OrderedItem)
class Grinders extends Table with EntityColumns {
  /// Display name.
  TextColumn get name => text()();

  /// Free notes.
  TextColumn get notes => text().nullable()();

  /// Lowest click position (clicks scale; all three click columns are set or
  /// all null, ADR-0035).
  RealColumn get clickMin => real().nullable()();

  /// Highest click position.
  RealColumn get clickMax => real().nullable()();

  /// Distance between click positions: 1, 0.5, 0.25 or 0.1.
  RealColumn get clickStep => real().nullable()();

  /// Lowest motor speed in revolutions per minute (RPM scale; both RPM
  /// columns are set or both null).
  IntColumn get rpmMin => integer().nullable()();

  /// Highest motor speed in revolutions per minute.
  IntColumn get rpmMax => integer().nullable()();

  /// Burr type: a `BurrType` name (`conical`, `flat`, `blade`); unknown names are
  /// kept and shown as unset; null = not set (v21, ADR-0058).
  TextColumn get burrType => text().nullable()();

  /// Burr diameter in whole millimetres, 10-150; null for blade grinders.
  IntColumn get burrSizeMm => integer().nullable()();

  /// Position in the user's order (ascending, 0 first; ADR-0038). Ties fall
  /// back to the default order (`equipment_order.dart`).
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  /// Hidden from pickers when true.
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}
