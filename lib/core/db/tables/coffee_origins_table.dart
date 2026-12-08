import 'package:drift/drift.dart';

import 'coffees_table.dart';

/// One origin of a coffee (R20, ADR-0060): 1 = single origin, 2-5 = blend.
/// It belongs to its coffee (no timestamps): it follows the coffee in merge.
@DataClassName('CoffeeOrigin')
@TableIndex(name: 'coffee_origins_coffee', columns: {#coffeeId})
class CoffeeOrigins extends Table {
  /// Uuid; `<coffeeId>:origin` for rows made by the v22 migration.
  TextColumn get id => text()();

  /// The coffee; origins are deleted with it.
  TextColumn get coffeeId =>
      text().references(Coffees, #id, onDelete: KeyAction.cascade)();

  /// 0-based order.
  IntColumn get position => integer()();

  /// Whole percent 1-100; null = equal share of the rest (RB5).
  IntColumn get percent => integer().nullable()();

  /// Region inside the country (moved from coffees).
  TextColumn get region => text().nullable()();

  /// Lowest growing altitude in m a.s.l.; a single value has min = max
  /// (moved from coffees, ADR-0042 rules).
  IntColumn get altitudeMinM => integer().nullable()();

  /// Highest growing altitude in m a.s.l.
  IntColumn get altitudeMaxM => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
