import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_rules.dart';
import 'package:coffee_diary/core/stock/lot_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('checkLotNumbers', () {
    test('rejects values out of range or not finite', () {
      expect(() => checkLotNumbers(weightGrams: 0), throwsRangeError);
      expect(() => checkLotNumbers(weightGrams: 100001), throwsRangeError);
      expect(
        () => checkLotNumbers(weightGrams: 1, lowStockThresholdGrams: -1),
        throwsRangeError,
      );
      expect(
        () => checkLotNumbers(weightGrams: 1, lowStockThresholdGrams: 5001),
        throwsRangeError,
      );
      expect(
        () => checkLotNumbers(weightGrams: 1, price: -0.01),
        throwsRangeError,
      );
      expect(
        () => checkLotNumbers(weightGrams: 1, price: 1000001),
        throwsRangeError,
      );
      expect(
        () => checkLotNumbers(weightGrams: 1, price: double.infinity),
        throwsArgumentError,
      );
      expect(
        () => checkLotNumbers(weightGrams: 1, price: double.nan),
        throwsArgumentError,
      );
    });
  });

  group('checkSingleValued', () {
    test('one distinct origin is fine, two are not', () {
      checkSingleValued({
        CatalogKind.origin: ['a', 'a'],
      });
      expect(
        () => checkSingleValued({
          CatalogKind.origin: ['a', 'b'],
        }),
        throwsArgumentError,
      );
    });
  });
}
