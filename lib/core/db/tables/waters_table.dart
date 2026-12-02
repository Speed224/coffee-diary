import 'package:drift/drift.dart';

import '../../equipment/ordered_item.dart';
import '../../equipment/water_params.dart';
import 'entity_columns.dart';

/// A water the user brews with (ADR-0039). Names may repeat.
@DataClassName('Water', extending: OrderedItem)
class Waters extends Table with EntityColumns {
  /// Display name.
  TextColumn get name => text()();

  /// Brand (bottled waters).
  TextColumn get brand => text().nullable()();

  /// Bottled, tap, filtered or recipe.
  TextColumn get kind =>
      textEnum<WaterKind>().withDefault(const Constant('bottled'))();

  /// Dry residue at 180 °C (TDS), mg/L.
  RealColumn get tdsMgL => real().nullable()();

  /// Calcium, mg/L.
  RealColumn get calciumMgL => real().nullable()();

  /// Magnesium, mg/L.
  RealColumn get magnesiumMgL => real().nullable()();

  /// Bicarbonate, mg/L.
  RealColumn get bicarbonateMgL => real().nullable()();

  /// pH.
  RealColumn get ph => real().nullable()();

  /// Electrical conductivity, µS/cm (as printed, usually at 20 °C).
  RealColumn get conductivityUsCm => real().nullable()();

  /// Sodium, mg/L.
  RealColumn get sodiumMgL => real().nullable()();

  /// Potassium, mg/L.
  RealColumn get potassiumMgL => real().nullable()();

  /// Chloride, mg/L.
  RealColumn get chlorideMgL => real().nullable()();

  /// Sulfate, mg/L.
  RealColumn get sulfateMgL => real().nullable()();

  /// Nitrate, mg/L.
  RealColumn get nitrateMgL => real().nullable()();

  /// Free notes.
  TextColumn get notes => text().nullable()();

  /// Position in the user's order (ascending, 0 first; ADR-0038).
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  /// Hidden from pickers when true.
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}
