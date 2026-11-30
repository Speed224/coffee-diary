import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const defaults = AppSettings();

  test('toJson -> fromJson round-trip', () {
    const s = AppSettings(
      themeMode: ThemeMode.dark,
      locale: Locale('it'),
      handedness: Handedness.left,
      lowStockDefaultGrams: 200,
      ratingReminderMinutes: 0,
      timerHaptics: false,
      timerSound: false,
      timerKeepAwake: false,
      autoArchiveFinishedLots: true,
    );
    expect(AppSettings.fromJson(s.toJson()), s);
    expect(AppSettings.fromJson(s.toJson()).hashCode, s.hashCode);
    expect(AppSettings.fromJson(defaults.toJson()), defaults);
  });

  test('missing and unknown keys give defaults', () {
    expect(AppSettings.fromJson({}), defaults);
    expect(AppSettings.fromJson({'bogus': 1}), defaults);
  });

  test('wrong types fall back to defaults', () {
    final s = AppSettings.fromJson({
      'themeMode': 3,
      'locale': 5,
      'handedness': true,
      'lowStockDefaultGrams': '100',
      'ratingReminderMinutes': 1.5,
      'timerHaptics': 'yes',
      'timerSound': 0,
      'timerKeepAwake': null,
      'autoArchiveFinishedLots': 'yes',
    });
    expect(s, defaults);
  });

  test('unknown enum names and bad locales fall back', () {
    expect(
      AppSettings.fromJson({
        'themeMode': 'sepia',
        'handedness': 'both',
        'locale': 'Italiano',
      }),
      defaults,
    );
    expect(AppSettings.fromJson({'locale': ''}).locale, isNull);
  });
}
