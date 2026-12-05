import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/stock_view.dart';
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
      notifications: false,
      timerHaptics: false,
      timerSound: false,
      timerKeepAwake: false,
      guideVoice: true,
      autoArchiveFinishedLots: true,
      stockView: StockView(bagSort: BagSort.pricePerKg, bagDescending: true),
    );
    expect(AppSettings.fromJson(s.toJson()), s);
    expect(AppSettings.fromJson(s.toJson()).hashCode, s.hashCode);
    expect(AppSettings.fromJson(defaults.toJson()), defaults);
  });

  test('missing and unknown keys give defaults', () {
    expect(AppSettings.fromJson({}), defaults);
    expect(AppSettings.fromJson({'bogus': 1}), defaults);
    // A backup from before the bag sort keeps the bags in use order.
    final old = defaults.toJson()
      ..remove('stockBagSort')
      ..remove('stockBagDescending');
    expect(AppSettings.fromJson(old).stockView.bagSort, BagSort.roastDate);
    expect(AppSettings.fromJson(old).stockView.bagDescending, isFalse);
  });

  test('guideVoice: off by default, from old backups and wrong types', () {
    expect(defaults.guideVoice, isFalse);
    final old = defaults.toJson()..remove('guideVoice');
    expect(AppSettings.fromJson(old).guideVoice, isFalse);
    expect(AppSettings.fromJson({'guideVoice': 'yes'}).guideVoice, isFalse);
    expect(AppSettings.fromJson({'guideVoice': true}).guideVoice, isTrue);
  });

  test('notifications: on by default and for backups without the key', () {
    expect(defaults.notifications, isTrue);
    final old = defaults.toJson()..remove('notifications');
    expect(AppSettings.fromJson(old).notifications, isTrue);
    expect(AppSettings.fromJson({'notifications': 'no'}).notifications, isTrue);
    const off = AppSettings(notifications: false, ratingReminderMinutes: 30);
    expect(off.activeReminderMinutes, 0);
    expect(off.copyWith(notifications: true).activeReminderMinutes, 30);
  });

  test('handedness: old "center" reads as centerLeft, new names written', () {
    expect(
      AppSettings.fromJson({'handedness': 'center'}).handedness,
      Handedness.centerLeft,
    );
    for (final h in Handedness.values) {
      final json = AppSettings(handedness: h).toJson();
      expect(json['handedness'], h.name);
      expect(AppSettings.fromJson(json).handedness, h);
    }
  });

  test('normalize: delay above 60 clamps, old 0 means notifications off', () {
    expect(
      normalizeSettings(const AppSettings(ratingReminderMinutes: 120))
          .ratingReminderMinutes,
      60,
    );
    final old = normalizeSettings(
      AppSettings.fromJson({'ratingReminderMinutes': 0}),
    );
    expect(old.notifications, isFalse);
    expect(old.ratingReminderMinutes, 15);
    final kept = normalizeSettings(const AppSettings(ratingReminderMinutes: 1));
    expect(kept.notifications, isTrue);
    expect(kept.ratingReminderMinutes, 1);
  });
}
