import 'package:coffee_diary/app/app.dart';
import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/settings/settings_providers.dart';
import 'package:coffee_diary/core/settings/settings_repository.dart';
import 'package:coffee_diary/core/ui/handed.dart';
import 'package:coffee_diary/core/ui/search_field.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fixtures.dart';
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
    // The test font is ~1 em per glyph, far wider than Roboto: 480 dp here
    // leaves the margin a real 360 dp phone gets (probed with Roboto).
    testWidgets('center-right: destinations packed in the middle, evenly, '
        'right order', (tester) async {
      tester.view
        ..physicalSize = const Size(480, 780)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpCoffeeDiary(
        tester,
        settings: const AppSettings(handedness: Handedness.centerRight),
      );
      final rects = [
        for (final e in find.byType(NavigationDestination).evaluate())
          tester.getRect(find.byWidget(e.widget)),
      ];
      expect(rects.first.left, greaterThan(Spacing.m), reason: 'left margin');
      expect(480 - rects.last.right, closeTo(rects.first.left, 0.5));
      for (final r in rects) {
        expect(r.width, closeTo(rects.first.width, 0.5));
      }
      for (var i = 1; i < rects.length; i++) {
        expect(rects[i].left, closeTo(rects[i - 1].right, 0.5));
      }
      double x(String label) => tester
          .getCenter(
            find.descendant(
              of: find.byType(NavigationBar),
              matching: find.text(label),
            ),
          )
          .dx;
      expect(x('Settings'), lessThan(x('Diary')), reason: 'right order');
      expect(tester.takeException(), isNull);
    });
  });

  group('primary action FAB', () {
    testWidgets('icon only: New brew on Diary, Add coffee on Stock, none on '
        'Settings', (tester) async {
      await pumpCoffeeDiary(tester);
      expect(find.byTooltip('New brew'), findsOneWidget);
      expect(find.text('New brew'), findsNothing, reason: 'no label');
      await _tapNav(tester, 'Stock');
      expect(find.byTooltip('Add coffee'), findsOneWidget);
      expect(find.byTooltip('New brew'), findsNothing);
      await _tapNav(tester, 'Settings');
      expect(find.byType(FloatingActionButton), findsNothing);
      await _tapNav(tester, 'Diary');
      expect(find.byTooltip('New brew'), findsOneWidget);
    });

    testWidgets('appears and disappears instantly between tabs', (
      tester,
    ) async {
      await pumpCoffeeDiary(tester);
      Future<void> tapOneFrame(String label) async {
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text(label),
          ),
        );
        await tester.pump(); // a single frame: no scale, fade or exit copy
      }

      void fullyShown(String tooltip) {
        expect(find.byTooltip(tooltip), findsOneWidget);
        for (final t in tester.widgetList<ScaleTransition>(
          find.ancestor(
            of: find.byTooltip(tooltip),
            matching: find.byType(ScaleTransition),
          ),
        )) {
          expect(t.scale.value, 1);
        }
      }

      await _tapNav(tester, 'Stats');
      await tapOneFrame('Stock');
      fullyShown('Add coffee');
      expect(find.byTooltip('Add coffee from photo'), findsOneWidget);
      await tapOneFrame('Stats');
      expect(find.byTooltip('Add coffee'), findsNothing);
      await tapOneFrame('Diary');
      fullyShown('New brew');
      await tapOneFrame('Stock');
      fullyShown('Add coffee');
      expect(find.byTooltip('New brew'), findsNothing);
    });

    testWidgets('Stock FABs at 360 dp: left < center-left < center-right < '
        'right; a column at the edges, one row centered', (tester) async {
      tester.view
        ..physicalSize = const Size(360, 780)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final xs = <double>[];
      for (final h in Handedness.values) {
        await pumpCoffeeDiary(tester, settings: AppSettings(handedness: h));
        await _tapNav(tester, 'Stock');
        final add = tester.getRect(find.byTooltip('Add coffee'));
        final photo = tester.getRect(find.byTooltip('Add coffee from photo'));
        if (h.centered) {
          expect(photo.center.dy, closeTo(add.center.dy, 0.5), reason: '$h');
          // The secondary on the primary's inner side.
          expect(
            h.leftSide ? photo.left > add.right : photo.right < add.left,
            isTrue,
            reason: '$h: row order',
          );
        } else {
          expect(photo.bottom, lessThan(add.top), reason: '$h: column');
          expect(
            h.leftSide ? photo.left : photo.right,
            closeTo(h.leftSide ? add.left : add.right, 0.5),
            reason: '$h: on the side edge',
          );
        }
        xs.add(add.center.dx);
        expect(tester.takeException(), isNull);
      }
      for (var i = 1; i < xs.length; i++) {
        expect(
          xs[i],
          greaterThan(xs[i - 1]),
          reason: Handedness.values[i].name,
        );
      }
      expect(xs[1], lessThan(180));
      expect(xs[2], greaterThan(180));
    });
  });

  group('Stock search', () {
    testWidgets('at 360x640: at the bottom above the navigation, under the '
        'FABs, in every handedness; typing lifts it alone', (tester) async {
      tester.view
        ..physicalSize = const Size(360, 640)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final db = createTestDb();
      final fixtures = Fixtures(db);
      await fixtures.lot(await fixtures.coffee(name: 'Yirgacheffe'));
      final search = find.byType(SearchField);
      for (final h in Handedness.values) {
        await pumpCoffeeDiary(
          tester,
          db: db,
          settings: AppSettings(handedness: h),
        );
        await _tapNav(tester, 'Stock');
        final field = tester.getRect(search);
        final nav = tester.getRect(find.byType(NavigationBar));
        expect(field.bottom, lessThanOrEqualTo(nav.top), reason: '$h');
        expect(field.top, greaterThan(320), reason: '$h: thumb zone');
        for (final fab in ['Add coffee', 'Add coffee from photo']) {
          final r = tester.getRect(find.byTooltip(fab));
          expect(r.bottom, lessThanOrEqualTo(field.top), reason: '$h $fab');
        }
        expect(
          tester.getRect(find.text('Yirgacheffe')).bottom,
          lessThanOrEqualTo(field.top),
        );
        expect(tester.takeException(), isNull);
      }

      // Typing: the field rides on the keyboard; navigation and FABs go.
      await tester.showKeyboard(search);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(tester.getRect(search).bottom, lessThanOrEqualTo(640 - 300));
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byTooltip('Add coffee'), findsNothing);
      await tester.enterText(search, 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('No results'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue, reason: 'focus kept');
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byTooltip('Add coffee'), findsOneWidget);
    });
  });

  group('bottom bar insets', () {
    // A gesture-nav phone with a status bar: rc.6 handed the bar the shell's
    // MediaQuery, whose top inset the bar's SafeArea added (an empty band).
    for (final h in Handedness.values) {
      testWidgets('${h.name}: as tall as a plain NavigationBar', (
        tester,
      ) async {
        tester.view
          ..physicalSize = const Size(360, 780)
          ..devicePixelRatio = 1
          ..padding = const FakeViewPadding(top: 40, bottom: 24)
          ..viewPadding = const FakeViewPadding(top: 40, bottom: 24);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              bottomNavigationBar: NavigationBar(
                destinations: [
                  for (final l in ['a', 'b'])
                    NavigationDestination(
                      icon: const Icon(Icons.add),
                      label: l,
                    ),
                ],
              ),
            ),
          ),
        );
        final plain = tester.getRect(find.byType(NavigationBar));
        await pumpCoffeeDiary(tester, settings: AppSettings(handedness: h));
        for (final tab in ['Stats', 'Stock', 'Diary']) {
          await _tapNav(tester, tab);
          expect(tester.getRect(find.byType(NavigationBar)), plain);
        }
      });
    }
  });

  group('record menus', () {
    testWidgets('open above the FABs and close when the tab changes', (
      tester,
    ) async {
      final db = createTestDb();
      final fixtures = Fixtures(db);
      await fixtures.lot(await fixtures.coffee(name: 'Yirgacheffe'));
      await pumpCoffeeDiary(tester, db: db);
      await _tapNav(tester, 'Stock');
      Future<void> openMenu() async {
        await tester.longPress(find.text('Yirgacheffe'));
        await tester.pumpAndSettle();
        expect(find.text('Delete'), findsOneWidget);
        expect(
          find.ancestor(
            of: find.text('Delete'),
            matching: find.byType(Scaffold),
          ),
          findsNothing,
          reason: 'on the root navigator, above the shell',
        );
      }

      await openMenu();
      GoRouter.of(tester.element(find.byType(NavigationBar)))
          .go(AppRoutes.stats);
      await tester.pumpAndSettle();
      expect(find.text('Delete'), findsNothing);
      expect(find.byTooltip('Add coffee'), findsNothing, reason: 'on Stats');
    });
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
      expect(find.byTooltip('Nuova estrazione'), findsOneWidget);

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
