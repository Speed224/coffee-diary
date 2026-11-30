import 'package:drift/drift.dart';

import 'entity_columns.dart';

/// A coffee (product); its bags are rows of `lots`.
@DataClassName('Coffee')
class Coffees extends Table with EntityColumns {
  /// Roaster name.
  TextColumn get roaster => text().nullable()();

  /// Coffee name (required).
  TextColumn get name => text()();

  /// Region within the origin country.
  TextColumn get region => text().nullable()();

  /// Farm or producer.
  TextColumn get farm => text().nullable()();

  /// Free notes.
  TextColumn get notes => text().nullable()();
}
