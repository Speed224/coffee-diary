import 'package:drift/drift.dart';

import '../../catalog/catalog_kind.dart';
import 'entity_columns.dart';

/// Built-in and custom catalog values (ADR-0008).
@DataClassName('CatalogItem')
class CatalogItems extends Table with EntityColumns {
  /// Which list the value belongs to.
  TextColumn get kind => textEnum<CatalogKind>()();

  /// Stable key of a built-in value; `null` for custom values.
  TextColumn get builtInKey => text().nullable()();

  /// Display text of a custom value; `null` for built-ins.
  TextColumn get label => text().nullable()();

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {kind, builtInKey},
  ];
}
