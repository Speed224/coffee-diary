import 'package:drift/drift.dart';

import 'entity_columns.dart';

/// A grinder the user owns. Names may repeat (P12).
@DataClassName('Grinder')
class Grinders extends Table with EntityColumns {
  /// Display name.
  TextColumn get name => text()();

  /// Free notes.
  TextColumn get notes => text().nullable()();

  /// Hidden from pickers when true.
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}
