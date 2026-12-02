import 'package:coffee_diary/core/stock/altitude.dart';
import 'package:coffee_diary/features/scan/data/coffee_match.dart';
import 'package:coffee_diary/features/scan/data/label_bag_facts.dart';
import 'package:coffee_diary/features/scan/data/label_lexicon.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/scan_kit.dart';

DateTime _d(int y, int m, int d) => DateTime.utc(y, m, d);

/// Lines of one label → (roast date, grams, price).
final _rows = <(List<String>, DateTime?, int?, double?)>[
  // Roast dates: headings in several languages, formats, never in the future.
  (['Tostato il 23/02/2026'], _d(2026, 2, 23), null, null),
  (['Roasted on: 2026-03-04'], _d(2026, 3, 4), null, null),
  (['Roast date 05.10.26'], _d(2026, 10, 5), null, null),
  (['Data di tostatura: 23 febbraio 2026'], _d(2026, 2, 23), null, null),
  (['Roasted Feb 23, 2026'], _d(2026, 2, 23), null, null),
  (['Geröstet am 7. Okt 2026'], _d(2026, 10, 7), null, null),
  (['ROASTED ON', '23 Feb 2026'], _d(2026, 2, 23), null, null),
  (['Roasted on 02/23/2026'], _d(2026, 2, 23), null, null),
  (['Roasted on 23/02/2027'], null, null, null), // future
  (['Best before 23/02/2026'], null, null, null), // expiry heading
  (['Roasted 01/11/2026 Best before 01/05/2026'], _d(2026, 11, 1), null, null),
  (['07/11/2026'], null, null, null), // no heading
  (['Da consumarsi entro', '23/02/2026'], null, null, null),
  // Weights: metric first, ounces converted, doses ignored.
  (['250 g'], null, 250, null),
  (['NET WT 250G'], null, 250, null),
  (['1 kg'], null, 1000, null),
  (['0,5 kg'], null, 500, null),
  (['340 g / 12 oz'], null, 340, null),
  (['12 oz'], null, 340, null),
  (['Recipe: 18 g in, 36 g out'], null, null, null),
  // Prices need a currency mark.
  (['€ 14,50'], null, null, 14.5),
  (['12.90 EUR'], null, null, 12.9),
  (['1850 masl'], null, null, null),
];

/// Label lines → the altitude read (ADR-0042).
final _altitudes = <(List<String>, Altitude?)>[
  (['Altitude: 1900 m'], const Altitude(1900, 1900)),
  (['Altitudine 1.800 - 2.100 m s.l.m.'], const Altitude(1800, 2100)),
  (['1,800–2,100 MASL'], const Altitude(1800, 2100)),
  (['Altura: 1600 a 1800 msnm'], const Altitude(1600, 1800)),
  (['Höhe 1700/1900'], const Altitude(1700, 1900)),
  (['Grown at 1800 to 2000 m.a.s.l.'], const Altitude(1800, 2000)),
  (['Elevation: 5,900 ft'], const Altitude(1800, 1800)),
  (['Altitude', '1850 metri'], const Altitude(1850, 1850)),
  (['Altitude: N/A'], null),
  (['Altitude 9000 m'], null), // above 6000 m
  (['250 g', 'Lot 2024', 'Harvest 2025'], null), // numbers, no unit or heading
];

void main() {
  late LabelLexicon lexicon;

  test('altitude table', () {
    for (final (lines, expected) in _altitudes) {
      expect(
        readAltitude([pageOf(lines)]),
        expected,
        reason: lines.join(' | '),
      );
    }
  });

  setUpAll(() => lexicon = testLexicon());

  test('bag facts table', () {
    for (final (lines, roast, grams, price) in _rows) {
      final bag = readBagFacts([pageOf(lines)], scanToday);
      expect(
        (bag.roastDate, bag.weightGrams, bag.price),
        (roast, grams, price),
        reason: lines.join(' | '),
      );
    }
  });

  test('fixtures: weight read, expiry dates ignored', () {
    for (final name in ['en_specialty', 'messy', 'noise_only', 'pt_br']) {
      final bag = parseWith(lexicon, loadOcr(name)).bag;
      expect(bag.weightGrams, 250, reason: name);
      expect(bag.roastDate, isNull, reason: name);
    }
  });

  group('matching existing coffees', () {
    const verve = KnownCoffee(
      id: 'c1',
      name: 'Edgardo Tinoco',
      roaster: 'Verve Coffee Roasters',
      originIds: {'origin:HN'},
    );
    const otherRoaster = KnownCoffee(
      id: 'c2',
      name: 'Edgardo Tinoco',
      roaster: 'Sunrise Roasters',
    );
    const unrelated = KnownCoffee(
      id: 'c3',
      name: 'Gatomba Hill',
      roaster: 'Hazel & Pine',
    );

    test('same name and roaster (case, accents, OCR slips) is sure', () {
      final scan = parseWith(lexicon, loadOcr('label_honduras_cultivar'));
      final found = matchCoffees(scan, [unrelated, otherRoaster, verve]);
      expect(found.map((m) => m.coffee.id), ['c1']);
      expect(found.single.score, greaterThanOrEqualTo(MatchScores.sure));
    });

    test('"EI Silencio" read for "El Silencio"; nothing for a new coffee', () {
      final scan = parseWith(lexicon, loadOcr('label_colombia_dots'));
      const silencio = KnownCoffee(
        id: 'c4',
        name: 'El Silencio',
        roaster: 'Nowhere Future Coffee Roasters',
      );
      expect(
        matchCoffees(scan, [silencio, unrelated]).map((m) => m.coffee.id),
        ['c4'],
      );
      expect(matchCoffees(scan, [unrelated, otherRoaster]), isEmpty);
    });
  });
}
