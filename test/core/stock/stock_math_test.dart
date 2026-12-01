import 'package:coffee_diary/core/stock/stock_math.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/test_db.dart';

void main() {
  group('stockStatusOf', () {
    test('truth table', () {
      const o = StockStatus.overdrawn;
      const f = StockStatus.finished;
      const l = StockStatus.low;
      const k = StockStatus.ok;
      expect(stockStatusOf(-0.1, 50), o);
      expect(stockStatusOf(-100, 0), o);
      expect(stockStatusOf(0, 50), f);
      expect(stockStatusOf(0, 0), f);
      expect(stockStatusOf(0.1, 50), l);
      expect(stockStatusOf(49.9, 50), l);
      expect(stockStatusOf(50, 50), k); // equal to threshold is ok
      expect(stockStatusOf(50.1, 50), k);
      expect(stockStatusOf(0.1, 0), k); // threshold 0 = never low
      expect(stockStatusOf(250, 0), k);
    });
  });

  test('roundGrams hides float noise at 0.1 g', () {
    expect(roundGrams(0.1 + 0.2), 0.3);
    expect(roundGrams(249.96), 250.0);
    expect(roundGrams(-0.04), 0.0);
    expect(roundGrams(18.04), 18.0);
    expect(roundGrams(18.06), 18.1);
  });

  test('crossedDepletion truth table', () {
    expect(crossedDepletion(10, 0), isTrue);
    expect(crossedDepletion(10, -5), isTrue);
    expect(crossedDepletion(0.1, 0), isTrue);
    expect(crossedDepletion(10, 0.1), isFalse);
    expect(crossedDepletion(0, 0), isFalse);
    expect(crossedDepletion(0, -5), isFalse);
    expect(crossedDepletion(-1, -2), isFalse);
    expect(crossedDepletion(-1, 10), isFalse);
    expect(crossedDepletion(0, 10), isFalse);
  });

  group('LotStock', () {
    test('remaining is rounded and may be negative', () async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final lot = await fx.readLot(await fx.lot(await fx.coffee(), weight: 20));
      expect(LotStock(lot: lot, usedGrams: 0).remainingGrams, 20);
      expect(LotStock(lot: lot, usedGrams: 0.1 + 0.2).remainingGrams, 19.7);
      expect(LotStock(lot: lot, usedGrams: 25.5).remainingGrams, -5.5);
    });

    test('threshold override vs default', () async {
      final db = createTestDb();
      final fx = Fixtures(db);
      final c = await fx.coffee();
      final own = await fx.readLot(await fx.lot(c, weight: 100, threshold: 10));
      final dflt = await fx.readLot(await fx.lot(c, weight: 100));
      final none = await fx.readLot(await fx.lot(c, weight: 100, threshold: 0));
      expect(LotStock(lot: own, usedGrams: 0).thresholdWith(50), 10);
      expect(LotStock(lot: dflt, usedGrams: 0).thresholdWith(50), 50);
      // 30 left: lot override 10 -> ok; default 50 -> low; 0 -> ok.
      expect(LotStock(lot: own, usedGrams: 70).statusWith(50), StockStatus.ok);
      expect(
        LotStock(lot: dflt, usedGrams: 70).statusWith(50),
        StockStatus.low,
      );
      expect(LotStock(lot: none, usedGrams: 70).statusWith(50), StockStatus.ok);
      expect(
        LotStock(lot: none, usedGrams: 100).statusWith(50),
        StockStatus.finished,
      );
      expect(
        LotStock(lot: none, usedGrams: 101).statusWith(50),
        StockStatus.overdrawn,
      );
    });
  });

  group('price per kg', () {
    test('pricePerKg rounds to cents and needs price and weight', () {
      expect(pricePerKg(12.5, 250), 50);
      expect(pricePerKg(11.99, 340), 35.26);
      expect(pricePerKg(null, 250), isNull);
      expect(pricePerKg(10, null), isNull);
      expect(pricePerKg(10, 0), isNull);
    });

    test('priceFromPerKg is the inverse, rounded to cents', () {
      expect(priceFromPerKg(50, 250), 12.5);
      expect(priceFromPerKg(35.26, 340), 11.99);
      expect(priceFromPerKg(null, 250), isNull);
      expect(priceFromPerKg(50, null), isNull);
      expect(priceFromPerKg(50, 0), isNull);
    });
  });
}
