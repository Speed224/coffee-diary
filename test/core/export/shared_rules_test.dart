import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_rules.dart';
import 'package:coffee_diary/core/export/export_serializer.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/stock/lot_rules.dart';
import 'package:coffee_diary/core/utils/text.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('requireName', () {
    test('rejects null and blank', () {
      expect(() => requireName(null), throwsArgumentError);
      expect(() => requireName('   '), throwsArgumentError);
      expect(() => requireName(''), throwsArgumentError);
    });
  });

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

  group('normalizeSettings', () {
    test('resets a locale the app does not ship', () {
      expect(
        normalizeSettings(const AppSettings(locale: Locale('fr'))).locale,
        isNull,
      );
      expect(
        normalizeSettings(const AppSettings(locale: Locale('it'))).locale,
        const Locale('it'),
      );
      expect(normalizeSettings(const AppSettings()), const AppSettings());
    });
  });

  group('exportSerializer', () {
    test('writes local date-times as UTC', () {
      final local = DateTime.utc(2026, 3, 1, 12).toLocal();
      expect(
        exportSerializer.toJson<DateTime>(local),
        '2026-03-01T12:00:00.000Z',
      );
      expect(
        exportSerializer.toJson<DateTime>(DateTime.utc(2026, 3, 1, 12)),
        '2026-03-01T12:00:00.000Z',
      );
      expect(exportSerializer.toJson<int>(3), 3);
    });
  });
}
