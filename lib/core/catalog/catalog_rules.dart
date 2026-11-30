import 'catalog_kind.dart';

/// The one single-valued rule: a kind that is not [CatalogKind.multiple]
/// allows one distinct value (used by the coffees repository and the import
/// checks). Throws [ArgumentError] otherwise.
void checkSingleValued(Map<CatalogKind, Iterable<String>> idsByKind) {
  for (final MapEntry(:key, :value) in idsByKind.entries) {
    if (!key.multiple && value.toSet().length > 1) {
      throw ArgumentError.value(value, key.name, 'allows one value only');
    }
  }
}
