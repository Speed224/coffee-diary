import 'package:intl/intl.dart';

import '../l10n/l10n.dart';
import 'guide_speech.dart';
import 'recipe_plan.dart';

/// What the guided screen's now card and the voice coach say about a step
/// (spec r19 §3.4, BT16). One function builds both, so they cannot drift.

/// The name of a fixed action, or the text of a note.
String guideStepName(AppLocalizations l10n, RecipeStep step) =>
    step.kind == RecipeStepKind.note
    ? step.text ?? ''
    : l10n.recipeStepKind(step.kind.name);

/// The instruction of [step]: "Pour 105 g", "Swirl", the note text, "Drawdown
/// ends". [grams] formats an amount (the card writes "105 g", the voice
/// [guideSpokenGrams]). With [spoken] the Blooming says its water too
/// ("Blooming, pour 45 grams"); on the card that is the heading's business.
String guideStepInstruction(
  AppLocalizations l10n,
  RecipeStep step, {
  required String Function(double) grams,
  bool spoken = false,
}) {
  final amount = step.grams;
  return switch (step.kind) {
    RecipeStepKind.pour =>
      amount == null
          ? l10n.guidePourNoGrams
          : spoken
          ? l10n.guideSayPour(grams(amount))
          : l10n.guidePour(grams(amount)),
    RecipeStepKind.bloom when spoken && amount != null => l10n.guideSayBloom(
      grams(amount),
    ),
    _ => guideStepName(l10n, step),
  };
}

/// Grams for the voice: whole numbers without decimals, else one decimal in
/// the app's language, with the word "grams".
String Function(double) guideSpokenGrams(AppLocalizations l10n) {
  final format = NumberFormat('0.#', l10n.localeName);
  return (v) => l10n.guideSpokenGrams(format.format(v));
}

/// Whole seconds to say for [ms]: rounded to the second; from 60 s rounded to
/// 5 s, half up (ADR-0062, VW6).
int guideSpokenSeconds(int ms) {
  final s = (ms + 500) ~/ 1000;
  return s < 60 ? s : (ms + 2500) ~/ 5000 * 5;
}

/// "37 seconds", "1 minute", "1 minute and 10 seconds" in the app language.
String guideSpokenDuration(AppLocalizations l10n, int ms) {
  final s = guideSpokenSeconds(ms);
  if (s < 60) return l10n.guideSpokenSeconds(s);
  final minutes = l10n.guideSpokenMinutes(s ~/ 60);
  return s % 60 == 0
      ? minutes
      : l10n.guideSpokenMinutesSeconds(
          minutes,
          l10n.guideSpokenSeconds(s % 60),
        );
}

/// The utterance of [s]: its instructions joined with ". ", then the wait
/// phrase; or the count word alone (ADR-0062).
String guideSpeechText(
  AppLocalizations l10n,
  GuideSpeech s, {
  required String Function(double) grams,
}) {
  final count = s.count;
  if (count != null) return l10n.guideSayCount('$count');
  final wait = s.drawdown
      ? l10n.guideSayWaitDrawdown
      : s.waitMs == null
      ? null
      : l10n.guideSayWait(guideSpokenDuration(l10n, s.waitMs!));
  return [
    for (final step in s.steps)
      guideStepInstruction(l10n, step, grams: grams, spoken: true),
    ?wait,
  ].join('. ');
}
