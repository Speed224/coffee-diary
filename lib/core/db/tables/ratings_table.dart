import 'package:drift/drift.dart';

import 'brews_table.dart';

/// The rating of a brew: one row per brew, keyed by it (ADR-0015).
///
/// Has no `id`: the brew id is the primary key. `createdAt` and `updatedAt`
/// are declared here, not through `EntityColumns` (which would add `id`).
@DataClassName('Rating')
class Ratings extends Table {
  /// The rated brew; the rating is deleted with it.
  TextColumn get brewId =>
      text().references(Brews, #id, onDelete: KeyAction.cascade)();

  /// Overall score, 1 to 10.
  IntColumn get overall => integer()();

  /// Aroma score, 1 to 10.
  IntColumn get aroma => integer().nullable()();

  /// Acidity score, 1 to 10.
  IntColumn get acidity => integer().nullable()();

  /// Body score, 1 to 10.
  IntColumn get body => integer().nullable()();

  /// Sweetness score, 1 to 10.
  IntColumn get sweetness => integer().nullable()();

  /// Aftertaste score, 1 to 10.
  IntColumn get aftertaste => integer().nullable()();

  /// Free tasting notes.
  TextColumn get notes => text().nullable()();

  /// Creation time (UTC).
  DateTimeColumn get createdAt => dateTime()();

  /// Last change time (UTC).
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {brewId};
}
