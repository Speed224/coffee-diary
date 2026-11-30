import 'package:drift/drift.dart';

/// Columns shared by every entity table: uuid id and UTC timestamps.
mixin EntityColumns on Table {
  /// UUID v4 (or `<kind>:<key>` for built-in catalog rows).
  TextColumn get id => text()();

  /// Creation time (UTC).
  DateTimeColumn get createdAt => dateTime()();

  /// Last change time (UTC).
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
