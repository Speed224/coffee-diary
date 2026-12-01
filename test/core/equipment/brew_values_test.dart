import 'package:coffee_diary/core/db/app_database.dart';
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

  test('only keeps every shown value, even without dose in the set', () {
    const v = BrewValues(
      doseGrams: 18,
      waterGrams: 40,
      waterTempC: 93,
      grinderId: 'g',
      grindSetting: '15',
    );
    final r = v.only({
      BrewField.water,
      BrewField.temperature,
      BrewField.grinder,
      BrewField.grindSetting,
    });
    expect(r.doseGrams, 18);
    expect(r.waterGrams, 40);
    expect(r.waterTempC, 93);
    expect(r.grinderId, 'g');
    expect(r.grindSetting, '15');
    expect(v.only({}).doseGrams, 18);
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

    test('values at the decimal limit pass', () {
      expect(checkBrewValues(dose(15.2)).doseGrams, 15.2);
      expect(checkBrewValues(dose(18.0)).doseGrams, 18);
      final v = checkBrewValues(
        const BrewValues(
          doseGrams: 17.9,
          waterGrams: 280.1,
          beverageGrams: 36.5,
          waterTempC: 92,
        ),
      );
      expect(v.waterGrams, 280.1);
      expect(v.beverageGrams, 36.5);
      expect(v.waterTempC, 92);
    });

    test('dose boundaries', () {
      expect(checkBrewValues(dose(1)).doseGrams, 1);
      expect(checkBrewValues(dose(1000)).doseGrams, 1000);
      expect(() => checkBrewValues(dose(0.9)), throwsRangeError);
      expect(() => checkBrewValues(dose(1000.1)), throwsRangeError);
    });

    test('grams boundaries for water and beverage', () {
      for (final f in [BrewField.water, BrewField.beverage]) {
        BrewValues with_(double x) => BrewValues(
          doseGrams: 18,
          waterGrams: f == BrewField.water ? x : null,
          beverageGrams: f == BrewField.beverage ? x : null,
        );
        expect(() => checkBrewValues(with_(f.min! - 0.1)), throwsRangeError);
        expect(checkBrewValues(with_(f.min!.toDouble())).doseGrams, 18);
        expect(checkBrewValues(with_(f.max!.toDouble())).doseGrams, 18);
        expect(() => checkBrewValues(with_(f.max! + 0.1)), throwsRangeError);
      }
    });

    test('temperature boundaries', () {
      BrewValues t(int x) => BrewValues(doseGrams: 18, waterTempC: x);
      expect(checkBrewValues(t(0)).waterTempC, 0);
      expect(checkBrewValues(t(100)).waterTempC, 100);
      expect(() => checkBrewValues(t(-1)), throwsRangeError);
      expect(() => checkBrewValues(t(101)), throwsRangeError);
    });

    test('missing dose is an ArgumentError', () {
      expect(() => checkBrewValues(const BrewValues()), throwsArgumentError);
      expect(
        () => checkBrewValues(const BrewValues(waterGrams: 250)),
        throwsArgumentError,
      );
    });

    test('NaN and infinity are rejected for any numeric field', () {
      expect(() => checkBrewValues(dose(double.nan)), throwsArgumentError);
      expect(() => checkBrewValues(dose(double.infinity)), throwsArgumentError);
      expect(
        () => checkBrewValues(dose(double.negativeInfinity)),
        throwsArgumentError,
      );
      expect(
        () => checkBrewValues(
          const BrewValues(doseGrams: 18, waterGrams: double.nan),
        ),
        throwsArgumentError,
      );
      expect(
        () => checkBrewValues(
          const BrewValues(doseGrams: 18, beverageGrams: double.infinity),
        ),
        throwsArgumentError,
      );
    });

    test('grind setting is trimmed; blank becomes null', () {
      BrewValues g(String? s) => BrewValues(doseGrams: 18, grindSetting: s);
      expect(checkBrewValues(g('  15 clicks ')).grindSetting, '15 clicks');
      expect(checkBrewValues(g('  ')).grindSetting, isNull);
      expect(checkBrewValues(g(null)).grindSetting, isNull);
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

    test('null for a zero or negative dose, never infinity', () {
      expect(
        brewRatio(
          const BrewValues(doseGrams: 0, waterGrams: 250),
          RatioBasis.water,
        ),
        isNull,
      );
      expect(
        brewRatio(
          const BrewValues(doseGrams: -1, waterGrams: 250),
          RatioBasis.water,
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

  test('Recipe.values exposes the stored brew values', () {
    final t = DateTime.utc(2026);
    final r = Recipe(
      id: 'r',
      methodId: 'm',
      name: 'n',
      doseGrams: 18,
      beverageGrams: 36,
      waterTempC: 93,
      grinderId: 'g',
      grindSetting: '15',
      createdAt: t,
      updatedAt: t,
    ).values;
    expect(r.doseGrams, 18);
    expect(r.waterGrams, isNull);
    expect(r.beverageGrams, 36);
    expect(r.waterTempC, 93);
    expect(r.grinderId, 'g');
    expect(r.grindSetting, '15');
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

    test('present reports grindSetting for either value alone', () {
      expect(
        const BrewValues(doseGrams: 1, grindClicks: 3).present,
        contains(BrewField.grindSetting),
      );
      expect(
        const BrewValues(doseGrams: 1, grindRpm: 100).present,
        contains(BrewField.grindSetting),
      );
      expect(
        const BrewValues(doseGrams: 1).present,
        isNot(contains(BrewField.grindSetting)),
      );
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

    test('Recipe.values and Brew.values carry both columns', () {
      final t = DateTime.utc(2026);
      final r = Recipe(
        id: 'r',
        methodId: 'm',
        name: 'n',
        doseGrams: 18,
        grindClicks: 12.25,
        grindRpm: 800,
        createdAt: t,
        updatedAt: t,
      ).values;
      expect((r.grindClicks, r.grindRpm), (12.25, 800));
    });
  });
}
