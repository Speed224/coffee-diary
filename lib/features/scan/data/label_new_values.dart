import 'label_lexicon.dart';
import 'label_match.dart';
import 'label_text_fields.dart';
import 'scan_models.dart';
import 'scan_scores.dart';
import 'text_fold.dart';

final _letter = RegExp(r'\p{L}', unicode: true);

/// Unknown values next to a field word ("Notes: jammy"): "new value" chips.
///
/// [piece] is one part of the line after the heading of [ctx], [toks] its
/// folded tokens and [used] the token indexes already explained by catalog
/// matches. A piece nothing matched is offered whole; a partly matched piece
/// only when the field redirects unknown values elsewhere (origin → region),
/// and then just the leftover words. Fillers ("of", "di") and boilerplate are
/// dropped; the result is 2–30 characters with at least two letters.
List<ScanSuggestion> newValueGuesses(
  LabelLexicon lexicon,
  ScanField ctx,
  String piece,
  List<FoldedToken> toks,
  Set<int> used,
) {
  final target = lexicon.newValueTarget[ctx] ?? ctx;
  final runs = <List<int>>[];
  if (used.isEmpty) {
    runs.add([for (var i = 0; i < toks.length; i++) i]);
  } else if (target != ctx) {
    var run = <int>[];
    for (var i = 0; i < toks.length; i++) {
      if (used.contains(i)) {
        if (run.isNotEmpty) runs.add(run);
        run = [];
      } else {
        run.add(i);
      }
    }
    if (run.isNotEmpty) runs.add(run);
  }
  final out = <ScanSuggestion>[];
  for (final run in runs) {
    final words = [for (final i in run) toks[i].text];
    var from = 0;
    for (var moved = true; moved && from < run.length;) {
      moved = false;
      for (final f in lexicon.fillers) {
        if (f.tokens.length < run.length - from &&
            findRun(words.sublist(from), f.tokens, 0) == 0) {
          from += f.tokens.length;
          moved = true;
          break;
        }
      }
    }
    if (from >= run.length) continue;
    final kept = run.sublist(from);
    final keptWords = [for (final i in kept) toks[i].text];
    if (coveredBy(keptWords, lexicon.boilerplate).length == keptWords.length) {
      continue;
    }
    final text = piece.substring(toks[kept.first].start, toks[kept.last].end);
    if (text.length < 2 ||
        text.length > 30 ||
        _letter.allMatches(text).length < 2 ||
        isNoise(text)) {
      continue;
    }
    out.add(
      ScanSuggestion(
        field: target,
        text: displayCase(text),
        score: ScanScores.newValue,
      ),
    );
  }
  return out;
}
