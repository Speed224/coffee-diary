import 'dart:convert';

import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const c = BrewFieldSetConverter();

  group('BrewFieldSetConverter', () {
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
  });
}
