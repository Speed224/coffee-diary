import '../../../core/platform/ocr_page.dart';
import 'label_keywords.dart' as words;
import 'label_lexicon.dart';
import 'label_match.dart';
import 'scan_models.dart';
import 'scan_scores.dart';
import 'text_fold.dart';

// Layout rules of the label parser (ADR-0024): where a heading's value is,
// list splitting, and which lines are too unreliable to be a name.

String _charClass(List<String> chars) =>
    chars.map((c) => RegExp.escape(c)).join().replaceAll('-', r'\-');

final _pieceSplit = RegExp(
  '\\s*(?:[${_charClass(words.listSeparators)}]'
  '|\\s?[${_charClass(words.spacedListSeparators)}](?=\\s)'
  '|\\s(?:${words.listWords.map(RegExp.escape).join('|')})\\s)\\s*',
  caseSensitive: false,
);

/// The non-empty values of a list line ("Apple, Lime . Plum").
List<String> splitPieces(String raw) => [
  for (final p in raw.split(_pieceSplit))
    if (p.trim().isNotEmpty) p.trim(),
];

/// A line written sideways (a stamp, a side label): its box is taller than
/// wide, so its height is not a text size.
bool isVertical(OcrLine l) => l.text.trim().length > 1 && l.width < l.height;

/// Whether the engine doubts the line (logos, script fonts).
bool isLowConfidence(OcrLine l) =>
    (l.confidence ?? 1) < ScanScores.lowConfidence;

/// Whether [b] sits right below [a], sharing some of its width.
bool isBelow(OcrLine a, OcrLine b) {
  final tall = a.height > b.height ? a.height : b.height;
  final gap = b.top - (a.top + a.height);
  return b.top > a.top + a.height / 2 && gap <= 1.5 * tall && _overlapX(a, b);
}

bool _overlapX(OcrLine a, OcrLine b) {
  final left = a.left > b.left ? a.left : b.left;
  final aRight = a.left + a.width;
  final bRight = b.left + b.width;
  return (aRight < bRight ? aRight : bRight) > left;
}

/// Whether [b] is on the row of [a], to its right and close.
bool isRightOf(OcrLine a, OcrLine b) {
  final tall = a.height > b.height ? a.height : b.height;
  final centerA = a.top + a.height / 2;
  final centerB = b.top + b.height / 2;
  final gap = b.left - (a.left + a.width);
  return (centerA - centerB).abs() <= tall / 2 && gap > -0.01;
}

/// Indexes of the lines a heading-only line at [h] applies to: the value
/// beside it on the same row, else the line below it in its column and the
/// lines that continue that list: after a trailing separator ("Rum,
/// Gianduia," / "Mandorla") or naming another value of the field
/// ([sameField], "Colombia …" / "Peru …"). [headings] holds the indexes of
/// all heading lines; they are never values.
List<int> headingValues(
  List<OcrLine> lines,
  int h,
  Set<int> headings,
  bool Function(int) sameField,
) {
  final head = lines[h];
  int? nearest(bool Function(OcrLine) where, double Function(OcrLine) by) {
    int? best;
    for (var i = 0; i < lines.length; i++) {
      if (i == h || !where(lines[i])) continue;
      if (best == null || by(lines[i]) < by(lines[best])) best = i;
    }
    return best;
  }

  final beside = nearest((l) => isRightOf(head, l), (l) => l.left);
  if (beside != null &&
      !headings.contains(beside) &&
      lines[beside].left - (head.left + head.width) <= 3 * head.height) {
    return [beside];
  }
  final out = <int>[];
  var from = head;
  for (var n = 0; n < 6; n++) {
    final next = nearest((l) => isBelow(from, l), (l) => l.top);
    if (next == null || headings.contains(next)) break;
    if (n > 0 && !_endsList(from.text) && !sameField(next)) break;
    out.add(next);
    from = lines[next];
  }
  return out;
}

bool _endsList(String text) {
  final t = text.trimRight();
  return t.isNotEmpty && words.listSeparators.contains(t[t.length - 1]);
}

/// The kind a header-less line lists ("Apple · Pineapple · Lime"): at least
/// two catalog values of one [LabelLexicon.needsContext] kind and nothing
/// of another, in most of its pieces (or covering a line with no separator).
ScanField? listField(LabelLexicon lex, String raw, List<String> tokens) {
  final spans = matchSpans(lex, tokens);
  if (spans.length < 2) return null;
  final fields = {
    for (final s in spans)
      for (final e in s.entries) e.field,
  };
  if (fields.length != 1 || !lex.needsContext.contains(fields.single)) {
    return null;
  }
  final pieces = splitPieces(raw);
  if (pieces.length < 2) {
    final covered = {
      for (final s in spans)
        for (var i = s.start; i < s.end; i++) i,
      ...coveredBy(tokens, lex.boilerplate),
    };
    return covered.length >= tokens.length ? fields.single : null;
  }
  final hit = pieces.where(
    (p) =>
        matchSpans(lex, [for (final t in foldedTokens(p)) t.text]).isNotEmpty,
  );
  return hit.length * 2 > pieces.length ? fields.single : null;
}
