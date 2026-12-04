import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/stock/stock_math.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LotStock with removals (ADR-0054)', () {
    Lot lot(int weight) => Lot(
      id: 'l',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
      coffeeId: 'c',
      weightGrams: weight,
      archived: false,
    );

    test('remaining is weight minus brews and removals', () {
      final stock = LotStock(
        lot: lot(250),
        usedGrams: 36,
        withdrawnGrams: 18.5,
      );
      expect(stock.takenGrams, 54.5);
      expect(stock.remainingGrams, 195.5);
      expect(LotStock(lot: lot(250), usedGrams: 36).remainingGrams, 214);
    });

    test('0.1 + 0.2 is rounded to 0.1 g; negative is allowed', () {
      expect(
        LotStock(
          lot: lot(1),
          usedGrams: 0.1,
          withdrawnGrams: 0.2,
        ).remainingGrams,
        0.7,
      );
      expect(
        LotStock(
          lot: lot(10),
          usedGrams: 4,
          withdrawnGrams: 6.5,
        ).remainingGrams,
        -0.5,
      );
    });
  });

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

  group('price per kg', () {
    test('pricePerKg rounds to cents and needs price and weight', () {
      expect(pricePerKg(12.5, 250), 50);
      expect(pricePerKg(11.99, 340), 35.26);
      expect(pricePerKg(null, 250), isNull);
      expect(pricePerKg(10, null), isNull);
      expect(pricePerKg(10, 0), isNull);
    });

    test('brewCost is dose × price per kg / 1000, unrounded (R9)', () {
      // 18 g from a 250 g bag at 12.5 (50 per kg): 0.9.
      expect(brewCost(18, 12.5, 250), closeTo(0.9, 1e-12));
      // 340 g at 11.99: per kg 35.2647..., not the cents-rounded 35.26.
      expect(brewCost(15, 11.99, 340), closeTo(15 * 11.99 / 340, 1e-12));
      expect(brewCost(15, null, 250), isNull);
      expect(brewCost(15, 10, null), isNull);
      expect(brewCost(15, 10, 0), isNull);
    });
  });
}
