import 'package:coffee_diary/core/stock/stock_math.dart';
import 'package:flutter_test/flutter_test.dart';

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
  });
}
