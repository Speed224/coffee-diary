import 'dart:async';

import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/core/brew/guide_speech.dart';
import 'package:coffee_diary/core/brew/recipe_plan.dart';
import 'package:coffee_diary/core/l10n/generated/app_localizations_en.dart';
import 'package:coffee_diary/core/l10n/generated/app_localizations_it.dart';
import 'package:coffee_diary/core/platform/speech.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/features/brew/ui/timer/brew_timer.dart';
import 'package:coffee_diary/features/brew/ui/timer/guide_voice.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_brew_clock.dart';
import '../../../helpers/fake_speech.dart';
import '../../../helpers/fake_timers.dart';

const _phases = TimerPhases(bloom: true, pours: true);

RecipeStep _w(RecipeStepKind k, int start, int end, double grams) =>
    RecipeStep(k, startMs: start * 1000, endMs: end * 1000, grams: grams);

RecipeStep _a(RecipeStepKind k, int at) => RecipeStep(k, startMs: at * 1000);

final _plan = checkRecipePlan(
  RecipePlan([
    _w(RecipeStepKind.bloom, 0, 10, 45),
    _a(RecipeStepKind.swirl, 10),
    _w(RecipeStepKind.pour, 45, 65, 105.5),
    _a(RecipeStepKind.drawdownEnd, 180),
  ]),
);

// The classic plan of the spec's worked timeline.
final _classic = checkRecipePlan(
  RecipePlan([
    _w(RecipeStepKind.bloom, 0, 10, 45),
    _a(RecipeStepKind.swirl, 10),
    _w(RecipeStepKind.pour, 45, 65, 105),
    _w(RecipeStepKind.pour, 75, 95, 100),
    _a(RecipeStepKind.swirl, 100),
    _a(RecipeStepKind.drawdownEnd, 180),
  ]),
);

