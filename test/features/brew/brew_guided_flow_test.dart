import 'package:coffee_diary/core/brew/recipe_plan.dart';
import 'package:coffee_diary/core/platform/timer_cues.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/guide_cards.dart';
import 'package:coffee_diary/core/ui/pour_grams_field.dart';
import 'package:coffee_diary/features/brew/ui/widgets/brew_timeline.dart';
import 'package:coffee_diary/features/brew/ui/widgets/guided_brew_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/brew_ui.dart';
import '../../helpers/real_font.dart';

RecipeStep _w(RecipeStepKind k, int start, int end, double grams) =>
    RecipeStep(k, startMs: start * 1000, endMs: end * 1000, grams: grams);

RecipeStep _a(RecipeStepKind k, int at) => RecipeStep(k, startMs: at * 1000);

/// The "Classic, 2 pours" plan of the sync dataset.
final _classic = RecipePlan([
  _w(RecipeStepKind.bloom, 0, 10, 45),
  _a(RecipeStepKind.swirl, 10),
  _w(RecipeStepKind.pour, 45, 65, 105),
  _w(RecipeStepKind.pour, 75, 95, 100),
  _a(RecipeStepKind.swirl, 100),
  _a(RecipeStepKind.drawdownEnd, 180),
]);

/// Two identical actions inside a pour and a very long note.
final _busy = RecipePlan([
  _w(RecipeStepKind.bloom, 0, 10, 45),
  _w(RecipeStepKind.pour, 20, 60, 100),
  _a(RecipeStepKind.swirl, 40),
  _a(RecipeStepKind.swirl, 40),
  const RecipeStep(
    RecipeStepKind.note,
    startMs: 70000,
    text:
        'Wait for the bed to flatten, then tilt the dripper gently and '
        'taste a drop before the next pour',
  ),
  _w(RecipeStepKind.pour, 80, 100, 100),
  _a(RecipeStepKind.drawdownEnd, 120),
]);

