import 'package:coffee_diary/core/utils/durations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('format', () {
    expect(formatBrewDuration(Duration.zero), '0:00');
    expect(formatBrewDuration(const Duration(milliseconds: 59999)), '0:59');
    expect(
      formatBrewDuration(const Duration(minutes: 59, seconds: 59)),
      '59:59',
    );
    expect(formatBrewDuration(const Duration(hours: 1)), '1:00:00');
    expect(
      formatBrewDuration(const Duration(hours: 12, minutes: 5, seconds: 3)),
      '12:05:03',
    );
  });

  test('parse', () {
    expect(parseBrewDuration('45'), const Duration(seconds: 45));
    expect(parseBrewDuration('2:05'), const Duration(minutes: 2, seconds: 5));
    expect(
      parseBrewDuration('1:02:03'),
      const Duration(hours: 1, minutes: 2, seconds: 3),
    );
    expect(parseBrewDuration(' 0:30 '), const Duration(seconds: 30));
    expect(parseBrewDuration('90:00'), const Duration(minutes: 90));
  });

  test('parse rejects invalid input', () {
    for (final bad in [
      '1:75',
      '1:60:00',
      '1:00:60',
      'abc',
      '-5',
      '',
      '1:',
      ':30',
      '1.5',
      '1:2:3:4',
    ]) {
      expect(parseBrewDuration(bad), isNull, reason: bad);
    }
  });

  test('format and parse round-trip', () {
    for (final s in [0, 59, 60, 3599, 3600, 86399]) {
      final d = Duration(seconds: s);
      expect(parseBrewDuration(formatBrewDuration(d)), d);
    }
  });

  test('format edge cases', () {
    expect(formatBrewDuration(const Duration(seconds: -5)), '0:00');
    expect(formatBrewDuration(const Duration(milliseconds: 999)), '0:00');
    expect(formatBrewDuration(const Duration(milliseconds: 1000)), '0:01');
    expect(formatBrewDuration(const Duration(seconds: 60)), '1:00');
    expect(formatBrewDuration(const Duration(minutes: 100)), '1:40:00');
    expect(formatBrewDuration(const Duration(hours: 48)), '48:00:00');
    expect(formatBrewDuration(const Duration(hours: 1, seconds: 1)), '1:00:01');
  });

  test('parse accepts loose but valid forms', () {
    expect(parseBrewDuration('0'), Duration.zero);
    expect(parseBrewDuration('007'), const Duration(seconds: 7));
    expect(parseBrewDuration('120'), const Duration(seconds: 120));
    expect(parseBrewDuration('1:5'), const Duration(minutes: 1, seconds: 5));
    expect(parseBrewDuration('0:00'), Duration.zero);
    expect(parseBrewDuration('60:00'), const Duration(hours: 1));
    expect(
      parseBrewDuration('59:59'),
      const Duration(minutes: 59, seconds: 59),
    );
    expect(parseBrewDuration('999:00'), const Duration(minutes: 999));
    expect(parseBrewDuration('48:00:00'), const Duration(hours: 48));
    expect(
      parseBrewDuration('01:02:03'),
      const Duration(hours: 1, minutes: 2, seconds: 3),
    );
    expect(parseBrewDuration('\n45\n'), const Duration(seconds: 45));
  });

  test('parse rejects more invalid input', () {
    for (final bad in [
      '0:60',
      '1:60',
      '1000:00',
      '+5',
      '--5',
      ' ',
      '1,5',
      '1:2:',
      '::',
      '1::2',
      '1 :30',
      '4 5',
      '1234567890',
      '1e3',
      '\u0663\u0660',
    ]) {
      expect(parseBrewDuration(bad), isNull, reason: bad);
    }
  });

  test('a parsed value above 48 h is returned as is (range is elsewhere)', () {
    expect(parseBrewDuration('49:00:00'), const Duration(hours: 49));
    expect(parseBrewDuration('172800'), const Duration(hours: 48));
  });
}
