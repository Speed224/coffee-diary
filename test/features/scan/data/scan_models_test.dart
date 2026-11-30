import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/features/scan/data/scan_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('mergeItemIds', () {
    test('single kinds are replaced', () {
      final merged = mergeItemIds(
        {
          CatalogKind.origin: ['a'],
          CatalogKind.process: ['p1'],
        },
        const CoffeePrefill(
          itemIds: {
            CatalogKind.origin: ['b'],
          },
        ),
      );
      expect(merged[CatalogKind.origin], ['b']);
      expect(merged[CatalogKind.process], ['p1']);
    });

    test('multi kinds are added, order kept, no duplicates', () {
      final merged = mergeItemIds(
        {
          CatalogKind.flavor: ['x', 'y'],
        },
        const CoffeePrefill(
          itemIds: {
            CatalogKind.flavor: ['z', 'x'],
            CatalogKind.variety: ['v'],
          },
        ),
      );
      expect(merged[CatalogKind.flavor], ['x', 'y', 'z']);
      expect(merged[CatalogKind.variety], ['v']);
    });
  });

  test('appendNotes puts a blank line between and ignores blanks', () {
    expect(appendNotes('Mine', 'Scanned'), 'Mine\n\nScanned');
    expect(appendNotes('Mine\n', ' Scanned '), 'Mine\n\nScanned');
    expect(appendNotes('', 'Scanned'), 'Scanned');
    expect(appendNotes('Mine', '  '), 'Mine');
    expect(appendNotes('Mine', null), 'Mine');
  });
}
