import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/grinder_labels.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';

Grinder _g(String name) => Grinder(
  id: name,
  createdAt: fixtureTime,
  updatedAt: fixtureTime,
  name: name,
  archived: false,
);

void main() {
  group('sortGrinders', () {
    test('sorts by lower-cased name, ignoring case', () {
      final sorted = sortGrinders([
        _g('niche'),
        _g('Comandante'),
        _g('Baratza'),
      ]);
      expect(sorted.map((g) => g.name), ['Baratza', 'Comandante', 'niche']);
    });

    test('does not mutate the input and handles empty', () {
      final input = [_g('b'), _g('a')];
      sortGrinders(input);
      expect(input.map((g) => g.name), ['b', 'a']);
      expect(sortGrinders(const []), isEmpty);
    });
  });
}
