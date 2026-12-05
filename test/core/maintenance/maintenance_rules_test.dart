import 'package:coffee_diary/core/equipment/grinder_burrs.dart';
import 'package:coffee_diary/core/maintenance/maintenance_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('checkMaintenance', () {
    test('returns the trimmed name and the one interval', () {
      expect(checkMaintenance(name: ' Clean ', intervalDays: 3650), (
        name: 'Clean',
        days: 3650,
        grams: null,
      ));
      expect(
        checkMaintenance(
          name: 'x' * maxMaintenanceNameLength,
          intervalGrams: 100,
          grinderId: 'g',
        ),
        (name: 'x' * 60, days: null, grams: 100),
      );
      // 60 emoji are 60 characters, not 120 code units.
      checkMaintenance(name: '\u{1F600}' * 60, intervalDays: 1);
    });

    test('rule breaks throw', () {
      for (final call in <void Function()>[
        () => checkMaintenance(name: '  ', intervalDays: 1),
        () => checkMaintenance(name: 'x' * 61, intervalDays: 1),
        () => checkMaintenance(name: 'x'),
        () => checkMaintenance(name: 'x', intervalDays: 1, intervalGrams: 100),
        () => checkMaintenance(name: 'x', intervalDays: 0),
        () => checkMaintenance(name: 'x', intervalDays: 3651),
        () => checkMaintenance(name: 'x', intervalGrams: 99, grinderId: 'g'),
        () => checkMaintenance(name: 'x', intervalGrams: 150, grinderId: 'g'),
        () =>
            checkMaintenance(name: 'x', intervalGrams: 1000100, grinderId: 'g'),
        () => checkMaintenance(name: 'x', intervalGrams: 5000),
      ]) {
        expect(call, throwsArgumentError);
      }
    });
  });

  group('checkGrinderBurrs', () {
    test('valid combinations pass', () {
      checkGrinderBurrs(null, null);
      checkGrinderBurrs('flat', 10);
      checkGrinderBurrs('conical', 150);
      checkGrinderBurrs('blade', null);
      checkGrinderBurrs('aNewerShape', 64); // unknown names are kept
    });

    test('bad size, blade with a size and bad type text throw', () {
      expect(() => checkGrinderBurrs('flat', 9), throwsRangeError);
      expect(() => checkGrinderBurrs(null, 151), throwsRangeError);
      expect(() => checkGrinderBurrs('blade', 40), throwsArgumentError);
      expect(() => checkGrinderBurrs('', null), throwsArgumentError);
      expect(() => checkGrinderBurrs('x' * 33, null), throwsArgumentError);
    });

    test('burrTypeOf maps names and treats unknown as unset', () {
      expect(burrTypeOf('flat'), BurrType.flat);
      expect(burrTypeOf('aNewerShape'), isNull);
      expect(burrTypeOf(null), isNull);
    });
  });
}
