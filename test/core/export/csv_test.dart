import 'package:coffee_diary/core/export/csv.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('encodeCsvRow', () {
    test('plain cells, CRLF at the end, null is empty', () {
      expect(encodeCsvRow(['a', null, 'c']), 'a,,c\r\n');
      expect(encodeCsvRow([]), '\r\n');
    });
  });

  group('csvText (formula safety, text cells only)', () {
    test('prefixes = + - @ tab and CR', () {
      for (final c in ['=1+1', '+1', '-1', '@sum', '\tx', '\rx']) {
        expect(csvText(c), "'$c");
      }
    });
  });
}
