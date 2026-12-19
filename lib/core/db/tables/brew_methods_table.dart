import 'package:drift/drift.dart';

import '../../equipment/brew_field.dart';
import 'entity_columns.dart';

/// Built-in and custom brew methods; behaviour is data (ADR-0011).
@DataClassName('BrewMethod')
class BrewMethods extends Table with EntityColumns {
  /// Stable key of a built-in method; `null` for custom methods.
  TextColumn get builtInKey => text().nullable().unique()();

  /// Display name of a custom method; `null` for built-ins.
  TextColumn get name => text().nullable()();

  /// A `MethodIcon` name; unknown names fall back to the cup icon.
  TextColumn get icon => text()();

  /// The set of `BrewField`s the method shows.
  TextColumn get fields => text().map(const BrewFieldSetConverter())();

  /// Whether the ratio is computed from water or from the yield.
  TextColumn get ratioBasis => textEnum<RatioBasis>()();

  /// A `BrewStyle` name (`percolation`, `immersion`); null = no suggestions.
  /// Unknown text is kept and read as null (v23, ADR-0061).
  TextColumn get brewStyle => text().nullable()();

  /// Position in the user's order (ascending, 0 first; ADR-0038). Ties fall
  /// back to the default order (`equipment_order.dart`).
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  /// Hidden from pickers when true.
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}
