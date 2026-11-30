import 'package:coffee_diary/core/export/csv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

void main() {
  group('encodeCsvRow', () {
    test('plain cells, CRLF at the end, null is empty', () {
      expect(encodeCsvRow(['a', null, 'c']), 'a,,c\r\n');
      expect(encodeCsvRow([]), '\r\n');
    });

    test('quotes commas, quotes, CR, LF and edge spaces', () {
      expect(encodeCsvRow(['a,b']), '"a,b"\r\n');
      expect(encodeCsvRow(['say "hi"']), '"say ""hi"""\r\n');
      expect(encodeCsvRow(['two\nlines']), '"two\nlines"\r\n');
      expect(encodeCsvRow(['cr\rx']), '"cr\rx"\r\n');
      expect(encodeCsvRow([' lead']), '" lead"\r\n');
      expect(encodeCsvRow(['trail ']), '"trail "\r\n');
      expect(encodeCsvRow(['in ner']), 'in ner\r\n');
    });

    test('the BOM is one character U+FEFF', () {
      expect(csvBom.codeUnits, [0xFEFF]);
    });
  });

  group('csvText (formula safety, text cells only)', () {
    test('prefixes = + - @ tab and CR', () {
      for (final c in ['=1+1', '+1', '-1', '@sum', '\tx', '\rx']) {
        expect(csvText(c), "'$c");
      }
    });

    test('leaves normal text, empty and null alone', () {
      expect(csvText('Kenya'), 'Kenya');
      expect(csvText("it's"), "it's");
      expect(csvText(''), '');
      expect(csvText(null), isNull);
      expect(csvText('2026-03-01 09:00'), '2026-03-01 09:00');
    });

    test('a negative number formatted by csvNumber is not prefixed', () {
      expect(csvNumber(-5), '-5');
    });
  });

  group('csvNumber', () {
    test('drops trailing zeros and rounds to the decimals', () {
      expect(csvNumber(18.0), '18');
      expect(csvNumber(18.5), '18.5');
      expect(csvNumber(16.666), '16.7');
      expect(csvNumber(0.1), '0.1');
      expect(csvNumber(100), '100');
      expect(csvNumber(10.04), '10');
      expect(csvNumber(2.25, decimals: 2), '2.25');
      expect(csvNumber(93, decimals: 0), '93');
    });

    test('no exponent, no negative zero, empty for null/non-finite', () {
      expect(csvNumber(1e-7), '0');
      expect(csvNumber(-1e-7), '0');
      expect(csvNumber(1e22), '10000000000000000000000');
      expect(csvNumber(123456789012), '123456789012');
      expect(csvNumber(null), '');
      expect(csvNumber(double.nan), '');
      expect(csvNumber(double.infinity), '');
    });

    test('the separator is a dot whatever the default locale', () {
      final saved = Intl.defaultLocale;
      addTearDown(() => Intl.defaultLocale = saved);
      Intl.defaultLocale = 'it_IT';
      expect(csvNumber(16.666), '16.7');
      expect(csvNumber(1234.5), '1234.5');
    });
  });

  group('dates', () {
    test('csvDateTime is local time, minutes precision', () {
      final utc = DateTime.utc(2026, 3, 1, 8, 5, 59);
      final local = utc.toLocal();
      String two(int n) => n.toString().padLeft(2, '0');
      expect(
        csvDateTime(utc),
        '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}',
      );
    });

    test('csvDate keeps the calendar day of a date-only value', () {
      expect(csvDate(DateTime.utc(2026, 2, 5)), '2026-02-05');
      expect(csvDate(DateTime.utc(2026, 12, 31)), '2026-12-31');
    });
  });
}
