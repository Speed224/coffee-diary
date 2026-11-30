import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/built_in_method.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('there are nine built-ins with unique keys', () {
    expect(BuiltInMethod.values, hasLength(9));
    expect(
      BuiltInMethod.values.map((m) => m.name).toSet(),
      hasLength(BuiltInMethod.values.length),
    );
  });

  test('every set has dose and its ratio basis field', () {
    for (final m in BuiltInMethod.values) {
      expect(m.fields, contains(BrewField.dose), reason: m.name);
      expect(m.fields, contains(m.ratioBasis.field), reason: m.name);
    }
  });

  test('espresso defaults', () {
    expect(BuiltInMethod.espresso.fields, {
      BrewField.dose,
      BrewField.beverage,
      BrewField.temperature,
      BrewField.grinder,
      BrewField.grindSetting,
    });
    expect(BuiltInMethod.espresso.ratioBasis, RatioBasis.beverage);
  });

  test('V60 has bloom and pours; only pour-overs have pours', () {
    expect(
      BuiltInMethod.v60.fields,
      containsAll([BrewField.bloom, BrewField.pours]),
    );
    final withPours = BuiltInMethod.values
        .where((m) => m.fields.contains(BrewField.pours))
        .toSet();
    expect(withPours, {BuiltInMethod.v60, BuiltInMethod.chemex});
  });
}
