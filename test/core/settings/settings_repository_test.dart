import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_providers.dart';
import 'package:coffee_diary/core/settings/settings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

void main() {
  test('save then load is equal; second save overwrites', () async {
    final db = createTestDb();
    final repo = SettingsRepository(db);
    const s = AppSettings(
      themeMode: ThemeMode.light,
      locale: Locale('it'),
      handedness: Handedness.centerRight,
      lowStockDefaultGrams: 25,
      timerSound: false,
    );
    await repo.save(s);
    expect(await repo.load(), s);
    final s2 = s.copyWith(locale: null, ratingReminderMinutes: 0);
    await repo.save(s2);
    expect(await repo.load(), s2);
    expect(
      await db.select(db.settingsTable).get(),
      hasLength(s.toJson().length),
    );
  });

  test('an old "center" row loads as center-left', () async {
    final db = createTestDb();
    await db
        .into(db.settingsTable)
        .insert(
          SettingsTableCompanion.insert(key: 'handedness', value: '"center"'),
        );
    expect(
      (await SettingsRepository(db).load()).handedness,
      Handedness.centerLeft,
    );
  });

  group('settingsProvider', () {
    ProviderContainer container(AppDatabase db, [AppSettings? s]) {
      final c = ProviderContainer(
        overrides: testOverrides(db, s ?? const AppSettings()),
      );
      addTearDown(c.dispose);
      return c;
    }

    test('change updates state and persists to DB', () async {
      final db = createTestDb();
      final c = container(db);
      await c
          .read(settingsProvider.notifier)
          .change((s) => s.copyWith(handedness: Handedness.centerRight));
      expect(c.read(settingsProvider).handedness, Handedness.centerRight);
      expect(c.read(handednessProvider), Handedness.centerRight);
      expect(
        (await SettingsRepository(db).load()).handedness,
        Handedness.centerRight,
      );
    });
  });
}
