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

  /// The coffee's photo as a path relative to the documents directory,
  /// `photos/<uuid>.jpg` (ADR-0022); null = no photo. Photo files never change
  /// once written.
  TextColumn get photoPath => text().nullable()();

  /// Lowest growing altitude in metres above sea level (v12, ADR-0042); a
  /// single value has min = max; both or none.
  IntColumn get altitudeMinM => integer().nullable()();

  /// Highest growing altitude in metres above sea level (v12, ADR-0042).
  IntColumn get altitudeMaxM => integer().nullable()();

  /// The generated label's colour (v18, ADR-0052): a `LabelColor` name; null =
  /// Automatic. Unknown names (a newer palette) are kept and drawn as Automatic.
  TextColumn get labelColor => text().nullable()();

  /// Marked as a favourite by the user (v21, ADR-0058).
  BoolColumn get favorite => boolean().withDefault(const Constant(false))();
}
