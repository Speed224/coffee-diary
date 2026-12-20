import 'package:coffee_diary/core/brew/guide_speech.dart';
import 'package:coffee_diary/core/brew/guide_text.dart';
import 'package:coffee_diary/core/brew/recipe_plan.dart';
import 'package:coffee_diary/core/l10n/generated/app_localizations.dart';
import 'package:coffee_diary/core/l10n/generated/app_localizations_en.dart';
import 'package:coffee_diary/core/l10n/generated/app_localizations_it.dart';
import 'package:flutter_test/flutter_test.dart';

// What the voice coach says (ADR-0062, spec r23 §3).

const _swirl = RecipeStep(RecipeStepKind.swirl, startMs: 0);
const _steep = RecipeStep(RecipeStepKind.steep, startMs: 0);
const _bloom = RecipeStep(
  RecipeStepKind.bloom,
  startMs: 0,
  endMs: 10000,
  grams: 45,
);

GuideSpeech _say(
  List<RecipeStep> steps, {
  int? waitMs,
  bool drawdown = false,
  int? count,
}) => (steps: steps, waitMs: waitMs, drawdown: drawdown, count: count);

String _text(AppLocalizations l10n, GuideSpeech s) =>
    guideSpeechText(l10n, s, grams: guideSpokenGrams(l10n));

void main() {
  test('guideSpokenSeconds: seconds under a minute, 5 s steps above', () {
    const table = {
      6000: 6,
      37000: 37,
      59499: 59,
      59500: 60,
      62000: 60,
      62499: 60,
      62500: 65,
      63000: 65,
      220000: 220,
    };
    for (final e in table.entries) {
      expect(guideSpokenSeconds(e.key), e.value, reason: '${e.key} ms');
    }
  });

  final it = AppLocalizationsIt();
  final en = AppLocalizationsEn();
  final table = <String, (AppLocalizations, GuideSpeech, String)>{
    'IT instruction and wait': (
      it,
      _say([_swirl], waitMs: 35000),
      'Ruota. Aspetta 35 secondi',
    ),
    'IT minutes and seconds': (
      it,
      _say([_steep], waitMs: 220000),
      'Lascia in infusione. Aspetta 3 minuti e 40 secondi',
    ),
    'IT whole minutes': (it, _say([], waitMs: 120000), 'Aspetta 2 minuti'),
    'IT wait alone': (it, _say([], waitMs: 10000), 'Aspetta 10 secondi'),
    'IT drawdown': (
      it,
      _say([], drawdown: true),
      'Aspetta la fine della percolazione',
    ),
    'IT bloom says its water': (
      it,
      _say([_bloom]),
      'Blooming, versa 45 grammi',
    ),
    'IT count 3': (it, _say([], count: 3), 'Tre'),
    'IT count 2': (it, _say([], count: 2), 'Due'),
    'IT count 1': (it, _say([], count: 1), 'Uno'),
    'EN one minute': (en, _say([], waitMs: 60000), 'Wait 1 minute'),
    'EN minute and seconds': (
      en,
      _say([], waitMs: 70000),
      'Wait 1 minute and 10 seconds',
    ),
    'EN one second': (en, _say([], waitMs: 1000), 'Wait 1 second'),
    'EN instruction and drawdown': (
      en,
      _say([_swirl], drawdown: true),
      'Swirl. Wait for the drawdown to finish',
    ),
    'EN count': (en, _say([], count: 3), 'Three'),
  };
  for (final e in table.entries) {
    test('says: ${e.key}', () {
      expect(_text(e.value.$1, e.value.$2), e.value.$3);
    });
  }
}
