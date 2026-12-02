/// One folded token and where it came from in the raw text.
class FoldedToken {
  /// Creates a token; [start]/[end] are code-unit offsets into the raw text.
  const FoldedToken(this.text, this.start, this.end);

  /// The folded token (`[a-z0-9]+`).
  final String text;

  /// Offset of the first raw character.
  final int start;

  /// Offset after the last raw character.
  final int end;
}

const _foldPairs = <(String, String)>[
  ('a', 'àáâãäåāăą'),
  ('c', 'çćĉċč'),
  ('d', 'ďđð'),
  ('e', 'èéêëēĕėęě'),
  ('g', 'ĝğġģ'),
  ('h', 'ĥħ'),
  ('i', 'ìíîïĩīĭįı'),
  ('j', 'ĵ'),
  ('k', 'ķ'),
  ('l', 'ĺļľŀł'),
  ('n', 'ñńņňŉ'),
  ('o', 'òóôõöøōŏő'),
  ('r', 'ŕŗř'),
  ('s', 'śŝşš'),
  ('t', 'ţťŧ'),
  ('u', 'ùúûüũūŭůűų'),
  ('w', 'ŵ'),
  ('y', 'ýÿŷ'),
  ('z', 'źżž'),
  ('ss', 'ß'),
  ('ae', 'æ'),
  ('oe', 'œ'),
  ('th', 'þ'),
];

final Map<String, String> _foldTable = {
  for (final (ascii, chars) in _foldPairs)
    for (final c in chars.split('')) c: ascii,
};

bool _isAlnum(int c) => (c >= 0x30 && c <= 0x39) || (c >= 0x61 && c <= 0x7a);

/// Folds one character to `[a-z0-9]` runs, spaces for anything else, and the
/// empty string for a combining accent.
String _foldChar(String ch) {
  final out = StringBuffer();
  for (final c in ch.toLowerCase().split('')) {
    final code = c.codeUnitAt(0);
    if (code >= 0x300 && code <= 0x36f) continue;
    out.write(_foldTable[c] ?? (_isAlnum(code) ? c : ' '));
  }
  return out.toString();
}

/// Splits [raw] into folded tokens, keeping their offsets in [raw].
///
/// Lowercase, Latin-1 / Latin Extended-A letters to ASCII (à→a, ß→ss, æ→ae,
/// œ→oe, ł→l, ø→o); apostrophes and every other character separate tokens.
List<FoldedToken> foldedTokens(String raw) {
  final out = <FoldedToken>[];
  final buf = StringBuffer();
  var start = -1;
  var end = 0;
  void flush() {
    if (buf.isEmpty) return;
    out.add(FoldedToken(buf.toString(), start, end));
    buf.clear();
    start = -1;
  }

  var offset = 0;
  for (final rune in raw.runes) {
    final unit = String.fromCharCode(rune);
    final folded = _foldChar(unit);
    if (folded.isEmpty && buf.isNotEmpty) end = offset + unit.length;
    for (final c in folded.split('')) {
      if (c == ' ') {
        flush();
      } else {
        if (start < 0) start = offset;
        buf.write(c);
        end = offset + unit.length;
      }
    }
    offset += unit.length;
  }
  flush();
  return out;
}

/// Lowercase, diacritics removed, punctuation to single spaces, trimmed.
String foldText(String s) => foldedTokens(s).map((t) => t.text).join(' ');

/// The tokens of an already folded string.
List<String> tokens(String folded) =>
    folded.split(' ').where((t) => t.isNotEmpty).toList();

/// A phrase to find in label text: its folded tokens and a tag.
class TaggedPhrase<T> {
  /// Creates a phrase from already folded [words].
  const TaggedPhrase(this.words, this.tag);

  /// Folds [text] into its words.
  TaggedPhrase.of(String text, this.tag) : words = tokens(foldText(text));

  /// The folded tokens, in order.
  final List<String> words;

  /// What the phrase stands for.
  final T tag;
}

/// One phrase found in raw text.
class PhraseHit<T> {
  /// Creates a hit; [start]/[end] are code-unit offsets into the raw text.
  const PhraseHit(this.start, this.end, this.tag);

  /// Offset of the first raw character.
  final int start;

  /// Offset after the last raw character.
  final int end;

  /// The tag of the phrase.
  final T tag;
}

/// [phrases] sorted longest first, as [findPhrases] wants them.
List<TaggedPhrase<T>> longestFirst<T>(Iterable<TaggedPhrase<T>> phrases) =>
    [...phrases]..sort((a, b) => b.words.length.compareTo(a.words.length));

/// The [phrases] (longest first, see [longestFirst]) found in [raw], in text
/// order: exact folded tokens, no edit distance; at each token the first
/// phrase that matches wins and the search goes on after it.
List<PhraseHit<T>> findPhrases<T>(String raw, List<TaggedPhrase<T>> phrases) {
  final toks = foldedTokens(raw);
  final out = <PhraseHit<T>>[];
  var i = 0;
  while (i < toks.length) {
    var used = 1;
    for (final p in phrases) {
      final n = p.words.length;
      if (n == 0 || i + n > toks.length) continue;
      var same = true;
      for (var k = 0; k < n && same; k++) {
        same = toks[i + k].text == p.words[k];
      }
      if (!same) continue;
      out.add(PhraseHit(toks[i].start, toks[i + n - 1].end, p.tag));
      used = n;
      break;
    }
    i += used;
  }
  return out;
}

/// Levenshtein distance of [a] and [b], or null when it exceeds [max].
int? boundedDistance(String a, String b, int max) {
  if ((a.length - b.length).abs() > max) return null;
  if (a == b) return 0;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
    var rowMin = cur[0];
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      var v = prev[j - 1] + cost;
      if (prev[j] + 1 < v) v = prev[j] + 1;
      if (cur[j - 1] + 1 < v) v = cur[j - 1] + 1;
      cur[j] = v;
      if (v < rowMin) rowMin = v;
    }
    if (rowMin > max) return null;
    prev = cur;
  }
  return prev[b.length] <= max ? prev[b.length] : null;
}

final _lowercaseLetter = RegExp(r'\p{Ll}', unicode: true);
final _anyLetter = RegExp(r'\p{L}', unicode: true);

String _capitalize(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1).toLowerCase();

/// Trims and collapses spaces; a shouting text (no lowercase, at least four
/// letters) becomes `Capitalized Words`, keeping tokens with digits (`SL28`).
String displayCase(String s) {
  final text = s.trim().replaceAll(RegExp(r'\s+'), ' ');
  final shouting =
      !_lowercaseLetter.hasMatch(text) &&
      _anyLetter.allMatches(text).length >= 4;
  if (!shouting) return text;
  return text
      .split(' ')
      .map(
        (w) => w.contains(RegExp(r'\d'))
            ? w
            : w.split('-').map(_capitalize).join('-'),
      )
      .join(' ');
}
