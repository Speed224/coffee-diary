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
  });

  group('brewRatio', () {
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
  });
}
