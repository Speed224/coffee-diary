import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final it = lookupAppLocalizations(const Locale('it'));

  // A use is a coffee or a rating (M5): the wording is generic, so the counts
  // from the repository (coffees + ratings) read right at any total.
  test('catalogUsage plurals, English', () {
    expect(en.catalogUsage(0), 'Not used');
    expect(en.catalogUsage(1), 'Used once');
    expect(en.catalogUsage(2), 'Used 2 times');
    expect(en.catalogUsage(12), 'Used 12 times');
  });

  test('catalogUsage plurals, Italian', () {
    expect(it.catalogUsage(0), 'Non usato');
    expect(it.catalogUsage(1), 'Usato una volta');
    expect(it.catalogUsage(3), 'Usato 3 volte');
  });

  test('catalogReplaceTitle names the label and the number of uses', () {
    expect(en.catalogReplaceTitle('Berry', 1), 'Replace “Berry” (1 use) with…');
    expect(
      en.catalogReplaceTitle('Berry', 5),
      'Replace “Berry” (5 uses) with…',
    );
    expect(
      it.catalogReplaceTitle('Frutti', 1),
      'Sostituisci “Frutti” (1 uso) con…',
    );
    expect(
      it.catalogReplaceTitle('Frutti', 4),
      'Sostituisci “Frutti” (4 usi) con…',
    );
  });

  test('the wording does not mention coffees only', () {
    for (final text in [en.catalogUsage(2), en.catalogReplaceTitle('X', 2)]) {
      expect(text.toLowerCase(), isNot(contains('coffee')));
    }
    for (final text in [it.catalogUsage(2), it.catalogReplaceTitle('X', 2)]) {
      expect(text.toLowerCase(), isNot(contains('caffè')));
    }
  });
}
