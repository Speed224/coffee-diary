import 'package:coffee_diary/core/brew/brew_timing.dart';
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

void main() {
  late FakeBrewClock clock;
  late FakeSpeech speech;
  late BrewTimer timer;
  var settings = const AppSettings(guideVoice: true);
  var lost = <SpeechStatus>[];
  var italian = false;

  GuideVoice voice() => GuideVoice(
    speech: speech,
    settings: () => settings,
    l10n: () => italian ? AppLocalizationsIt() : AppLocalizationsEn(),
    onLost: lost.add,
  );

  Future<void> run(GuideVoice v, int s) async {
    for (var i = 0; i < s; i++) {
      clock.advance(const Duration(seconds: 1));
      timer.tick();
      await v.update(timer);
    }
  }

  setUp(() {
    clock = FakeBrewClock();
    speech = FakeSpeech();
    settings = const AppSettings(guideVoice: true);
    lost = [];
    italian = false;
    timer = BrewTimer(clock: clock, phases: _phases)..guide = _plan;
    addTearDown(timer.dispose);
  });

  test('reads each step once, grams in words, in the app language', () async {
    final v = voice();
    timer.next();
    await v.update(timer);
    await run(v, 50);
    expect(speech.prepares, ['en']);
    expect(speech.spoken, [
      'Blooming, pour 45 grams',
      'Swirl',
      'Pour 105.5 grams',
    ]);
  });

  test('Italian: Italian words and decimal comma', () async {
    italian = true;
    final v = voice();
    timer.next();
    await run(v, 43);
    expect(speech.prepares, ['it']);
    expect(speech.spoken.last, 'Versa 105,5 grammi');
  });

  test('pause stops the voice, reset starts over', () async {
    final v = voice();
    timer.next();
    await run(v, 8);
    timer.next(); // Pause.
    await v.update(timer);
    expect(speech.stops, 1);
    expect(timer.status, TimerStatus.paused);
    clock.advance(const Duration(seconds: 1)); // Past the tap guard.
    timer.reset();
    await v.update(timer);
    expect(v.announced, 0);
  });

  test('off: nothing is spoken and the steps that pass stay passed', () async {
    settings = const AppSettings();
    final v = voice();
    timer.next();
    await run(v, 20);
    expect(speech.spoken, isEmpty);
    expect(speech.prepares, isEmpty);
    settings = const AppSettings(guideVoice: true);
    await run(v, 22);
    // Only the pour: the Blooming and the swirl are not read late.
    expect(speech.spoken, ['Pour 105.5 grams']);
  });

  test('no offline voice: silent, told once', () async {
    speech.status = SpeechStatus.noVoice;
    final v = voice();
    timer.next();
    await run(v, 50);
    expect(speech.spoken, isEmpty);
    expect(lost, [SpeechStatus.noVoice]);
  });
}
