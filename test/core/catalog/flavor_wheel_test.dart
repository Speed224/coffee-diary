import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:flutter_test/flutter_test.dart';

const _m2Keys = [
  'blackberry', 'blueberry', 'raspberry', 'strawberry', 'cherry', //
  'blackcurrant', 'grape', 'apple', 'pear', 'peach', 'apricot', 'plum',
  'lemon', 'lime', 'orange', 'grapefruit', 'bergamot', 'pineapple',
  'mango', 'passionFruit', 'raisin', 'jasmine', 'rose', 'hibiscus',
  'blackTea', 'honey', 'caramel', 'brownSugar', 'molasses', 'vanilla',
  'chocolate', 'darkChocolate', 'milkChocolate', 'cocoa', 'hazelnut',
  'almond', 'peanut', 'cinnamon', 'clove', 'blackPepper', 'tobacco',
  'cedar', 'winey',
];

void main() {
  const kind = CatalogKind.flavor;
  final keys = kind.builtInKeys;
  final parents = kind.builtInParents;

  test('111 unique keys in wheel order, flavors are not sorted by label', () {
    expect(keys, hasLength(111));
    expect(keys.toSet(), hasLength(111));
    expect(kind.sortByLabel, isFalse);
  });

  test('all 43 M2 keys are still present', () {
    expect(_m2Keys, hasLength(43));
    expect(keys, containsAll(_m2Keys));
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

  test('a parent comes before its children (depth-first order)', () {
    for (final e in parents.entries) {
      expect(keys.indexOf(e.value), lessThan(keys.indexOf(e.key)));
    }
  });

  test(
    'rootOf walks to the root; unknown keys and roots map to themselves',
    () {
      expect(kind.rootOf('blackberry'), 'fruity');
      expect(kind.rootOf('berry'), 'fruity');
      expect(kind.rootOf('fruity'), 'fruity');
      expect(kind.rootOf('chocolate'), 'nuttyCocoa');
      expect(kind.rootOf('molasses'), 'sweet');
      expect(kind.rootOf('nope'), 'nope');
      expect(CatalogKind.origin.rootOf('ET'), 'ET');
      expect(CatalogKind.origin.builtInParents, isEmpty);
    },
  );
}
