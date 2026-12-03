import 'package:coffee_diary/features/scan/data/known_names.dart';
import 'package:coffee_diary/features/scan/data/text_fold.dart';
import 'package:flutter_test/flutter_test.dart';

List<String> _words(String s) => tokens(foldText(s));

double? _sim(String name, String text) =>
    nameSimilarity(foldText(name), foldText(text));

void main() {
  test('OCR confusions and spaces match a known name', () {
    const cases = {
      ('Levissima', 'Lev1ssima'): KnownScores.confusion,
      ('Levissima', 'LEVlSSIMA'): KnownScores.confusion,
      ('Dari Coffee', 'Dar1 Coffee'): KnownScores.confusion,
      ('Bourbon', 'B0urb0n'): KnownScores.confusion,
      ('Rossi', 'Ro55i'): KnownScores.confusion,
      ('Bamberg', '8amberg'): KnownScores.confusion,
      ('Nomad', 'Nornad'): KnownScores.confusion,
      ('Wave', 'VVave'): KnownScores.confusion,
      ('Dolce', 'Clolce'): KnownScores.confusion,
      ('Dari Coffee', 'DariCoffee'): KnownScores.exact,
      ('Levissima', 'Le vissima'): KnownScores.exact,
    };
    for (final MapEntry(key: (name, ocr), value: want) in cases.entries) {
      expect(_sim(name, ocr), want, reason: '$name / $ocr');
    }
  });

  test('the tolerance grows with the length; short names need exact', () {
    const cases = {
      ('Dao', 'Dao'): true,
      ('Dao', 'Da0'): false, // < 4 letters: not even a confusion
      ('Kenya', 'Kenia'): false, // 4–5 letters: confusions only
      ('Ethiopia', 'Ethopia'): true, // 1 edit from 6
      ('Ethiopia', 'Etopia'): false,
      ('Ethiopia', 'Ehtiopia'): true, // a transposition is one edit
      ('Yirgacheffe', 'Yirgachefe'): true,
      ('Yirgacheffe', 'Yrgachefe'): true, // 2 edits from 11
      ('Yirgacheffe', 'Yrgachef'): false,
    };
    for (final MapEntry(key: (name, ocr), value: ok) in cases.entries) {
      expect(_sim(name, ocr) != null, ok, reason: '$name / $ocr');
    }
    expect(boundedDistance('ehtiopia', 'ethiopia', 2), 2);
    expect(boundedDistance('ehtiopia', 'ethiopia', 2, transpositions: true), 1);
  });

  test('no match on unrelated words', () {
    for (final (name, line) in const [
      ('Levissima', 'Lavazza Qualità Rossa'),
      ('Dari Coffee', 'Dark roast coffee beans'),
      ('Panna', 'Acqua minerale naturale'),
      ('San Benedetto', 'Sant Anna di Vinadio'),
    ]) {
      expect(bestWindow(_words(name), _words(line)), isNull, reason: name);
    }
  });

  test('a multi-token name inside a longer line, spaces dropped or not', () {
    final inside = bestWindow(
      _words('La Esperanza'),
      _words('Finca La Esperanza Gesha'),
    );
    expect(inside?.score, KnownScores.exact);
    expect(inside?.whole, isFalse);
    final joined = bestWindow(_words('La Esperanza'), _words('LAESPERANZA'));
    expect(joined?.score, KnownScores.exact);
    expect(joined?.whole, isTrue);
  });

  test('letter-spaced runs are joined before matching', () {
    const cases = {
      'D A R I': 'DARI',
      'D A R I  C O F F E E': 'DARI  COFFEE',
      'Torrefazione D A R I': 'Torrefazione DARI',
      'A B': 'A B',
      'Caffè e latte': 'Caffè e latte',
      'Lotto 1 2 3': 'Lotto 1 2 3',
    };
    for (final MapEntry(key: raw, value: want) in cases.entries) {
      expect(joinSpacedLetters(raw), want, reason: raw);
    }
    final lines = foldedLines(['D A R I  C O F F E E']);
    expect(bestWindow(_words('Dari Coffee'), lines.single)?.score, 1.0);
  });
}
