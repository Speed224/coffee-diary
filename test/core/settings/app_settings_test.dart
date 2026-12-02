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
      timerHaptics: false,
      timerSound: false,
      timerKeepAwake: false,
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
}
