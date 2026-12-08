import 'package:drift/drift.dart';

import 'entity_columns.dart';

/// A coffee (product); its bags are rows of `lots`, its origins rows of
/// `coffee_origins` (R20, ADR-0060).
@DataClassName('Coffee')
class Coffees extends Table with EntityColumns {
  /// Roaster name.
  TextColumn get roaster => text().nullable()();

  /// Coffee name (required).
  TextColumn get name => text()();

  /// Farm or producer.
  TextColumn get farm => text().nullable()();

  /// Free notes.
  TextColumn get notes => text().nullable()();

  /// The coffee's photo as a path relative to the documents directory,
  /// `photos/<uuid>.jpg` (ADR-0022); null = no photo. Photo files never change
  /// once written.
  TextColumn get photoPath => text().nullable()();

  /// The generated label's colour (v18, ADR-0052): a `LabelColor` name; null =
  /// Automatic. Unknown names (a newer palette) are kept and drawn as Automatic.
  TextColumn get labelColor => text().nullable()();

  /// Marked as a favourite by the user (v21, ADR-0058).
  BoolColumn get favorite => boolean().withDefault(const Constant(false))();
}
