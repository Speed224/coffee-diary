import 'package:coffee_diary/core/utils/dates.dart';
import 'package:coffee_diary/core/utils/ids.dart';
import 'package:coffee_diary/core/utils/numbers.dart';
import 'package:coffee_diary/core/utils/text.dart';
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

    test('1000 ids are unique', () {
      expect({for (var i = 0; i < 1000; i++) newId()}, hasLength(1000));
    });
  });

  group('parseDecimal', () {
    test('overflowing or non-finite text is null', () {
      expect(parseDecimal('9' * 400), isNull);
      expect(parseDecimal('${'9' * 400},5'), isNull);
      expect(parseDecimal('Infinity'), isNull);
      expect(parseDecimal('NaN'), isNull);
    });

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

    test('UTC+14 and UTC-12 wall-clock dates are not shifted', () {
      // Wall clock 2026-03-01 00:30 in UTC+14 is 2026-02-28 10:30Z; the
      // calendar date of the wall clock is still 1 March.
      final wall14 = DateTime(2026, 3, 1, 0, 30);
      final wallMinus12 = DateTime(2026, 3, 1, 23, 30);
      expect(calendarDateUtc(wall14), DateTime.utc(2026, 3, 1));
      expect(calendarDateUtc(wallMinus12), DateTime.utc(2026, 3, 1));
    });
  });

  group('daysSince', () {
    final now = DateTime(2026, 3, 10, 8);
    test('counts whole calendar days', () {
      expect(daysSince(DateTime.utc(2026, 3, 10), now: now), 0);
      expect(daysSince(DateTime.utc(2026, 3, 9), now: now), 1);
      expect(daysSince(DateTime.utc(2026, 2, 28), now: now), 10);
    });

    test('late evening still counts the same day', () {
      expect(
        daysSince(
          DateTime.utc(2026, 3, 10),
          now: DateTime(2026, 3, 10, 23, 59),
        ),
        0,
      );
    });

    test('future dates clamp to 0', () {
      expect(daysSince(DateTime.utc(2026, 4), now: now), 0);
    });
  });

  test('blankToNull trims and nulls blanks', () {
    expect(blankToNull(null), isNull);
    expect(blankToNull('  '), isNull);
    expect(blankToNull(''), isNull);
    expect(blankToNull('  a b '), 'a b');
  });
}
