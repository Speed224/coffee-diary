import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const kind = CatalogKind.flavor;
  final keys = kind.builtInKeys;
  final parents = kind.builtInParents;

  test('111 unique keys in wheel order, flavors are not sorted by label', () {
    expect(keys, hasLength(111));
    expect(keys.toSet(), hasLength(111));
    expect(kind.sortByLabel, isFalse);
  });

  test('every parent is a key, no cycles, depth at most 3, 10 roots', () {
    for (final e in parents.entries) {
      expect(keys, contains(e.key));
      expect(keys, contains(e.value), reason: 'parent of ${e.key}');
    }
    for (final key in keys) {
      var depth = 1;
      var at = key;
      while (parents[at] != null) {
        at = parents[at]!;
        depth++;
        expect(depth, lessThanOrEqualTo(3), reason: key);
      }
    }
    expect(keys.where((k) => !parents.containsKey(k)), hasLength(10));
  });
}
