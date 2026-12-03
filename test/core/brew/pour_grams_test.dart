import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/brew/pour_grams.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('adviseWater (ADR-0047)', () {
    test('fills an empty water with the sum of every part', () {
      final r = adviseWater(pours: [100, 99.9], bloom: 40.2, hasBloom: true);
      expect(r, (advice: WaterAdvice.fill, sum: 240.1));
    });

    test('hints when the water differs, never when it matches', () {
      expect(adviseWater(pours: [120, 120], water: 250), (
        advice: WaterAdvice.mismatch,
        sum: 240.0,
      ));
      expect(adviseWater(pours: [120, 120], water: 240), (
        advice: WaterAdvice.none,
        sum: 240.0,
      ));
    });

    test('a part without grams (the bloom included) gives no advice', () {
      const none = (advice: WaterAdvice.none, sum: null);
      expect(adviseWater(pours: [100, null]), none);
      expect(adviseWater(pours: [100], hasBloom: true), none);
      expect(adviseWater(pours: const []), none);
      // Without a bloom, its grams are not a part.
      expect(adviseWater(pours: [100], bloom: 40), (
        advice: WaterAdvice.fill,
        sum: 100.0,
      ));
    });

    test('a sum outside the water field is not filled', () {
      expect(adviseWater(pours: [0]).advice, WaterAdvice.none);
      expect(adviseWater(pours: [5000, 5000, 5000]).advice, WaterAdvice.none);
    });
  });

  test('checkPourGrams: 0–5000, one decimal, never rounded', () {
    for (final ok in [0.0, 0.1, 100.0, 5000.0]) {
      expect(() => checkPourGrams(ok, 'g'), returnsNormally);
    }
    expect(() => checkPourGrams(-0.1, 'g'), throwsRangeError);
    expect(() => checkPourGrams(5000.1, 'g'), throwsRangeError);
    expect(() => checkPourGrams(10.25, 'g'), throwsArgumentError);
    expect(() => checkPourGrams(double.nan, 'g'), throwsArgumentError);
  });

  test('PourPlan keeps only what the method has; total rounds', () {
    const plan = PourPlan(bloomGrams: 40.1, pours: [100.1, 100.1]);
    expect(plan.total, 240.3);
    expect(plan.only({BrewField.pours}), const PourPlan(pours: [100.1, 100.1]));
    expect(plan.only({BrewField.bloom}).pours, isEmpty);
    expect(const PourPlan().total, isNull);
  });

  test('checkBrewTiming: grams are checked and bloom grams need a bloom', () {
    const timing = BrewTiming(
      totalMs: 120000,
      bloomPourEndMs: 10000,
      bloomEndMs: 30000,
      bloomPourGrams: 40,
      pours: [PourInterval(40000, 60000, 100)],
    );
    expect(checkBrewTiming(timing), timing);
    expect(
      () => checkBrewTiming(
        const BrewTiming(totalMs: 120000, bloomPourGrams: 40),
      ),
      throwsArgumentError,
    );
    expect(
      () => checkBrewTiming(
        const BrewTiming(
          totalMs: 120000,
          pours: [PourInterval(40000, 60000, 5001)],
        ),
      ),
      throwsRangeError,
    );
    expect(
      timing.withGrams(pours: [null]).pours.single,
      const PourInterval(40000, 60000),
    );
  });
}
