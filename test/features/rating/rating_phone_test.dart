import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/score_bar.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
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

void _saveReachable(WidgetTester tester, String label) {
  final save = saveButton(label: label);
  expect(save.hitTestable(), findsOneWidget);
  final r = tester.getRect(save);
  expect(r.bottom, lessThanOrEqualTo(_screen.height));
  expect(r.left, greaterThanOrEqualTo(0));
  expect(r.right, lessThanOrEqualTo(_screen.width));
}

void main() {
  for (final (name, l) in [('EN', _en)]) {
    group('rating at phone size $name', () {
      testWidgets('screen fits with the attribute scores open', (tester) async {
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
        // The headline bar is large; the attribute bars are open below it.
        expect(
          tester.getSize(scoreBar(l.overall)).height,
          greaterThanOrEqualTo(Sizes.scoreBarLarge - 1e-6),
        );
        expect(find.text(l.details), findsOneWidget);

        await _scrollTo(tester, scoreBar(l.aftertaste));
        expect(tester.takeException(), isNull);
        _barsAreThumbSized(tester, expected: 6);
        _saveReachable(tester, l.save);
        await tapScore(tester, l.aftertaste, 9);
        expect(filledSegments(tester, l.aftertaste), 9);
        expect(tester.takeException(), isNull);
      });

      testWidgets(
        'Save rides on the keyboard while typing notes, floats after',
        (tester) async {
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
          final notes = find.widgetWithText(TextFormField, l.notes);
          await _scrollTo(tester, notes);
          await tester.tap(notes);
          await tester.pump();
          // Real order: the tap opens the keyboard, which scrolls the caret
          // into the now shorter body.
          tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
          addTearDown(tester.view.resetViewInsets);
          await tester.enterText(notes, _longNotes);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          // Save sits above the keyboard, the field being typed in above it.
          final save = saveButton(label: l.save);
          expect(save.hitTestable(), findsOneWidget);
          expect(
            tester.getRect(save).bottom,
            lessThanOrEqualTo(_screen.height - _keyboard),
          );
          expect(
            tester.getRect(notes).bottom,
            lessThanOrEqualTo(tester.getRect(save).top),
          );

          tester.view.resetViewInsets();
          await tester.pump();
          _saveReachable(tester, l.save);
          await tapSave(tester, label: l.save);
          expect(find.byType(RatingScreen), findsNothing);
          final rows = await rig.db.select(rig.db.ratings).get();
          expect(rows.single.notes, _longNotes);
          expect(tester.takeException(), isNull);
        },
      );
    });
  }
}
