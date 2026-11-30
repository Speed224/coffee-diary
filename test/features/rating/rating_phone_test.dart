import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/score_bar.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:coffee_diary/features/brew/ui/brew_detail_screen.dart';
import 'package:coffee_diary/features/rating/ui/rating_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/brew_ui.dart';
import '../../helpers/equipment_ui.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/rating_ui.dart';

/// Strings the tests look for, per language.
class _L {
  const _L({
    required this.settings,
    required this.rate,
    required this.editRating,
    required this.save,
    required this.details,
    required this.overall,
    required this.aftertaste,
    required this.notes,
    required this.title,
    required this.section,
  });

  final AppSettings settings;
  final String rate,
      editRating,
      save,
      details,
      overall,
      aftertaste,
      notes,
      title,
      section;
}

const _en = _L(
  settings: AppSettings(),
  rate: 'Rate',
  editRating: 'Edit rating',
  save: 'Save',
  details: 'Taste details',
  overall: 'Overall',
  aftertaste: 'Aftertaste',
  notes: 'Notes',
  title: 'How was it?',
  section: 'Rating',
);
const _it = _L(
  settings: AppSettings(locale: Locale('it')),
  rate: 'Valuta',
  editRating: 'Modifica valutazione',
  save: 'Salva',
  details: 'Dettagli del gusto',
  overall: 'Complessivo',
  aftertaste: 'Retrogusto',
  notes: 'Note',
  title: 'Com’era?',
  section: 'Valutazione',
);

const _keyboard = 300.0;
const _screen = Size(360, 640);
const _longNotes =
    'Bright citrus up front, then a long caramel finish that stays on the '
    'palate for a while; a very tasty cup that I would brew again tomorrow.';

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day, 12);
}

Future<String> _unrated(Fixtures fx) async {
  final lot = await fx.lot(await fx.coffee(name: 'Kenya'));
  return fx.brew(lot, 18, water: 300, brewedAt: _today());
}

Future<String> _fullyRated(Fixtures fx) async {
  final id = await _unrated(fx);
  await fx.rating(
    id,
    8,
    aroma: 7,
    acidity: 9,
    body: 6,
    sweetness: 8,
    aftertaste: 5,
    flavors: ['berry', 'honey', 'darkChocolate', 'passionFruit', 'jasmine'],
    notes: _longNotes,
  );
  return id;
}

Future<void> _scrollTo(WidgetTester tester, Finder f) => tester
    .dragUntilVisible(f, find.byType(Scrollable).first, const Offset(0, -120));

/// Every score bar of the screen, offstage or not, has a thumb-sized height.
void _barsAreThumbSized(WidgetTester tester, {required int expected}) {
  final bars = find.byType(ScoreBar);
  expect(bars, findsNWidgets(expected));
  for (final e in bars.evaluate()) {
    final r = tester.getRect(find.byWidget(e.widget));
    expect(r.height, greaterThanOrEqualTo(Sizes.minTouch - 1e-6));
    expect(r.left, greaterThanOrEqualTo(0));
    expect(r.right, lessThanOrEqualTo(_screen.width));
  }
}

void _saveReachable(WidgetTester tester, String label, {double inset = 0}) {
  final save = find.widgetWithText(FilledButton, label);
  expect(save.hitTestable(), findsOneWidget);
  final r = tester.getRect(save);
  expect(r.bottom, lessThanOrEqualTo(_screen.height - inset));
  expect(r.left, greaterThanOrEqualTo(0));
  expect(r.right, lessThanOrEqualTo(_screen.width));
}

