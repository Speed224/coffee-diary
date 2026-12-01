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
}
