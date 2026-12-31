// Play Store phone screenshots: the real app on an Android emulator with the
// large demo data, in English and Italian. Run it through
// `tool/store/capture_screenshots.sh` (docs/RELEASING.md), never by hand: the
// script hands over the demo backup and takes each screenshot with
// `screencap` (real fonts, real system bars in demo mode).
//
// Handshake with the script over logcat: the app prints `CD_STORE <request>`
// and waits until the script creates the matching flag file in the app's
// documents folder (`run-as`, debug build).
import 'dart:async';
import 'dart:io';

import 'package:coffee_diary/app/app.dart';
import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/app/routes.dart';
import 'package:coffee_diary/core/brew/pour_interval.dart';
import 'package:coffee_diary/core/brew/recipe_plan.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/export/export_providers.dart';
import 'package:coffee_diary/core/export/importer.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/settings/settings_providers.dart';
import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:coffee_diary/core/ui/times_block.dart';
import 'package:coffee_diary/features/brew/ui/brew_detail_screen.dart';
import 'package:coffee_diary/features/brew/ui/timer/brew_clock.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../test/helpers/fake_brew_clock.dart';
import '../../test/helpers/pump_app.dart';
import '../../test/helpers/test_db.dart';

/// Store languages: fastlane folder and app locale.
const _languages = [('en-US', Locale('en')), ('it-IT', Locale('it'))];

/// How long the script may take to answer one request.
const _patience = Duration(seconds: 90);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // A store image never shows the DEBUG ribbon.
  WidgetsApp.debugAllowBannerOverride = false;
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  testWidgets('store screenshots', (tester) async {
    final docs = await getApplicationDocumentsDirectory();
    docs.createSync(recursive: true);
    // A looping marquee (bag picker) would keep pumpAndSettle from returning.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final db = createTestDb();
    final clock = FakeBrewClock(DateTime.utc(2026, 12, 1, 7, 30));
    await pumpCoffeeDiary(
      tester,
      db: db,
      overrides: [brewClockProvider.overrideWithValue(clock)],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CoffeeDiaryApp)),
    );

    // The demo backup, imported like a user would (replace).
    await _ask(tester, 'data', File('${docs.path}/store-demo.ready'));
    final transfer = container.read(dataTransferProvider);
    await tester.runAsync(() async {
      final plan = await transfer.readImport(
        File('${docs.path}/store-demo.zip'),
      );
      await transfer.applyImport(plan, ImportMode.replace);
    });
    final hero = (await tester.runAsync(() => _polish(db)))!;
    await tester.pumpAndSettle();

    for (final (folder, locale) in _languages) {
      final l10n = lookupAppLocalizations(locale);
      await tester.runAsync(() => _localize(db, hero, locale));
      await _settings(tester, container, locale, ThemeMode.light);
      final router = container.read(routerProvider);
      var n = 0;
      Future<void> shot() => _ask(
        tester,
        'shot $folder ${++n}',
        File('${docs.path}/store-shot.done'),
      );

      // 1. Diary.
      router.go(AppRoutes.diary);
      await _settle(tester);
      await shot();

      // 2. Brew detail: timeline, pour grams, rating.
      unawaited(router.push(AppRoutes.brew(hero)));
      await _settle(tester);
      final center = tester.getCenter(find.byType(BrewDetailScreen));
      for (
        var i = 0;
        i < 12 && find.byType(TimesBlock).evaluate().isEmpty;
        i++
      ) {
        await tester.dragFrom(center, const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      await tester.runAsync(
        () => Scrollable.ensureVisible(
          tester.element(find.byType(TimesBlock)),
          alignment: 0.02,
        ),
      );
      await _settle(tester);
      await shot();

      // 3. A V60 with the timer running, from the saved recipe.
      router.go(AppRoutes.diary);
      await _settle(tester);
      unawaited(router.push(AppRoutes.brewNew));
      await _settle(tester);
      await tester.tap(find.widgetWithText(PickerField, l10n.brewRecipe));
      await _settle(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.textContaining(_heroRecipe),
        ),
      );
      await _settle(tester);
      Future<void> timer(String tooltip, int afterSeconds) async {
        clock.advance(Duration(seconds: afterSeconds));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.tap(find.byTooltip(tooltip));
        await tester.pump(const Duration(milliseconds: 100));
      }

      await timer(l10n.timerStart, 1);
      await timer(l10n.timerEndPour, 9);
      await timer(l10n.timerEndBloom, 31);
      await timer(l10n.timerStartPour, 2);
      await timer(l10n.timerEndPour, 24);
      await timer(l10n.timerStartPour, 9);
      clock.advance(const Duration(seconds: 12));
      // The ticker never settles while the timer runs.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await shot();
      router.go(AppRoutes.diary);
      await _settle(tester);

      // 4. Stock.
      router.go(AppRoutes.stock);
      await _settle(tester);
      await shot();

      // 5. Stats, in the dark theme.
      await _settings(tester, container, locale, ThemeMode.dark);
      router.go(AppRoutes.stats);
      await _settle(tester);
      await shot();
      await _settings(tester, container, locale, ThemeMode.light);

      // 6. Origins map.
      unawaited(router.push(AppRoutes.statsOrigins));
      await _settle(tester);
      await shot();

      // 7. Waters with their judgement.
      router.go(AppRoutes.settings);
      await _settle(tester);
      unawaited(router.push(AppRoutes.waters));
      await _settle(tester);
      await shot();

      // 8. Share card of the brew.
      router.go(AppRoutes.diary);
      await _settle(tester);
      unawaited(router.push(AppRoutes.brewShare(hero)));
      await _settle(tester, seconds: 6);
      await shot();
      router.go(AppRoutes.diary);
      await _settle(tester);
    }
    // ignore: avoid_print
    print('CD_STORE end');
  });
}

