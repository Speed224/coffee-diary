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
}
