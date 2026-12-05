import 'package:drift/drift.dart';

import 'entity_columns.dart';
import 'grinders_table.dart';

/// A maintenance reminder: every N days or every N grams ground (ADR-0057).
@DataClassName('MaintenanceItem')
@TableIndex(name: 'maintenance_items_grinder', columns: {#grinderId})
class MaintenanceItems extends Table with EntityColumns {
  /// What to do, e.g. "Pulizia macine"; trimmed, 1-60 characters.
  TextColumn get name => text()();

  /// The grinder; required with [intervalGrams]. Deleted with the grinder.
  TextColumn get grinderId => text().nullable().references(
    Grinders,
    #id,
    onDelete: KeyAction.cascade,
  )();

  /// Every N days (1-3650); exactly one of the two intervals is set.
  IntColumn get intervalDays => integer().nullable()();

  /// Every N grams ground (100-1,000,000, a multiple of 100 = 0.1 kg).
  IntColumn get intervalGrams => integer().nullable()();

  /// When it was last done (UTC instant).
  DateTimeColumn get lastDoneAt => dateTime()();
}