/// Lets futures, images and animations finish (the live binding needs real
/// time for file and database work).
Future<void> _settle(WidgetTester tester, {int seconds = 2}) async {
  await tester.pumpAndSettle();
  await tester.runAsync(() => Future<void>.delayed(Duration(seconds: seconds)));
  await tester.pumpAndSettle();
}

/// Prints `CD_STORE <request>` and waits for [flag], which the capture script
/// creates when it is done; the flag is removed for the next request.
Future<void> _ask(WidgetTester tester, String request, File flag) async {
  await tester.runAsync(() async {
    if (flag.existsSync()) flag.deleteSync();
    // ignore: avoid_print
    print('CD_STORE $request');
    final stop = DateTime.now().add(_patience);
    while (!flag.existsSync()) {
      if (DateTime.now().isAfter(stop)) {
        throw StateError('No answer to "$request" from the capture script');
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    flag.deleteSync();
  });
}

/// Applies [locale] and [mode] like the Settings screen does.
Future<void> _settings(
  WidgetTester tester,
  ProviderContainer container,
  Locale locale,
  ThemeMode mode,
) async {
  await tester.runAsync(
    () => container
        .read(settingsProvider.notifier)
        .change((s) => s.copyWith(locale: locale, themeMode: mode)),
  );
  await tester.pumpAndSettle();
}

/// The recipe the timer screenshot follows (also the hero brew's).
const _heroRecipe = 'V60 1:16';

/// Store names for the demo coffees (`<country> lot`, `<country> reserve`,
/// `<place> estate`): plain region names, the same in English and Italian,
/// never a farm, brand or protected name.
const _coffeeNames = {
  'Brazil': ('Sul de Minas', 'Mogiana', 1100),
  'Colombia': ('Huila', 'Nariño', 1750),
  'Ethiopia': ('Yirgacheffe', 'Guji', 1950),
  'Kenya': ('Nyeri', 'Kirinyaga', 1700),
  'Guatemala': ('Huehuetenango', 'Antigua', 1600),
  'Honduras': ('Santa Bárbara', 'Marcala', 1500),
  'Peru': ('Cajamarca', 'Cusco', 1800),
  'Costa Rica': ('Tarrazú', null, 1600),
  'Sumatra': ('Aceh Gayo', null, 1400),
  'Mexico': ('Chiapas', null, 1300),
  'Nicaragua': ('Jinotega', null, 1300),
  'El Salvador': ('Santa Ana', null, 1500),
  'Panama': ('Boquete', null, 1700),
  'Rwanda': ('Nyamasheke', null, 1800),
  'Burundi': ('Kayanza', null, 1800),
  'Jamaica': ('Saint Andrew', null, 1200),
  'Yemen': ('Haraz', null, 2100),
  'Timor-Leste': ('Ermera', null, 1500),
  'Malawi': ('Mzuzu', null, 1600),
  'Uganda': ('Mount Elgon', null, 1900),
  'Tanzania': ('Kilimanjaro', null, 1600),
  'India': ('Chikmagalur', null, 1200),
  'Vietnam': ('Da Lat', null, 1500),
  'Bolivia': ('Caranavi', null, 1600),
  'Ecuador': ('Loja', null, 1700),
  'Dominican Rep.': ('Barahona', null, 1200),
  'Papua New Guinea': ('Eastern Highlands', null, 1600),
  'DR Congo': ('Kivu', null, 1600),
  'Zambia': ('Muchinga', null, 1500),
  'Haiti': ('Thiotte', null, 1300),
  'Hawaii': ('North Kona', null, 600),
  'Bali': ('Kintamani', null, 1300),
  'Galapagos': ('San Cristóbal', null, 300),
};

/// Recipe names by method (the demo calls them `House <key>`).
const _recipeNames = {
  'v60': _heroRecipe,
  'espresso': 'Espresso 1:2',
  'aeropress': 'AeroPress 1:14',
  'chemex': 'Chemex 1:16',
  'frenchPress': 'French press 1:15',
  'moka': 'Moka',
  'coldBrew': 'Cold brew 1:8',
  'siphon': 'Siphon 1:15',
  'hoop': 'Hoop 1:16',
};

/// Store polish on the imported demo: real-looking names, altitudes, no
/// placeholder notes, and one V60 with pour grams as the newest brew. Returns
/// that brew's id.
Future<String> _polish(AppDatabase db) async {
  for (final c in await db.select(db.coffees).get()) {
    final words = c.name.split(' ');
    final kind = words.removeLast();
    final names = _coffeeNames[words.join(' ')];
    if (names == null) continue;
    final (lot, reserve, altitude) = names;
    await (db.update(db.coffees)..where((t) => t.id.equals(c.id))).write(
      CoffeesCompanion(name: Value(kind == 'reserve' ? reserve ?? lot : lot)),
    );
    // The altitude lives on the coffee's origin (R20).
    await (db.update(
      db.coffeeOrigins,
    )..where((t) => t.coffeeId.equals(c.id))).write(
      CoffeeOriginsCompanion(
        altitudeMinM: Value(altitude),
        altitudeMaxM: Value(altitude + 200),
      ),
    );
  }
  for (final r in await db.select(db.recipes).get()) {
    final key = r.name.replaceFirst('House ', '');
    final name = _recipeNames[key];
    if (name == null) continue;
    final v60 = key == 'v60';
    await (db.update(db.recipes)..where((t) => t.id.equals(r.id))).write(
      RecipesCompanion(
        name: Value(name),
        doseGrams: v60 ? const Value(15) : const Value.absent(),
        waterGrams: v60 ? const Value(250) : const Value.absent(),
        steps: v60
            ? Value(legacyRecipePlan(45, [105, 100]).steps)
            : const Value<List<RecipeStep>?>.absent(),
      ),
    );
  }
  await db.update(db.brews).write(const BrewsCompanion(notes: Value(null)));

  // The newest rated V60 with pours becomes the hero and the newest brew
  // (so the new brew form starts on its method, bag and water).
  final rated = {for (final r in await db.select(db.ratings).get()) r.brewId};
  final withBag = {
    for (final p in await db.select(db.brewLots).get()) p.brewId,
  };
  final v60 =
      await (db.select(db.brews)
            ..where((b) => b.methodId.equals('method:v60'))
            ..orderBy([(b) => OrderingTerm.desc(b.brewedAt)]))
          .get();
  final hero = v60.firstWhere(
    (b) =>
        rated.contains(b.id) && b.pours.length == 2 && withBag.contains(b.id),
  );
  final recipe = await (db.select(
    db.recipes,
  )..where((r) => r.name.equals(_heroRecipe))).getSingle();
  final pours = hero.pours;
  final newest = (await db.select(db.brews).get())
      .map((b) => b.brewedAt)
      .reduce((a, b) => a.isAfter(b) ? a : b);
  await (db.update(db.brews)..where((t) => t.id.equals(hero.id))).write(
    BrewsCompanion(
      recipeId: Value(recipe.id),
      doseGrams: const Value(15),
      waterGrams: const Value(250),
      beverageGrams: const Value(214),
      waterTempC: const Value(94),
      bloomPourGrams: const Value(45),
      pours: Value([
        PourInterval(pours[0].startMs, pours[0].endMs, 105),
        PourInterval(pours[1].startMs, pours[1].endMs, 100),
      ]),
      brewedAt: Value(newest.add(const Duration(minutes: 40))),
    ),
  );
  // Open bags roasted in the last weeks, as on a real shelf.
  final open =
      await (db.select(db.lots)
            ..where((l) => l.archived.equals(false))
            ..orderBy([(l) => OrderingTerm.asc(l.id)]))
          .get();
  for (final (i, lot) in open.indexed) {
    final roast = DateTime.now().toUtc().subtract(Duration(days: 5 + i * 2));
    await (db.update(db.lots)..where((t) => t.id.equals(lot.id))).write(
      LotsCompanion(roastDate: Value(roast)),
    );
  }
  await (db.update(db.ratings)..where((t) => t.brewId.equals(hero.id))).write(
    const RatingsCompanion(
      overall: Value(9),
      aroma: Value(9),
      acidity: Value(8),
      body: Value(7),
      sweetness: Value(8),
      aftertaste: Value(8),
    ),
  );
  return hero.id;
}

/// The store language's texts: the hero brew's note, grinder names, and
/// plain water names
/// (the synced bottled waters carry real brand names, which a store image
/// must not show).
Future<void> _localize(AppDatabase db, String hero, Locale locale) async {
  final it = locale.languageCode == 'it';
  await (db.update(db.brews)..where((t) => t.id.equals(hero))).write(
    BrewsCompanion(
      notes: Value(
        it
            ? 'Dolce e pulito, finale di gelsomino.'
            : 'Sweet and clean, jasmine finish.',
      ),
    ),
  );
  const grinders = {
    'Hand grinder': 'Macinino manuale',
    'Electric grinder': 'Macinino elettrico',
    'Travel grinder': 'Macinino da viaggio',
    'Old grinder': 'Vecchio macinino',
  };
  for (final MapEntry(key: en, value: itName) in grinders.entries) {
    await (db.update(db.grinders)..where((t) => t.name.isIn([en, itName])))
        .write(GrindersCompanion(name: Value(it ? itName : en)));
  }
  final waters = await (db.select(
    db.waters,
  )..orderBy([(w) => OrderingTerm.asc(w.id)])).get();
  for (final (i, w) in waters.indexed) {
    final letter = String.fromCharCode(65 + i);
    await (db.update(db.waters)..where((t) => t.id.equals(w.id))).write(
      WatersCompanion(
        name: Value('${it ? 'Acqua' : 'Water'} $letter'),
        brand: const Value(null),
      ),
    );
  }
}
