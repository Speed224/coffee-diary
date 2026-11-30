import 'package:coffee_diary/core/utils/dates.dart';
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

    test('rejects blank, grouping and garbage', () {
      expect(parseDecimal(''), isNull);
      expect(parseDecimal('   '), isNull);
      expect(parseDecimal('x'), isNull);
      expect(parseDecimal('1.2,3'), isNull);
      expect(parseDecimal('1,2,3'), isNull);
      expect(parseDecimal('12 5'), isNull);
    });
  });

  group('calendarDateUtc', () {
    test('keeps the calendar day, whatever the offset', () {
      // Local-time DateTimes only carry y/m/d; late/early hours must not shift.
      expect(
        calendarDateUtc(DateTime(2026, 3, 1, 23, 59)),
        DateTime.utc(2026, 3, 1),
      );
      expect(calendarDateUtc(DateTime(2026, 3, 1)), DateTime.utc(2026, 3, 1));
      expect(calendarDateUtc(DateTime(2026, 12, 31, 23, 30)).isUtc, isTrue);
    });
  });

  group('daysSince', () {
    final now = DateTime(2026, 3, 10, 8);
    test('counts whole calendar days', () {
      expect(daysSince(DateTime.utc(2026, 3, 10), now: now), 0);
      expect(daysSince(DateTime.utc(2026, 3, 9), now: now), 1);
      expect(daysSince(DateTime.utc(2026, 2, 28), now: now), 10);
    });
  });
}
