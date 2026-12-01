import 'package:coffee_diary/core/equipment/grind_scale.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('checkGrinderScales', () {
    test('nothing, full clicks and full rpm pass', () {
      checkGrinderScales();
      checkGrinderScales(clickMin: 0, clickMax: 40, clickStep: 1);
      checkGrinderScales(clickMin: 0, clickMax: 10, clickStep: 0.1);
      checkGrinderScales(rpmMin: 400, rpmMax: 1200);
      checkGrinderScales(
        clickMin: 0,
        clickMax: 40,
        clickStep: 1,
        rpmMin: 10,
        rpmMax: 5000,
      );
    });

    test('a partial set is an ArgumentError', () {
      expect(
        () => checkGrinderScales(clickMin: 0, clickMax: 40),
        throwsArgumentError,
      );
      expect(() => checkGrinderScales(clickStep: 1), throwsArgumentError);
      expect(() => checkGrinderScales(rpmMin: 100), throwsArgumentError);
      expect(() => checkGrinderScales(rpmMax: 100), throwsArgumentError);
    });

    test('decimals, whole steps, step count and rpm multiples', () {
      expect(
        () => checkGrinderScales(clickMin: 0.123, clickMax: 10, clickStep: 1),
        throwsArgumentError,
      );
      expect(
        () => checkGrinderScales(clickMin: 0, clickMax: 10.5, clickStep: 1),
        throwsArgumentError,
      );
      expect(
        () => checkGrinderScales(clickMin: 0, clickMax: 300, clickStep: 0.1),
        throwsArgumentError,
      );
      expect(
        () => checkGrinderScales(rpmMin: 105, rpmMax: 1200),
        throwsArgumentError,
      );
      expect(
        () => checkGrinderScales(
          clickMin: double.nan,
          clickMax: 10,
          clickStep: 1,
        ),
        throwsArgumentError,
      );
    });
  });
}
