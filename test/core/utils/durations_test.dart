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
}
