import 'package:coffee_diary/core/brew/dial_in.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/features/brew/ui/suggestions/suggestion_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// R24 (ADR-0063, spec r24 sections 3 and 4).
void main() {
  final it = lookupAppLocalizations(const Locale('it'));

  Suggestion finer({
    num? from,
    num? to,
    int? clicks,
    double? secondsPerClick,
  }) => Suggestion(
    brewId: 'b',
    change: SuggestionChange.grindFiner,
    reason: SuggestionReason.sour,
    confidence: Confidence.medium,
    from: from,
    to: to,
    clicks: clicks,
    secondsPerClick: secondsPerClick,
  );

  test('the dial line carries the dial number only with a notation', () {
    const c5 = GrinderScale(
      name: 'C5',
      min: 0,
      max: 150,
      step: 1,
      notation: (clicksPerNumber: 5, clicksPerTurn: 50),
    );
    const plain = GrinderScale(name: 'K6', min: 0, max: 150, step: 1);
    final s = finer(from: 30, to: 27, clicks: 3);
    expect(
      suggestionDialLine(it, 'it', s, scale: c5),
      startsWith('da 30 (0.6.0) a 27 (0.5.2) · '),
    );
    expect(
      suggestionDialLine(it, 'it', s, scale: plain),
      startsWith('da 30 a 27 · '),
    );
  });

  test('the slope note speaks of the suggested move', () {
    List<String> notes(int? clicks) =>
        suggestionNotes(it, 'it', finer(clicks: clicks, secondsPerClick: 1.2));
    expect(notes(1), [
      'Dalle tue estrazioni: 1 scatto cambia il tempo di circa 1 s.',
    ]);
    expect(notes(6), [
      'Dalle tue estrazioni: 6 scatti cambiano il tempo di circa 7 s.',
    ]);
    expect(notes(0), isEmpty);
    expect(notes(null), isEmpty);
  });
}
