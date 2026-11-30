import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/features/scan/data/scan_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every CatalogKind has exactly one ScanField', () {
    for (final kind in CatalogKind.values) {
      expect(ScanField.values.where((f) => f.kind == kind), hasLength(1));
      expect(ScanField.forKind(kind).kind, kind);
    }
  });

  test('field order is the form order', () {
    expect(ScanField.values.first, ScanField.roaster);
    expect(ScanField.values.last, ScanField.farm);
    expect(ScanField.variety.multiple, isTrue);
    expect(ScanField.origin.multiple, isFalse);
    expect(ScanField.name.multiple, isFalse);
  });

  test('suggestion identity is its key', () {
    const a = ScanSuggestion(
      field: ScanField.origin,
      text: 'Kenya',
      itemId: 'origin:KE',
      score: 0.9,
    );
    const b = ScanSuggestion(
      field: ScanField.origin,
      text: 'Kenia',
      itemId: 'origin:KE',
      score: 0.5,
    );
    const newValue = ScanSuggestion(
      field: ScanField.flavor,
      text: 'Jammy Taste',
      score: 0.5,
    );
    const roaster = ScanSuggestion(
      field: ScanField.roaster,
      text: 'Rossi',
      score: 0.5,
    );
    expect(a, b);
    expect({a, b}, hasLength(1));
    expect(a.isNew, isFalse);
    expect(newValue.isNew, isTrue);
    expect(newValue.key, 'flavor|jammy taste');
    expect(roaster.isNew, isFalse);
  });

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

    test('empty prefill lists change nothing and the input is not mutated', () {
      final current = {
        CatalogKind.origin: ['a'],
      };
      final merged = mergeItemIds(
        current,
        const CoffeePrefill(itemIds: {CatalogKind.origin: []}),
      );
      expect(merged[CatalogKind.origin], ['a']);
      merged[CatalogKind.origin]!.add('q');
      expect(current[CatalogKind.origin], ['a']);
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
