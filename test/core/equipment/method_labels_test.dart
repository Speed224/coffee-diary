import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/built_in_method.dart';
import 'package:coffee_diary/core/equipment/method_icon.dart';
import 'package:coffee_diary/core/equipment/method_labels.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fixtures.dart';

BrewMethod _method({String? key, String? name, String id = 'x'}) => BrewMethod(
  id: id,
  builtInKey: key,
  name: name,
  icon: 'cup',
  fields: const {BrewField.dose},
  ratioBasis: RatioBasis.water,
  archived: false,
  createdAt: fixtureTime,
  updatedAt: fixtureTime,
);

void main() {
  final locales = {
    'en': lookupAppLocalizations(const Locale('en')),
    'it': lookupAppLocalizations(const Locale('it')),
  };

  for (final entry in locales.entries) {
    group('labels in ${entry.key}', () {
      final l10n = entry.value;

      test('every built-in method key has a name', () {
        for (final m in BuiltInMethod.values) {
          expect(l10n.brewMethodName(m.name), isNotEmpty, reason: m.name);
        }
      });

      test('every BrewField has a label', () {
        for (final f in BrewField.values) {
          expect(brewFieldLabel(l10n, f), isNotEmpty, reason: f.name);
        }
      });

      test('every MethodIcon has an accessible name and a glyph', () {
        for (final i in MethodIcon.values) {
          expect(methodIconLabel(l10n, i), isNotEmpty, reason: i.name);
          expect(methodIconData(i), isA<IconData>());
        }
      });
    });
  }

  test('EN and IT differ where expected', () {
    final en = locales['en']!;
    final it = locales['it']!;
    expect(brewFieldLabel(en, BrewField.beverage), 'Yield');
    expect(en.brewMethodName('frenchPress'), 'French press');
    expect(brewFieldLabel(it, BrewField.beverage), 'Resa');
    expect(brewFieldLabel(it, BrewField.water), 'Acqua');
  });

  group('methodLabel', () {
    final en = locales['en']!;

    test('built-in uses the localized name', () {
      expect(methodLabel(en, _method(key: 'v60')), 'V60');
    });

    test('unknown built-in key falls back to the key', () {
      expect(methodLabel(en, _method(key: 'mystery')), 'mystery');
    });

    test('custom uses its name, empty when missing', () {
      expect(methodLabel(en, _method(name: 'Kalita')), 'Kalita');
      expect(methodLabel(en, _method()), '');
    });
  });

  group('sortMethods', () {
    final en = locales['en']!;

    test('built-ins in enum order, unknown after, customs by label last', () {
      final input = [
        _method(name: 'zeta', id: '1'),
        _method(key: 'coldBrew', id: '2'),
        _method(name: 'Alpha', id: '3'),
        _method(key: 'mystery', id: '4'),
        _method(key: 'v60', id: '5'),
        _method(key: 'espresso', id: '6'),
      ];
      final sorted = sortMethods(input, en).map((m) => m.id).toList();
      expect(sorted, ['5', '6', '2', '4', '3', '1']);
    });

    test('does not mutate the input', () {
      final input = [_method(name: 'b', id: '1'), _method(key: 'v60', id: '2')];
      sortMethods(input, en);
      expect(input.first.id, '1');
    });

    test('all built-ins sort in BuiltInMethod order', () {
      final input = [
        for (final m in BuiltInMethod.values.reversed)
          _method(key: m.name, id: m.name),
      ];
      expect(sortMethods(input, en).map((m) => m.id).toList(), [
        for (final m in BuiltInMethod.values) m.name,
      ]);
    });
  });
}
