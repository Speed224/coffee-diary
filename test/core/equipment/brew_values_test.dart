import 'dart:convert';

import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/brew_values.dart';
import 'package:coffee_diary/core/equipment/built_in_method.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'converter round-trips SQL and JSON in enum order, dropping unknowns',
    () {
      const c = BrewFieldSetConverter();
      final set = {BrewField.pours, BrewField.dose, BrewField.water};
      expect(c.toSql(set), 'dose,water,pours');
      expect(c.fromSql('pours,dose,nope'), {BrewField.dose, BrewField.pours});
      expect(c.fromSql(''), isEmpty);
      final wire = jsonDecode(jsonEncode(c.toJson(set))) as List<Object?>;
      expect(c.fromJson(wire), set);
    },
  );

  test('effectiveRatioBasis', () {
    const both = {BrewField.water, BrewField.beverage};
    expect(effectiveRatioBasis(both, RatioBasis.beverage), RatioBasis.beverage);
    expect(
      effectiveRatioBasis({BrewField.beverage}, RatioBasis.water),
      RatioBasis.beverage,
    );
    expect(
      effectiveRatioBasis({BrewField.water}, RatioBasis.beverage),
      RatioBasis.water,
    );
    expect(
      effectiveRatioBasis({BrewField.dose}, RatioBasis.beverage),
      RatioBasis.beverage,
    );
  });

  test('built-ins include dose and their ratio field', () {
    for (final m in BuiltInMethod.values) {
      expect(m.fields, contains(BrewField.dose));
      expect(m.fields, contains(m.ratioBasis.field));
    }
  });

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

  test('checkBrewValues enforces ranges, dose and finiteness', () {
    BrewValues dose(double d) => BrewValues(doseGrams: d);
    expect(checkBrewValues(dose(1)).doseGrams, 1);
    expect(checkBrewValues(dose(1000)).doseGrams, 1000);
    expect(() => checkBrewValues(dose(0.9)), throwsRangeError);
    expect(() => checkBrewValues(dose(1000.1)), throwsRangeError);
    expect(() => checkBrewValues(const BrewValues()), throwsArgumentError);
    expect(() => checkBrewValues(dose(double.nan)), throwsArgumentError);
    expect(() => checkBrewValues(dose(double.infinity)), throwsArgumentError);
    expect(
      () => checkBrewValues(const BrewValues(doseGrams: 18, waterTempC: 101)),
      throwsRangeError,
    );
    expect(
      checkBrewValues(const BrewValues(doseGrams: 18, grindSetting: '  '))
          .grindSetting,
      isNull,
    );
  });

  test('brewRatio', () {
    expect(
      brewRatio(const BrewValues(doseGrams: 15), RatioBasis.water),
      isNull,
    );
    expect(
      brewRatio(
        const BrewValues(doseGrams: 15, waterGrams: 250),
        RatioBasis.water,
      ),
      closeTo(16.67, 0.01),
    );
  });
}
