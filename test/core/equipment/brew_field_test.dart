import 'dart:convert';

import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const c = BrewFieldSetConverter();

  group('BrewFieldSetConverter', () {
    test('SQL form is comma-separated names in enum order', () {
      final set = {BrewField.pours, BrewField.dose, BrewField.water};
      expect(c.toSql(set), 'dose,water,pours');
      expect(c.fromSql(c.toSql(set)), set);
    });

    test('every subset size round-trips through SQL and JSON', () {
      final all = BrewField.values.toSet();
      for (final set in [
        <BrewField>{},
        {BrewField.grinder},
        all,
      ]) {
        expect(c.fromSql(c.toSql(set)), set);
        final wire = jsonDecode(jsonEncode(c.toJson(set))) as List<Object?>;
        expect(c.fromJson(wire), set);
      }
    });

    test('empty set is an empty string and reads back empty', () {
      expect(c.toSql({}), '');
      expect(c.fromSql(''), isEmpty);
      expect(c.toJson({}), isEmpty);
    });

    test('unknown and non-string names are dropped', () {
      expect(c.fromSql('pours,dose,nope'), {BrewField.dose, BrewField.pours});
      expect(c.fromJson(['water', 'nope', 3, null, 'dose']), {
        BrewField.dose,
        BrewField.water,
      });
    });

    test('JSON output is a list in enum order, readable as List<Object?>', () {
      final json = c.toJson({BrewField.pours, BrewField.water});
      expect(json, ['water', 'pours']);
      final List<Object?> decoded = jsonDecode('["pours","dose"]') as List;
      expect(c.fromJson(decoded), {BrewField.dose, BrewField.pours});
    });
  });

  group('effectiveRatioBasis', () {
    const water = {BrewField.water};
    const beverage = {BrewField.beverage};
    const both = {BrewField.water, BrewField.beverage};
    const none = <BrewField>{BrewField.dose};

    test('truth table', () {
      final cases = <(Set<BrewField>, RatioBasis, RatioBasis)>[
        (both, RatioBasis.water, RatioBasis.water),
        (both, RatioBasis.beverage, RatioBasis.beverage),
        (water, RatioBasis.water, RatioBasis.water),
        (water, RatioBasis.beverage, RatioBasis.water),
        (beverage, RatioBasis.water, RatioBasis.beverage),
        (beverage, RatioBasis.beverage, RatioBasis.beverage),
        (none, RatioBasis.water, RatioBasis.water),
        (none, RatioBasis.beverage, RatioBasis.beverage),
        (const {}, RatioBasis.water, RatioBasis.water),
      ];
      for (final (fields, preferred, expected) in cases) {
        expect(
          effectiveRatioBasis(fields, preferred),
          expected,
          reason: '$fields / $preferred',
        );
      }
    });

    test('basis maps to its numerator field', () {
      expect(RatioBasis.water.field, BrewField.water);
      expect(RatioBasis.beverage.field, BrewField.beverage);
    });
  });

  group('BrewField flags', () {
    test('only bloom and pours are timers', () {
      expect(BrewField.values.where((f) => f.isTimer), [
        BrewField.bloom,
        BrewField.pours,
      ]);
    });

    test('only dose is always on', () {
      expect(BrewField.values.where((f) => f.alwaysOn), [BrewField.dose]);
    });

    test('numeric fields have ranges; others have none', () {
      for (final f in BrewField.values) {
        expect(f.isNumeric, f.min != null && f.max != null, reason: f.name);
        if (f.isNumeric) expect(f.min! < f.max!, isTrue);
      }
      expect(BrewField.temperature.decimals, 0);
      expect(BrewField.dose.decimals, 1);
    });
  });
}
