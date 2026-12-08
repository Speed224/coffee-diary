import 'package:drift/drift.dart';

import 'catalog_items_table.dart';
import 'coffee_origins_table.dart';

/// Links an origin of a coffee to its catalog values: species, country,
/// process, varieties (R20, ADR-0060).
@TableIndex(name: 'coffee_origin_items_item', columns: {#itemId})
class CoffeeOriginItems extends Table {
  /// The origin; links are deleted with it.
  TextColumn get originId =>
      text().references(CoffeeOrigins, #id, onDelete: KeyAction.cascade)();

  /// The catalog value; a value in use cannot be deleted.
  TextColumn get itemId =>
      text().references(CatalogItems, #id, onDelete: KeyAction.restrict)();

  @override
  Set<Column<Object>> get primaryKey => {originId, itemId};
}
