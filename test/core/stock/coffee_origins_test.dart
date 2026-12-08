import 'package:coffee_diary/core/stock/coffee_origins.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('checkOriginPercents (RB5)', () {
    test('valid: none, all adding up to 100, some leaving a rest', () {
      checkOriginPercents(const []);
      checkOriginPercents(const [null]);
      checkOriginPercents(const [null, null, null]);
      checkOriginPercents(const [70, 30]);
      checkOriginPercents(const [70, null]);
      checkOriginPercents(const [40, 30, null]);
    });

    test('invalid: over, not 100, no rest, single, range, too many', () {
      for (final bad in <List<int?>>[
        [70, 40], // over 100
        [60, 30], // all set, not 100
        [70, 30, null], // nothing left for the empty one
        [100, null],
        [50], // a single origin has no percentage
        [0, 100],
        [101, null],
        [null, null, null, null, null, null], // more than 5
      ]) {
        expect(
          () => checkOriginPercents(bad),
          throwsA(anything),
          reason: '$bad',
        );
      }
    });
  });

  test(
    'originShares: set ones as given, the rest equal, all equal if none',
    () {
      expect(originShares(const []), isEmpty);
      expect(originShares(const [null]), [1.0]);
      expect(originShares(const [70, null]), [0.7, closeTo(0.3, 1e-9)]);
      expect(originShares(const [50, null, null]), [0.5, 0.25, 0.25]);
      final thirds = originShares(const [null, null, null]);
      expect(thirds, everyElement(closeTo(1 / 3, 1e-9)));
      expect(thirds.fold<double>(0, (a, b) => a + b), closeTo(1, 1e-9));
    },
  );

  test('speciesMix: sums per species, largest remainder, unknown part', () {
    // 70/30 Arabica + Robusta.
    expect(
      speciesMix(const [
        (speciesId: 'arabica', percent: 70),
        (speciesId: 'robusta', percent: null),
      ]),
      [
        (speciesId: 'arabica', percent: 70),
        (speciesId: 'robusta', percent: 30),
      ],
    );
    // Same species twice are one part; an origin without species is "null".
    expect(
      speciesMix(const [
        (speciesId: 'arabica', percent: 20),
        (speciesId: null, percent: 30),
        (speciesId: 'arabica', percent: null),
      ]),
      [(speciesId: 'arabica', percent: 70), (speciesId: null, percent: 30)],
    );
    // Thirds still add up to 100.
    final thirds = speciesMix(const [
      (speciesId: 'a', percent: null),
      (speciesId: 'b', percent: null),
      (speciesId: 'c', percent: null),
    ]);
    expect(thirds.map((p) => p.percent).fold<int>(0, (a, b) => a + b), 100);
    expect(thirds.map((p) => p.percent), [34, 33, 33]);
    // No species anywhere: no line.
    expect(
      speciesMix(const [
        (speciesId: null, percent: null),
        (speciesId: null, percent: null),
      ]),
      isEmpty,
    );
    // A single origin shows just its species.
    expect(speciesMix(const [(speciesId: 'arabica', percent: null)]), [
      (speciesId: 'arabica', percent: 100),
    ]);
  });
}