void main() {
  late FakeBrewClock clock;
  late FakeSpeech speech;
  late FakeTimers timers;
  late BrewTimer timer;
  var settings = const AppSettings(guideVoice: true);
  var lost = <SpeechStatus>[];
  var italian = false;
  GuideVoice? current;

  GuideVoice voice() => GuideVoice(
    speech: speech,
    settings: () => settings,
    l10n: () => italian ? AppLocalizationsIt() : AppLocalizationsEn(),
    onLost: lost.add,
    schedule: timers.startTimer,
  );

  // One second at a time: the clock, the timer's own events, then the
  // scheduled voice timers that came due (they call update themselves).
  Future<void> run(int s) async {
    for (var i = 0; i < s; i++) {
      clock.advance(const Duration(seconds: 1));
      timers.advance(const Duration(seconds: 1));
      // The scheduled timer of this instant fires, then every event of the timer
      // updates the voice (not awaited) as the brew form does: both at the
      // same instant must not speak twice.
      for (final _ in timer.tick()) {
        unawaited(current?.update(timer));
      }
      await pumpEventQueue();
    }
  }

  Future<void> start(GuideVoice v) async {
    current = v;
    timer.next();
    await v.update(timer);
  }

  setUp(() {
    clock = FakeBrewClock();
    speech = FakeSpeech();
    timers = FakeTimers();
    settings = const AppSettings(guideVoice: true);
    lost = [];
    italian = false;
    current = null;
    timer = BrewTimer(clock: clock, phases: _phases)..guide = _plan;
    addTearDown(timer.dispose);
  });

  test(
    'says each step at its start with counts and waits, in English',
    () async {
      await start(voice());
      await run(66);
      expect(speech.prepares, ['en']);
      expect(speech.spoken, [
        'Blooming, pour 45 grams',
        'Three',
        'Two',
        'One',
        'Swirl. Wait 35 seconds',
        'Three',
        'Two',
        'One',
        'Pour 105.5 grams',
        'Wait for the drawdown to finish',
      ]);
    },
  );

  test('Italian: Italian words and decimal comma', () async {
    italian = true;
    await start(voice());
    await run(45);
    expect(speech.prepares, ['it']);
    expect(speech.spoken.last, 'Versa 105,5 grammi');
  });

  test('a run over the classic plan speaks the whole timeline', () async {
    italian = true;
    timer.guide = _classic;
    final v = voice();
    await start(v);
    await run(181);
    expect(speech.spoken, [
      'Blooming, versa 45 grammi',
      'Tre',
      'Due',
      'Uno',
      'Ruota. Aspetta 35 secondi',
      'Tre',
      'Due',
      'Uno',
      'Versa 105 grammi',
      'Aspetta 10 secondi',
      'Tre',
      'Due',
      'Uno',
      'Versa 100 grammi',
      'Ruota. Aspetta la fine della percolazione',
      'Fine percolazione',
    ]);
    // Every timer, also the ones an event update replaced, was due exactly at
    // a cue time (the distance to the next cue), never between two.
    final at = {for (final c in guideCues(timer.guide!)) c.atMs};
    for (final t in timers.all) {
      expect(at, contains(t.dueAt.inMilliseconds));
    }
    expect(timers.pending, isEmpty);
  });

  test('a cue that arrives late keeps its steps and drops its wait', () async {
    final v = voice();
    await start(v);
    // The app was away: 12 s pass with no event at all.
    clock.advance(const Duration(seconds: 12));
    await v.update(timer);
    expect(speech.spoken, ['Blooming, pour 45 grams', 'Swirl']);
    expect(timers.pending.single.duration, const Duration(seconds: 30));
  });

  test(
    'pause stops the voice and the timer; resume says only what is next',
    () async {
      final v = voice();
      await start(v);
      await run(8);
      expect(speech.spoken.last, 'Two');
      timer.next(); // Pause.
      await v.update(timer);
      expect(speech.stops, 1);
      expect(timer.status, TimerStatus.paused);
      expect(timers.pending, isEmpty);
      clock.advance(const Duration(seconds: 1)); // Past the tap guard.
      timer.resume();
      await v.update(timer);
      expect(speech.spoken.last, 'Two', reason: 'resume repeats nothing');
      expect(timers.pending.single.duration, const Duration(seconds: 1));
      await run(1);
      expect(speech.spoken.last, 'One');
      expect(speech.spoken.where((t) => t == 'Two'), hasLength(1));
    },
  );

  test('reset starts over', () async {
    final v = voice();
    await start(v);
    await run(8);
    timer.next(); // Pause: Reset is offered when paused.
    await v.update(timer);
    clock.advance(const Duration(seconds: 1)); // Past the tap guard.
    timer.reset();
    await v.update(timer);
    expect(v.said, 0);
    expect(timers.pending, isEmpty);
    clock.advance(const Duration(seconds: 1));
    await start(v);
    expect(speech.spoken.last, 'Blooming, pour 45 grams');
  });

  test('off: no timer, nothing spoken, passed cues stay passed', () async {
    settings = const AppSettings();
    final v = voice();
    await start(v);
    clock.advance(const Duration(seconds: 20));
    await v.update(timer);
    expect(timers.all, isEmpty);
    expect(speech.spoken, isEmpty);
    expect(speech.prepares, isEmpty);
    expect(v.said, 5); // Blooming, three counts, the swirl.
    settings = const AppSettings(guideVoice: true);
    await v.update(timer);
    await run(25);
    // Only what comes next: the counts and the pour, not the swirl late.
    expect(speech.spoken, ['Three', 'Two', 'One', 'Pour 105.5 grams']);
  });

  test('leaving the screen cancels the pending timer', () async {
    final v = voice();
    await start(v);
    expect(timers.pending, hasLength(1));
    await v.release();
    expect(timers.pending, isEmpty);
  });

  test('no offline voice: silent, told once', () async {
    speech.status = SpeechStatus.noVoice;
    await start(voice());
    await run(50);
    expect(speech.spoken, isEmpty);
    expect(lost, [SpeechStatus.noVoice]);
  });
}
