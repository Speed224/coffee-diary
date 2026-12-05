import 'package:coffee_diary/core/brew/extraction.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('checkTds', () {
    test('null (not measured) and values in range pass unchanged', () {
      expect(checkTds(null), isNull);
      for (final v in [0.01, 1.38, 9.99, 30.0]) {
        expect(checkTds(v), v);
      }
    });

    test('out of range, more than 2 decimals and non-finite throw', () {
      for (final v in [
        0.0,
        0.009,
        -1.0,
        30.01,
        31.0,
        1.385,
        double.nan,
        double.infinity,
      ]) {
        expect(() => checkTds(v), throwsArgumentError, reason: '$v');
      }
    });
  });

  group('extractionYield', () {
    test('is TDS x beverage / dose', () {
      // 1.38 % x 220 g / 15 g = 20.24 %
      expect(
        extractionYield(tds: 1.38, beverage: 220, dose: 15),
        closeTo(20.24, 1e-9),
      );
      expect(
        extractionYield(tds: 9, beverage: 36, dose: 18),
        closeTo(18, 1e-9),
      );
    });

    test('a missing input or a dose of 0 or less gives null', () {
      expect(extractionYield(beverage: 220, dose: 15), isNull);
      expect(extractionYield(tds: 1.38, dose: 15), isNull);
      expect(extractionYield(tds: 1.38, beverage: 220), isNull);
      expect(extractionYield(tds: 1.38, beverage: 220, dose: 0), isNull);
      expect(extractionYield(tds: 1.38, beverage: 220, dose: -5), isNull);
    });
  });

  test('the ideal range is 18-22 %', () {
    expect((idealExtraction.min, idealExtraction.max), (18.0, 22.0));
  });
}
