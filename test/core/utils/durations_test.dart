import 'package:coffee_diary/core/utils/durations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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

  test('digits only read like a stopwatch entry, as the field shows them', () {
    final cases = {
      '3': const Duration(seconds: 3),
      '90': const Duration(seconds: 90),
      '316': const Duration(minutes: 3, seconds: 16),
      '1205': const Duration(minutes: 12, seconds: 5),
      '0030': const Duration(seconds: 30),
      '10000': const Duration(hours: 1),
      '480000': const Duration(hours: 48),
    };
    for (final e in cases.entries) {
      expect(parseBrewDuration(e.key), e.value, reason: e.key);
      expect(
        parseBrewDuration(formatDurationDigits(e.key)),
        e.value,
        reason: 'formatted ${e.key}',
      );
    }
    expect(formatDurationDigits('10000'), '1:00:00');
    expect(formatDurationDigits('0030'), '0:30');
    expect(parseBrewDuration('175'), isNull, reason: '1:75');
    expect(parseBrewDuration('1234567'), isNull, reason: 'seven digits');
  });
}