// A guided brew from the form: the plan runs on the fake clock, the card
// says what to pour, Next shifts the plan, Pause hands the form back with
// the planned times and grams (ADR-0049, spec r12 §4.6).
void main() {
  setUpAll(loadRoboto);

  testWidgets('pick a guided recipe, run it, Next, Pause, Save', (
    tester,
  ) async {
    final rig = await BrewRig.pump(
      tester,
      phone: true,
      seed: (fx) =>
          fx.recipe('method:v60', name: 'Classic', dose: 15, plan: _classic),
    );
    await rig.openNewBrew();
    await rig.pick('Recipe', 'Classic');
    expect(find.text('Guided · 6 steps · 3:00'), findsOneWidget);

    /// Seconds of frames on the fake clock, one at a time.
    Future<void> run(int s) async {
      for (var i = 0; i < s; i++) {
        rig.clock.advance(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
      }
    }

    // The big time, the strip and the now card keep their place in every
    // phase on the 360x640 phone, and nothing overflows. Returns how many
    // cards are fully visible above and below the now card.
    final places = <Offset>[];
    (int, int) place() {
      final now = find.ancestor(
        of: find.textContaining('Now ·'),
        matching: find.byType(Card),
      );
      places
        ..add(tester.getTopLeft(now))
        ..add(tester.getTopLeft(find.byType(FittedBox).first))
        ..add(tester.getTopLeft(find.byType(BrewTimeline)));
      expect(tester.takeException(), isNull);
      final top = tester.getBottomLeft(find.byType(BrewTimeline)).dy;
      final bottom = tester.getBottomLeft(find.byType(GuidedBrewView)).dy;
      final nowRect = tester.getRect(now);
      var above = 0;
      var below = 0;
      for (final e in find.byType(GuideStepCard).evaluate()) {
        final r = tester.getRect(find.byWidget(e.widget));
        if (r.bottom <= nowRect.top && r.top >= top) above++;
        if (r.top >= nowRect.bottom && r.bottom <= bottom) below++;
      }
      return (above, below);
    }

    await rig.tapTimer('Start timer', after: Duration.zero);
    await run(5);
    place();
    expect(find.text('Now · Blooming'), findsOneWidget);
    expect(find.text('Pour 45 g'), findsOneWidget);
    expect(find.text('until 0:10'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);

    await run(50);
    expect(find.text('Now · pour 1 of 2'), findsOneWidget);
    expect(find.text('Pour 105 g'), findsOneWidget);
    expect(find.text('until 1:05'), findsOneWidget);
    expect(find.textContaining('g poured'), findsOneWidget);
    expect(find.textContaining('/ 250 g'), findsOneWidget);
    // Above: the swirl and the Blooming done; below: pour 2 (after a wait),
    // the next swirl, the end.
    expect(find.text('Swirl'), findsNWidgets(2));
    expect(find.text('Blooming · 45 g'), findsOneWidget);
    expect(find.text('Pour 2 · 100 g'), findsOneWidget);
    expect(find.text('Wait until 1:15'), findsOneWidget);
    // Mid-run: steps done above and steps to come below (the pour labels
    // took a line of the small phone view: one card each side fits).
    final (above, below) = place();
    expect(above, greaterThanOrEqualTo(1));
    expect(below, greaterThanOrEqualTo(1));

    // Next ends the pour now and moves the rest 10 s earlier.
    await rig.tapTimer('Next step', after: Duration.zero);
    await tester.pump();
    expect(find.text('Now · Wait'), findsOneWidget);
    expect(find.text('until 1:05'), findsOneWidget);
    place();
    expect(places.toSet().length, 3);

    await rig.tapTimer('Pause', after: const Duration(seconds: 11));
    // Paused: the normal form is back, with the planned grams by order.
    expect(find.byType(PourGramsField), findsNWidgets(3));
    await rig.save();

    final brew = await rig.onlyBrew();
    expect(brew.totalTimeMs, 66000);
    expect((brew.bloomPourEndMs, brew.bloomEndMs), (10000, 45000));
    expect(
      [for (final p in brew.pours) (p.startMs, p.endMs)],
      [(45000, 55000), (65000, 66000)],
    );
    expect([for (final p in brew.pours) p.grams], [105, 100]);
    expect(brew.bloomPourGrams, 45);
    // Light cues ahead and strong ones at the steps, no extra taps.
    final cues = rig.cues.plays.map((p) => p.cue).toSet();
    expect(cues, {TimerCue.edge, TimerCue.mark});
  });

  // The now card, the big time and the strip never move, nothing overflows
  // and equal steps do not clash, every second to 3 s past the plan end, in
  // both languages and at a large text scale (R14).
  for (final (code, scale) in [
    ('en', 1.0),
    ('en', 1.3),
    ('it', 1.0),
    ('it', 1.3),
  ]) {
    testWidgets('the now card keeps its place to the end: $code x$scale', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final rig = await BrewRig.pump(
        tester,
        phone: true,
        settings: AppSettings(locale: Locale(code)),
        seed: (fx) =>
            fx.recipe('method:v60', name: 'Busy', dose: 15, plan: _busy),
      );
      await rig.openNewBrew();
      await rig.pick(code == 'it' ? 'Ricetta' : 'Recipe', 'Busy');
      await rig.tapTimer(
        code == 'it' ? 'Avvia timer' : 'Start timer',
        after: Duration.zero,
      );
      Rect? now;
      Offset? time;
      for (var s = 1; s <= 123; s++) {
        rig.clock.advance(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull, reason: 'at $s s');
        final card = find.ancestor(
          of: find.textContaining(code == 'it' ? 'Adesso' : 'Now ·'),
          matching: find.byType(Card),
        );
        now ??= tester.getRect(card);
        time ??= tester.getTopLeft(find.byType(FittedBox).first);
        expect(tester.getRect(card), now, reason: 'now card at $s s');
        expect(
          tester.getTopLeft(find.byType(FittedBox).first),
          time,
          reason: 'time at $s s',
        );
      }
    });
  }
}
