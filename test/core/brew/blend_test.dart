import 'package:coffee_diary/core/brew/blend.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  BlendPartDraft part(String lot, double? grams) => (lotId: lot, grams: grams);

  test('checkBlend: 0-1 parts keep the dose, a blend returns the sum', () {
    expect(checkBlend(const [], 15), 15);
    expect(checkBlend([part('a', null)], 15), 15);
    expect(checkBlend([part('a', 10), part('b', 5.5)], 99), 15.5);
    // Sums of tenths are rounded, not left as 0.30000000000000004.
    expect(checkBlend([part('a', 10.1), part('b', 5.2)], 0), 15.3);
    expect(checkBlend([for (var i = 0; i < 5; i++) part('l$i', 4)], 0), 20);
  });

  test('checkBlend refuses what BL3-BL5 forbid', () {
    for (final (name, parts) in <(String, List<BlendPartDraft>)>[
      ('six parts', [for (var i = 0; i < 6; i++) part('l$i', 4)]),
      ('a bag twice', [part('a', 10), part('a', 5)]),
      ('a part without grams', [part('a', 10), part('b', null)]),
      ('zero grams', [part('a', 10), part('b', 0)]),
      ('negative grams', [part('a', 20), part('b', -5)]),
      ('two decimals', [part('a', 10), part('b', 5.25)]),
      ('over 1000 g', [part('a', 1000), part('b', 1)]),
    ]) {
      expect(
        () => checkBlend(parts, 15),
        throwsA(anyOf(isA<ArgumentError>(), isA<RangeError>())),
        reason: name,
      );
    }
  });

  test('blendPercents are whole numbers that always add up to 100', () {
    expect(blendPercents([10, 5]), [67, 33]);
    expect(blendPercents([1, 1, 1]), [34, 33, 33]);
    expect(blendPercents([0, 0]), [0, 0]);
    expect(blendPercents([5, 0]), [100, 0]);
    expect(blendPercents([]), isEmpty);
    for (final grams in <List<double>>[
      [1, 2, 3, 4, 5],
      [33.3, 33.3, 33.4],
      [1, 1000, 1],
      [7, 7, 7, 7, 7],
    ]) {
      expect(blendPercents(grams).fold<int>(0, (a, b) => a + b), 100);
    }
  });

  test('blendByCoffee adds bags of one coffee in first-appearance order', () {
    final r = blendByCoffee([
      (coffeeId: 'e', name: 'Etiopia', grams: 6),
      (coffeeId: 'b', name: 'Brasile', grams: 5),
      (coffeeId: 'e', name: 'Etiopia', grams: 4),
      (coffeeId: 'k', name: 'Kenya', grams: null),
    ]);
    expect(r.map((c) => (c.coffeeId, c.name, c.grams)), [
      ('e', 'Etiopia', 10),
      ('b', 'Brasile', 5),
      ('k', 'Kenya', 0),
    ]);
  });
}
