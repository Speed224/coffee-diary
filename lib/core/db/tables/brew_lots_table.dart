import 'package:drift/drift.dart';

import 'brews_table.dart';
import 'lots_table.dart';

/// The bags a brew used with their grams (R20, ADR-0059): one row for a
/// single-bag brew (grams = dose), 2-5 for a blend (dose = sum). A link table
/// (no id, no timestamps): it follows its brew in merge.
@DataClassName('BrewLot')
@TableIndex(name: 'brew_lots_lot', columns: {#lotId})
class BrewLots extends Table {
  /// The brew; parts go with it.
  TextColumn get brewId =>
      text().references(Brews, #id, onDelete: KeyAction.cascade)();

  /// The bag; a bag used by a brew cannot be deleted.
  TextColumn get lotId =>
      text().references(Lots, #id, onDelete: KeyAction.restrict)();

  /// Grams taken from this bag (1-1000, <= 1 decimal).
  RealColumn get grams => real()();

  /// 0-based order in the brew (the order the user added the bags).
  IntColumn get position => integer()();

  @override
  Set<Column> get primaryKey => {brewId, lotId};
}
