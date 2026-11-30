import 'package:drift/drift.dart';

import 'catalog_items_table.dart';
import 'ratings_table.dart';

/// Links a rating to its flavor tags (catalog values of kind `flavor`).
@TableIndex(name: 'rating_flavor_tags_item', columns: {#itemId})
class RatingFlavorTags extends Table {
  /// The rated brew (the rating's key); links are deleted with the rating.
  TextColumn get brewId =>
      text().references(Ratings, #brewId, onDelete: KeyAction.cascade)();

  /// The flavor value; a value in use cannot be deleted.
  TextColumn get itemId =>
      text().references(CatalogItems, #id, onDelete: KeyAction.restrict)();

  @override
  Set<Column<Object>> get primaryKey => {brewId, itemId};
}
