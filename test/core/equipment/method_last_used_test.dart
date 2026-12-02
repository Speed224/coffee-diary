import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/method_labels.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fixtures.dart';

BrewMethod _m(String id, {String? key, String? name}) => BrewMethod(
  id: id,
  builtInKey: key,
  name: name,
  icon: 'cup',
  fields: const {BrewField.dose},
  ratioBasis: RatioBasis.water,
  archived: false,
  sortOrder: 0,
  createdAt: fixtureTime,
  updatedAt: fixtureTime,
);

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  group('sortMethods(lastUsed:)', () {
    test('used methods first, latest first, then the default order', () {
      final input = [
        _m('v60', key: 'v60'),
        _m('esp', key: 'espresso'),
        _m('chem', key: 'chemex'),
        _m('zeta', name: 'Zeta'),
        _m('alpha', name: 'Alpha'),
      ];
      final sorted = sortMethods(
        input,
        en,
        lastUsed: {
          'alpha': DateTime.utc(2026, 5, 1),
          'esp': DateTime.utc(2026, 6, 1),
        },
      ).map((m) => m.id).toList();
      expect(sorted, ['esp', 'alpha', 'v60', 'chem', 'zeta']);
    });
  });
}
