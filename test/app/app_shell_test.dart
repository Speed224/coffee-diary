import 'package:coffee_diary/app/app.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_providers.dart';
import 'package:coffee_diary/core/settings/settings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_db.dart';

class _FailingRepository extends SettingsRepository {
  _FailingRepository(super.db);

  @override
  Future<void> save(AppSettings settings) async => throw Exception('disk full');
}

const _it = AppSettings(locale: Locale('it'));

Future<void> _tapNav(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}

Future<void> _choose<T>(
  WidgetTester tester, {
  required String tile,
  required String option,
}) async {
  await tester.tap(find.widgetWithText(ListTile, tile));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(RadioListTile<T>, option));
  await tester.pumpAndSettle();
}

Brightness _brightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold).first)).brightness;

Locale _appLocale(WidgetTester tester) =>
    Localizations.localeOf(tester.element(find.byType(Scaffold).first));

void main() {
  group('bottom navigation', () {
    testWidgets('switches between Diary, Stock and Settings', (tester) async {
      await pumpCoffeeDiary(tester);
      expect(find.text('No brews yet'), findsOneWidget);

      await _tapNav(tester, 'Stock');
      expect(find.text('No coffees yet'), findsOneWidget);

      await _tapNav(tester, 'Settings');
      expect(find.text('Theme'), findsOneWidget);
      expect(find.text('Handedness'), findsOneWidget);

      await _tapNav(tester, 'Diary');
      expect(find.text('No brews yet'), findsOneWidget);
    });

    testWidgets('left-handed: Diary first; handedness reorders live', (
      tester,
    ) async {
      await pumpCoffeeDiary(
        tester,
        settings: const AppSettings(handedness: Handedness.left),
      );
      double left(String label) => tester
          .getTopLeft(
            find.descendant(
              of: find.byType(NavigationBar),
              matching: find.text(label),
            ),
          )
          .dx;
      expect(left('Diary'), lessThan(left('Stock')));
      await _tapNav(tester, 'Settings');
      await _choose<Handedness>(tester, tile: 'Handedness', option: 'Right');
      expect(left('Settings'), lessThan(left('Diary')));
      expect(find.text('Handedness'), findsOneWidget, reason: 'tab kept');
    });
  });

  group('primary action FAB', () {
    testWidgets(
      'is New brew on Diary, Add coffee on Stock, hidden on Settings',
      (tester) async {
        await pumpCoffeeDiary(tester);
        expect(find.text('New brew'), findsOneWidget);
        await _tapNav(tester, 'Stock');
        expect(find.text('Add coffee'), findsOneWidget);
        expect(find.text('New brew'), findsNothing);
        await _tapNav(tester, 'Settings');
        expect(find.byType(FloatingActionButton), findsNothing);
        await _tapNav(tester, 'Diary');
        expect(find.text('New brew'), findsOneWidget);
      },
    );
  });

  group('settings screen', () {
    testWidgets('theme mode updates the app and persists', (tester) async {
      final db = await pumpCoffeeDiary(tester);
      await _tapNav(tester, 'Settings');
      expect(_brightness(tester), Brightness.light);

      await _choose<ThemeMode>(tester, tile: 'Theme', option: 'Dark');
      expect(_brightness(tester), Brightness.dark);
      expect(find.text('Dark'), findsOneWidget); // new subtitle

      final saved = await SettingsRepository(db).load();
      expect(saved.themeMode, ThemeMode.dark);
    });

    testWidgets('handedness moves the FAB live and persists', (tester) async {
      final db = await pumpCoffeeDiary(tester);
      await _tapNav(tester, 'Diary');
      final before = tester.getCenter(find.byType(FloatingActionButton)).dx;

      await _tapNav(tester, 'Settings');
      await _choose<Handedness>(tester, tile: 'Handedness', option: 'Left');
      await _tapNav(tester, 'Diary');
      final after = tester.getCenter(find.byType(FloatingActionButton)).dx;

      expect(after, lessThan(before));
      expect((await SettingsRepository(db).load()).handedness, Handedness.left);
    });

    testWidgets('language switches visible strings to Italian and persists', (
      tester,
    ) async {
      final db = await pumpCoffeeDiary(tester);
      await _tapNav(tester, 'Settings');
      await _choose<Locale?>(tester, tile: 'Language', option: 'Italiano');

      expect(_appLocale(tester), const Locale('it'));
      expect(find.text('Impostazioni'), findsWidgets);
      expect(find.text('Settings'), findsNothing);
      await _tapNav(tester, 'Diario');
      expect(find.text('Ancora nessuna estrazione'), findsOneWidget);
      expect(find.text('Nuova estrazione'), findsOneWidget);

      expect((await SettingsRepository(db).load()).locale, const Locale('it'));
    });

    testWidgets('save error shows the error snackbar and keeps the value', (
      tester,
    ) async {
      final db = createTestDb();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...testOverrides(db, const AppSettings()),
            settingsRepositoryProvider.overrideWithValue(
              _FailingRepository(db),
            ),
          ],
          child: const CoffeeDiaryApp(),
        ),
      );
      await tester.pumpAndSettle();
      await _tapNav(tester, 'Settings');
      await _choose<Handedness>(tester, tile: 'Handedness', option: 'Left');
      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.text("Couldn't save the setting. Try again."),
        findsOneWidget,
      );
      expect(find.text('Left'), findsOneWidget);
    });
  });

  group('empty states', () {
    testWidgets('English', (tester) async {
      await pumpCoffeeDiary(tester);
      expect(find.text('No brews yet'), findsOneWidget);
      expect(find.text('Your first cup will show up here.'), findsOneWidget);
      await _tapNav(tester, 'Stock');
      expect(find.text('No coffees yet'), findsOneWidget);
      expect(
        find.text('Add a coffee and its first bag to see what is left.'),
        findsOneWidget,
      );
    });

    testWidgets('Italian', (tester) async {
      await pumpCoffeeDiary(tester, settings: _it);
      expect(find.text('Ancora nessuna estrazione'), findsOneWidget);
      expect(find.text('La tua prima tazza comparirà qui.'), findsOneWidget);
      await _tapNav(tester, 'Scorte');
      expect(find.text('Ancora nessun caffè'), findsOneWidget);
      expect(find.textContaining('Aggiungi un caffè'), findsWidgets);
    });
  });

  group('dark theme', () {
    testWidgets('renders every tab without exceptions (Italian)', (
      tester,
    ) async {
      await pumpCoffeeDiary(
        tester,
        settings: const AppSettings(
          themeMode: ThemeMode.dark,
          locale: Locale('it'),
        ),
      );
      expect(_brightness(tester), Brightness.dark);
      for (final t in ['Scorte', 'Impostazioni', 'Diario']) {
        await _tapNav(tester, t);
      }
      expect(tester.takeException(), isNull);
    });
  });
}