void main() {
  for (final (name, l) in [('EN', _en), ('IT', _it)]) {
    group('rating at phone size $name', () {
      testWidgets('screen fits collapsed and expanded', (tester) async {
        await BrewRig.pump(
          tester,
          phone: true,
          settings: l.settings,
          seed: (fx) async {
            await _unrated(fx);
          },
        );
        await tapAndSettle(tester, find.byTooltip(l.rate));
        expect(tester.takeException(), isNull);
        expect(find.byType(RatingScreen), findsOneWidget);
        expect(find.text(l.title), findsOneWidget);
        expect(find.text('Kenya'), findsOneWidget);
        _saveReachable(tester, l.save);
        // Collapsed: only the headline bar is on screen, and it is large.
        expect(find.byType(ScoreBar), findsOneWidget);
        expect(
          tester.getSize(find.byType(ScoreBar)).height,
          greaterThanOrEqualTo(Sizes.scoreBarLarge - 1e-6),
        );
        expect(find.text(l.details), findsOneWidget);

        await tapText(tester, l.details);
        await _scrollTo(tester, scoreBar(l.aftertaste));
        expect(tester.takeException(), isNull);
        _barsAreThumbSized(tester, expected: 6);
        _saveReachable(tester, l.save);
        await tapScore(tester, l.aftertaste, 9);
        expect(filledSegments(tester, l.aftertaste), 9);
        expect(tester.takeException(), isNull);
      });

      testWidgets('expanded details scroll to the notes', (tester) async {
        await BrewRig.pump(
          tester,
          phone: true,
          settings: l.settings,
          seed: (fx) async {
            await _unrated(fx);
          },
        );
        await tapAndSettle(tester, find.byTooltip(l.rate));
        await tapText(tester, l.details);
        final notes = find.widgetWithText(TextFormField, l.notes);
        await _scrollTo(tester, notes);
        expect(tester.takeException(), isNull);
        expect(notes.hitTestable(), findsOneWidget);
        // Scrolling back up leaves the headline bar usable.
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 1500));
        await tester.pumpAndSettle();
        expect(scoreBar(l.overall).hitTestable(), findsOneWidget);
      });

      testWidgets('Save stays reachable while typing notes', (tester) async {
        final rig = await BrewRig.pump(
          tester,
          phone: true,
          settings: l.settings,
          seed: (fx) async {
            await _unrated(fx);
          },
        );
        await tapAndSettle(tester, find.byTooltip(l.rate));
        await tapScore(tester, l.overall, 8);
        tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
        addTearDown(tester.view.resetViewInsets);
        await tester.pump();

        final notes = find.widgetWithText(TextFormField, l.notes);
        await _scrollTo(tester, notes);
        await tester.tap(notes);
        await tester.pump();
        await tester.enterText(notes, _longNotes);
        await tester.pump();
        expect(tester.takeException(), isNull);
        _saveReachable(tester, l.save, inset: _keyboard);
        // The field being typed in is above the keyboard too.
        expect(
          tester.getRect(notes).bottom,
          lessThanOrEqualTo(_screen.height - _keyboard),
        );

        await tapSave(tester, label: l.save);
        expect(find.byType(RatingScreen), findsNothing);
        final rows = await rig.db.select(rig.db.ratings).get();
        expect(rows.single.notes, _longNotes);
        expect(tester.takeException(), isNull);
      });

      testWidgets('detail with a full rating fits and the FAB is clear', (
        tester,
      ) async {
        await BrewRig.pump(
          tester,
          phone: true,
          settings: l.settings,
          seed: (fx) async {
            await _fullyRated(fx);
          },
        );
        // Diary row: chip and title share the line without overflow.
        expect(find.text('8/10'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tapText(tester, 'Kenya');
        expect(tester.takeException(), isNull);
        await _scrollTo(tester, find.text(l.section));
        expect(find.text(l.editRating), findsOneWidget);
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, -3000),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final fab = tester.getRect(find.byType(FloatingActionButton));
        final last = tester.getRect(find.text(_longNotes));
        expect(last.bottom, lessThanOrEqualTo(fab.top));
        // All five attribute bars are read-only and built in the list.
        final bars = find.byType(ScoreBar, skipOffstage: false);
        expect(bars, findsNWidgets(5));
        for (final e in bars.evaluate()) {
          expect((e.widget as ScoreBar).onChanged, isNull);
        }
      });

      testWidgets('diary rows with a chip and a star fit', (tester) async {
        await BrewRig.pump(
          tester,
          phone: true,
          settings: l.settings,
          seed: (fx) async {
            await _fullyRated(fx);
            final lot = await fx.lot(
              await fx.coffee(name: 'Ethiopia Yirgacheffe Konga Natural'),
            );
            await fx.brew(lot, 18, brewedAt: _today());
          },
        );
        expect(tester.takeException(), isNull);
        expect(find.byTooltip(l.rate), findsOneWidget);
        expect(find.byTooltip(l.rate).hitTestable(), findsOneWidget);
        final chip = tester.getRect(find.text('8/10'));
        expect(chip.right, lessThanOrEqualTo(_screen.width));
      });
    });
  }

  for (final (name, l) in [('EN', _en), ('IT', _it)]) {
    for (final h in Handedness.values) {
      testWidgets('detail Rate FAB follows handedness: $name ${h.name}', (
        tester,
      ) async {
        await BrewRig.pump(
          tester,
          phone: true,
          settings: AppSettings(locale: l.settings.locale, handedness: h),
          seed: (fx) async {
            await _unrated(fx);
          },
        );
        await tapText(tester, 'Kenya');
        expect(find.byType(BrewDetailScreen), findsOneWidget);
        final fab = find.widgetWithText(FloatingActionButton, l.rate);
        expect(fab, findsOneWidget);
        final x = tester.getCenter(fab).dx;
        switch (h) {
          case Handedness.left:
            expect(x, lessThan(_screen.width / 2));
          case Handedness.center:
            expect(x, closeTo(_screen.width / 2, 0.5));
          case Handedness.right:
            expect(x, greaterThan(_screen.width / 2));
        }
        final r = tester.getRect(fab);
        expect(r.left, greaterThanOrEqualTo(0));
        expect(r.right, lessThanOrEqualTo(_screen.width));
        expect(r.height, greaterThanOrEqualTo(Sizes.minTouch - 1e-6));
        expect(tester.takeException(), isNull);
      });
    }
  }

  group('dark theme', () {
    testWidgets('rating screen, details, detail and diary', (tester) async {
      await BrewRig.pump(
        tester,
        phone: true,
        settings: const AppSettings(themeMode: ThemeMode.dark),
        seed: (fx) async {
          await _fullyRated(fx);
          final lot = await fx.lot(await fx.coffee(name: 'Ethiopia'));
          await fx.brew(lot, 18, brewedAt: _today());
        },
      );
      expect(tester.takeException(), isNull);
      await tapAndSettle(tester, find.byTooltip('Rate'));
      await tapScore(tester, 'Overall', 6);
      await tapText(tester, 'Taste details');
      await _scrollTo(tester, scoreBar('Aftertaste'));
      expect(tester.takeException(), isNull);
      await tapScore(tester, 'Aftertaste', 4);
      // The filled and empty segments differ in the dark scheme.
      final scheme = Theme.of(tester.element(scoreBar('Aftertaste')))
          .colorScheme;
      expect(scheme.brightness, Brightness.dark);
      expect(scheme.secondary, isNot(scheme.surfaceContainerHighest));
      await goBack(tester);
      await tapAndSettle(tester, find.widgetWithText(FilledButton, 'Discard'));
      await tapText(tester, 'Kenya');
      expect(find.byType(BrewDetailScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
