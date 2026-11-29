import 'package:drift/drift.dart';

import 'catalog_items_table.dart';
import 'coffees_table.dart';

/// Links a coffee to its catalog values (origin, process, varieties, ...).
@TableIndex(name: 'coffee_catalog_items_item', columns: {#itemId})
class CoffeeCatalogItems extends Table {
  /// The coffee; links are deleted with it.
  TextColumn get coffeeId =>
      text().references(Coffees, #id, onDelete: KeyAction.cascade)();

  /// The catalog value; a value in use cannot be deleted.
  TextColumn get itemId =>
      text().references(CatalogItems, #id, onDelete: KeyAction.restrict)();

  @override
  Set<Column<Object>> get primaryKey => {coffeeId, itemId};
}
