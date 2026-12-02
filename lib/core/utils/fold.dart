// One folding table for every text comparison the user should not have to
// spell exactly: search fields, duplicate-name checks and the label scanner
// (features/scan/data/text_fold.dart builds its tokens on [foldForSearch]).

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
  ("'", '’‘`´'),
];

final Map<String, String> _foldTable = {
  for (final (plain, chars) in _foldPairs)
    for (final c in chars.split('')) c: plain,
};

bool _isCombiningMark(int code) => code >= 0x300 && code <= 0x36f;

/// [text] lower-cased with diacritics removed (è→e, ß→ss, æ→ae, œ→oe) and
/// typographic apostrophes (’ ‘ ` ´) written as `'`; everything else is kept.
///
/// Compare folded query and folded candidate; never display the result.
String foldForSearch(String text) {
  final out = StringBuffer();
  for (final c in text.toLowerCase().split('')) {
    if (_isCombiningMark(c.codeUnitAt(0))) continue;
    out.write(_foldTable[c] ?? c);
  }
  return out.toString();
}

/// Whether [text] contains [foldedQuery] (already passed through
/// [foldForSearch]) once [text] is folded too.
bool foldedContains(String text, String foldedQuery) =>
    foldForSearch(text).contains(foldedQuery);

/// Alphabetical order of user-visible names: [foldForSearch] first (so "Èlite"
/// sorts between "Éclair" and "Zeta", not after them), then the original
/// strings as the tie-break (a stable order for "e" and "É").
int compareFolded(String a, String b) {
  final folded = foldForSearch(a).compareTo(foldForSearch(b));
  return folded != 0 ? folded : a.compareTo(b);
}
