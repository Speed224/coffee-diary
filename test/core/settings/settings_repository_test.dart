import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/db/database_provider.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_providers.dart';
import 'package:coffee_diary/core/settings/settings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';

void main() {
  test('empty DB loads defaults', () async {
    final repo = SettingsRepository(createTestDb());
    expect(await repo.load(), const AppSettings());
  });

  test('save then load is equal; second save overwrites', () async {
    final db = createTestDb();
    final repo = SettingsRepository(db);
    const s = AppSettings(
      themeMode: ThemeMode.light,
      locale: Locale('it'),
      handedness: Handedness.center,
      lowStockDefaultGrams: 25,
      timerSound: false,
    );
    await repo.save(s);
    expect(await repo.load(), s);
    final s2 = s.copyWith(locale: null, ratingReminderMinutes: 0);
    await repo.save(s2);
    expect(await repo.load(), s2);
    expect(await db.select(db.settingsTable).get(), hasLength(8));
  });

  test('corrupt JSON row falls back to its default only', () async {
    final db = createTestDb();
    final repo = SettingsRepository(db);
    await repo.save(
      const AppSettings(handedness: Handedness.left, lowStockDefaultGrams: 100),
    );
    await db
        .into(db.settingsTable)
        .insertOnConflictUpdate(
          SettingsTableCompanion.insert(
            key: 'lowStockDefaultGrams',
            value: '{oops',
          ),
        );
    final loaded = await repo.load();
    expect(loaded.lowStockDefaultGrams, 50);
    expect(loaded.handedness, Handedness.left);
  });

  test('row with valid JSON of wrong type falls back', () async {
    final db = createTestDb();
    await db
        .into(db.settingsTable)
        .insert(SettingsTableCompanion.insert(key: 'handedness', value: '42'));
    expect((await SettingsRepository(db).load()).handedness, Handedness.right);
  });

  group('settingsProvider', () {
    ProviderContainer container(AppDatabase db, [AppSettings? s]) {
      final c = ProviderContainer(
        overrides: testOverrides(db, s ?? const AppSettings()),
      );
      addTearDown(c.dispose);
      return c;
    }

    test('starts from initial settings', () {
      final c = container(
        createTestDb(),
        const AppSettings(handedness: Handedness.left),
      );
      expect(c.read(settingsProvider).handedness, Handedness.left);
      expect(c.read(handednessProvider), Handedness.left);
    });

    test('change updates state and persists to DB', () async {
      final db = createTestDb();
      final c = container(db);
      await c
          .read(settingsProvider.notifier)
          .change((s) => s.copyWith(handedness: Handedness.center));
      expect(c.read(settingsProvider).handedness, Handedness.center);
      expect(c.read(handednessProvider), Handedness.center);
      expect(
        (await SettingsRepository(db).load()).handedness,
        Handedness.center,
      );
    });

    test('overlapping changes both persist in state and DB', () async {
      final db = createTestDb();
      final c = container(db);
      final notifier = c.read(settingsProvider.notifier);
      final first = notifier.change(
        (s) => s.copyWith(handedness: Handedness.left),
      );
      final second = notifier.change(
        (s) => s.copyWith(themeMode: ThemeMode.dark),
      );
      await Future.wait([first, second]);
      for (final s in [
        c.read(settingsProvider),
        await SettingsRepository(db).load(),
      ]) {
        expect(s.handedness, Handedness.left);
        expect(s.themeMode, ThemeMode.dark);
      }
    });

    test('stored unsupported locale normalizes to null', () async {
      final db = createTestDb();
      await db
          .into(db.settingsTable)
          .insert(SettingsTableCompanion.insert(key: 'locale', value: '"fr"'));
      final loaded = await SettingsRepository(db).load();
      final c = container(db, loaded);
      expect(c.read(settingsProvider).locale, isNull);
    });

    test('unoverridden initialSettingsProvider throws', () {
      final c = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(createTestDb())],
      );
      addTearDown(c.dispose);
      expect(() => c.read(initialSettingsProvider), throwsA(anything));
    });
  });
}
