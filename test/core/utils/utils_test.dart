import 'package:coffee_diary/core/utils/ids.dart';
import 'package:coffee_diary/core/utils/numbers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('newId', () {
    test('is a lower-case UUID v4', () {
      final re = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      for (var i = 0; i < 50; i++) {
        expect(newId(), matches(re));
      }
    });
  });

  group('parseDecimal', () {
    test('accepts comma and dot', () {
      expect(parseDecimal('12,5'), 12.5);
      expect(parseDecimal('12.5'), 12.5);
      expect(parseDecimal(' 7 '), 7);
      expect(parseDecimal('.5'), 0.5);
      expect(parseDecimal('0'), 0);
    });
  });

  test('formatFieldDecimal: one decimal in the locale, empty for null', () {
    expect(formatFieldDecimal('it', 40.5), '40,5');
    expect(formatFieldDecimal('en', 1240.5), '1240.5');
    expect(formatFieldDecimal('en', 18), '18');
    expect(formatFieldDecimal('en', null), '');
  });
}
