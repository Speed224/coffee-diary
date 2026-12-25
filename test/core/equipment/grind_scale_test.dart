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

  // R24 (ADR-0063, spec r24 section 4).
  test('dialText: turn.number.click or number.click, whole clicks only', () {
    const c5 = (clicksPerNumber: 5, clicksPerTurn: 50);
    const j = (clicksPerNumber: 10, clicksPerTurn: 100);
    const c3 = (clicksPerNumber: 3, clicksPerTurn: 30);
    const k = (clicksPerNumber: 10, clicksPerTurn: null);
    for (final (clicks, notation, text) in <(num?, DialNotation?, String?)>[
      (30, c5, '0.6.0'),
      (27.0, c5, '0.5.2'),
      (49, c5, '0.9.4'),
      (50, c5, '1.0.0'),
      (88, j, '0.8.8'),
      (430, j, '4.3.0'),
      (41, c3, '1.3.2'),
      (65, k, '6.5'),
      (123, k, '12.3'),
      (0, k, '0.0'),
      (24.5, c5, null),
      (null, c5, null),
      (30, null, null),
    ]) {
      expect(dialText(clicks, notation), text, reason: '$clicks $notation');
    }
  });

  test('checkGrinderCalibration: nothing and a full set pass, each rule '
      'rejects', () {
    checkGrinderCalibration();
    checkGrinderCalibration(clickStep: 0.5);
    checkGrinderCalibration(clickStep: 0.5, clickMicrons: 12.5);
    checkGrinderCalibration(
      clickStep: 1,
      clickMicrons: 15,
      clicksPerNumber: 5,
      clicksPerTurn: 50,
    );
    final rejected = <String, (double?, double?, int?, int?)>{
      'microns without a click step': (null, 15, null, null),
      'notation without a click step': (null, null, 5, null),
      'microns below 1': (1, 0.5, null, null),
      'microns above 200': (1, 201, null, null),
      'microns not finite': (1, double.nan, null, null),
      'one click per number': (1, null, 1, null),
      'eleven clicks per number': (1, null, 11, null),
      'notation on half clicks': (0.5, null, 5, null),
      'turn without number': (1, null, null, 50),
      'turn not a multiple': (1, null, 5, 52),
      'turn of one number': (1, null, 5, 5),
      'turn above 999': (1, null, 5, 1000),
    };
    for (final MapEntry(:key, :value) in rejected.entries) {
      final (step, microns, perNumber, perTurn) = value;
      expect(
        () => checkGrinderCalibration(
          clickStep: step,
          clickMicrons: microns,
          clicksPerNumber: perNumber,
          clicksPerTurn: perTurn,
        ),
        throwsArgumentError,
        reason: key,
      );
    }
  });
}
