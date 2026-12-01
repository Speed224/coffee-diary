import 'package:coffee_diary/core/equipment/grind_scale.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GrindScale', () {
    const clicks = GrindScale(min: 0, max: 40, step: 1);

    test('snap rounds to a position and clamps', () {
      expect(clicks.snap(12.4), 12);
      expect(clicks.snap(-3), 0);
      expect(clicks.snap(99), 40);
      const fine = GrindScale(min: 0, max: 10, step: 0.25);
      expect(fine.snap(3.1), 3.0);
      expect(fine.snap(3.2), 3.25);
      const tenth = GrindScale(min: 0, max: 10, step: 0.1);
      expect(tenth.snap(0.30000000000000004), 0.3);
    });
  });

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

    test('limits and order are RangeErrors', () {
      expect(
        () => checkGrinderScales(clickMin: -1, clickMax: 10, clickStep: 1),
        throwsRangeError,
      );
      expect(
        () => checkGrinderScales(clickMin: 0, clickMax: 1000, clickStep: 1),
        throwsRangeError,
      );
      expect(
        () => checkGrinderScales(clickMin: 5, clickMax: 5, clickStep: 1),
        throwsRangeError,
      );
      expect(
        () => checkGrinderScales(clickMin: 6, clickMax: 5, clickStep: 1),
        throwsRangeError,
      );
      expect(
        () => checkGrinderScales(rpmMin: 5, rpmMax: 100),
        throwsRangeError,
      );
      expect(
        () => checkGrinderScales(rpmMin: 100, rpmMax: 5010),
        throwsRangeError,
      );
      expect(
        () => checkGrinderScales(rpmMin: 200, rpmMax: 200),
        throwsRangeError,
      );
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
