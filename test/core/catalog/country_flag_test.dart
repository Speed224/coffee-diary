import 'package:coffee_diary/core/catalog/country_flag.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('countryFlag maps two ASCII letters, else null', () {
    const table = <String?, String?>{
      'IT': '\u{1F1EE}\u{1F1F9}',
      'it': '\u{1F1EE}\u{1F1F9}',
      'ET': '\u{1F1EA}\u{1F1F9}',
      '': null,
      'I': null,
      'ITA': null,
      '1T': null,
      'è!': null,
      null: null,
    };
    table.forEach(
      (input, flag) => expect(countryFlag(input), flag, reason: '$input'),
    );
  });
}
