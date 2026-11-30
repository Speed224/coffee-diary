import 'package:coffee_diary/core/export/csv.dart';
import 'package:flutter_test/flutter_test.dart';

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
  });

  group('csvText (formula safety, text cells only)', () {
    test('prefixes = + - @ tab and CR', () {
      for (final c in ['=1+1', '+1', '-1', '@sum', '\tx', '\rx']) {
        expect(csvText(c), "'$c");
      }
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
  });
}
