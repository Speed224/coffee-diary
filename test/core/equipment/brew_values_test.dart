import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only drops hidden values and keeps dose', () {
    const v = BrewValues(
      doseGrams: 18,
      waterGrams: 40,
      beverageGrams: 36,
      waterTempC: 93,
      grinderId: 'g',
      grindSetting: '15',
    );
    final r = v.only({BrewField.beverage});
    expect(r.doseGrams, 18);
    expect(r.beverageGrams, 36);
    expect(r.waterGrams, isNull);
    expect(r.waterTempC, isNull);
    expect(r.grinderId, isNull);
    expect(r.grindSetting, isNull);
  });

  group('checkBrewValues', () {
    BrewValues dose(double d) => BrewValues(doseGrams: d);

    test('rejects values with extra decimals as ArgumentError', () {
      expect(() => checkBrewValues(dose(15.25)), throwsArgumentError);
      expect(() => checkBrewValues(dose(18.123)), throwsArgumentError);
      for (final f in [BrewField.water, BrewField.beverage]) {
        expect(
          () => checkBrewValues(
            BrewValues(
              doseGrams: 18,
              waterGrams: f == BrewField.water ? 36.05 : null,
              beverageGrams: f == BrewField.beverage ? 36.05 : null,
            ),
          ),
          throwsArgumentError,
          reason: f.name,
        );
      }
    });

    test('dose boundaries', () {
      expect(checkBrewValues(dose(1)).doseGrams, 1);
      expect(checkBrewValues(dose(1000)).doseGrams, 1000);
      expect(() => checkBrewValues(dose(0.9)), throwsRangeError);
      expect(() => checkBrewValues(dose(1000.1)), throwsRangeError);
    });

    test('other values pass through untouched', () {
      final r = checkBrewValues(
        const BrewValues(
          doseGrams: 18,
          waterGrams: 280,
          beverageGrams: 40,
          waterTempC: 93,
          grinderId: 'g1',
        ),
      );
      expect(r.waterGrams, 280);
      expect(r.beverageGrams, 40);
      expect(r.waterTempC, 93);
      expect(r.grinderId, 'g1');
    });
  });

  group('brewRatio', () {
    test('null when the basis amount or the dose is missing', () {
      expect(
        brewRatio(const BrewValues(doseGrams: 15), RatioBasis.water),
        isNull,
      );
      expect(
        brewRatio(const BrewValues(waterGrams: 250), RatioBasis.water),
        isNull,
      );
      expect(
        brewRatio(
          const BrewValues(doseGrams: 15, waterGrams: 250),
          RatioBasis.beverage,
        ),
        isNull,
      );
    });

    test('250 g on 15 g is 16.67; espresso 36/18 is 2', () {
      expect(
        brewRatio(
          const BrewValues(doseGrams: 15, waterGrams: 250),
          RatioBasis.water,
        ),
        closeTo(16.67, 0.01),
      );
      expect(
        brewRatio(
          const BrewValues(doseGrams: 18, beverageGrams: 36),
          RatioBasis.beverage,
        ),
        2,
      );
    });
  });

  group('grind clicks and RPM (ADR-0035)', () {
    const all = BrewValues(doseGrams: 15, grindClicks: 24.5, grindRpm: 1200);

    test('only keeps them with the grind setting and drops them without', () {
      final kept = all.only({BrewField.grindSetting});
      expect((kept.grindClicks, kept.grindRpm), (24.5, 1200));
      final dropped = all.only({BrewField.grinder});
      expect((dropped.grindClicks, dropped.grindRpm), (null, null));
      expect(dropped.doseGrams, 15);
    });

    test('checkBrewValues keeps valid values and checks the limits', () {
      final v = checkBrewValues(all);
      expect((v.grindClicks, v.grindRpm), (24.5, 1200));
      expect(
        checkBrewValues(const BrewValues(doseGrams: 15, grindClicks: 0))
            .grindClicks,
        0,
      );
      for (final bad in [
        const BrewValues(doseGrams: 15, grindClicks: 1000),
        const BrewValues(doseGrams: 15, grindClicks: -1),
        const BrewValues(doseGrams: 15, grindRpm: 9),
        const BrewValues(doseGrams: 15, grindRpm: 5001),
      ]) {
        expect(() => checkBrewValues(bad), throwsRangeError);
      }
      for (final bad in [
        const BrewValues(doseGrams: 15, grindClicks: 1.234),
        const BrewValues(doseGrams: 15, grindClicks: double.infinity),
        const BrewValues(doseGrams: 15, grindClicks: double.nan),
      ]) {
        expect(() => checkBrewValues(bad), throwsArgumentError);
      }
      // Not checked against a step or a grinder: any value inside the limits.
      expect(
        checkBrewValues(const BrewValues(doseGrams: 15, grindRpm: 1234))
            .grindRpm,
        1234,
      );
    });
  });
}
