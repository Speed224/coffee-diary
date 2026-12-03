import 'package:coffee_diary/core/brew/retention.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

Brew _brew(String method, double dose, double? water, double? cup) => Brew(
  id: '$method-$dose-$water-$cup',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  methodId: method,
  doseGrams: dose,
  waterGrams: water,
  beverageGrams: cup,
  pours: const [],
  brewedAt: DateTime.utc(2026),
);

void main() {
  test('retainedWater: water − cup, per gram of dose; never an error', () {
    final r = retainedWater(water: 260, beverage: 225, dose: 16.5);
    expect(r?.grams, 35);
    expect(r?.perGram, closeTo(2.12, 0.01));
    // A cup above the water (or missing values) shows nothing.
    expect(retainedWater(water: 36, beverage: 40, dose: 18), isNull);
    expect(retainedWater(water: 260, beverage: null, dose: 16), isNull);
    expect(retainedWater(water: 260, beverage: 220, dose: 0), isNull);
  });

  test('averageRetention needs 3 brews of the method with all values', () {
    final brews = [
      _brew('v60', 15, 250, 220), // 2.0
      _brew('v60', 20, 300, 254), // 2.3
      _brew('v60', 15, 250, null), // no cup: skipped
      _brew('chemex', 30, 500, 400), // another method
    ];
    expect(averageRetention(brews, 'v60'), isNull);
    final more = [...brews, _brew('v60', 10, 200, 183)]; // 1.7
    expect(averageRetention(more, 'v60'), closeTo(2.0, 1e-9));
  });

  test('estimateYield: water − 2 g/g by default, or the average', () {
    expect(estimateYield(water: 260, dose: 18), 224);
    expect(estimateYield(water: 260, dose: 18, perGram: 2.5), 215);
    expect(estimateYield(water: null, dose: 18), isNull);
    expect(estimateYield(water: 30, dose: 18), isNull);
  });
}
