import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const defaults = AppSettings();

  test('defaults', () {
    expect(defaults.themeMode, ThemeMode.system);
    expect(defaults.locale, isNull);
    expect(defaults.handedness, Handedness.right);
    expect(defaults.lowStockDefaultGrams, 50);
    expect(defaults.ratingReminderMinutes, 15);
    expect(defaults.timerHaptics, isTrue);
    expect(defaults.timerSound, isTrue);
    expect(defaults.timerKeepAwake, isTrue);
    expect(defaults.autoArchiveFinishedLots, isFalse);
  });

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

  test('toJson is flat with expected keys and values', () {
    final j = const AppSettings(locale: Locale('it')).toJson();
    expect(j['themeMode'], 'system');
    expect(j['locale'], 'it');
    expect(j['handedness'], 'right');
    expect(j.keys, hasLength(9));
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

  test('out-of-range ints fall back, bounds accepted', () {
    expect(
      AppSettings.fromJson({
        'lowStockDefaultGrams': -1,
        'ratingReminderMinutes': 241,
      }),
      defaults,
    );
    expect(AppSettings.fromJson({'lowStockDefaultGrams': 5001}), defaults);
    final edge = AppSettings.fromJson({
      'lowStockDefaultGrams': 5000,
      'ratingReminderMinutes': 240,
    });
    expect(edge.lowStockDefaultGrams, 5000);
    expect(edge.ratingReminderMinutes, 240);
    expect(
      AppSettings.fromJson({
        'lowStockDefaultGrams': 0,
        'ratingReminderMinutes': 0,
      }).lowStockDefaultGrams,
      0,
    );
  });

  test('copyWith keeps unspecified fields; locale: null resets to system', () {
    const s = AppSettings(locale: Locale('it'));
    expect(
      s.copyWith(handedness: Handedness.center).locale,
      const Locale('it'),
    );
    expect(
      s.copyWith(handedness: Handedness.center).handedness,
      Handedness.center,
    );
    expect(s.copyWith(locale: null).locale, isNull);
    expect(s.copyWith(locale: const Locale('en')).locale, const Locale('en'));
  });

  test('presets contain the defaults', () {
    expect(lowStockGramsPresets, contains(defaults.lowStockDefaultGrams));
    expect(reminderMinutesPresets, contains(defaults.ratingReminderMinutes));
    expect(reminderMinutesPresets, contains(0));
  });

  test('autoArchiveFinishedLots is read from its JSON key', () {
    expect(
      AppSettings.fromJson({'autoArchiveFinishedLots': true})
          .autoArchiveFinishedLots,
      isTrue,
    );
    expect(
      const AppSettings(autoArchiveFinishedLots: true)
          .toJson()['autoArchiveFinishedLots'],
      true,
    );
    expect(defaults.copyWith(autoArchiveFinishedLots: true), isNot(defaults));
  });
}
