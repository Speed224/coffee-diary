import '../../../core/platform/ocr_page.dart';
import 'label_layout.dart';
import 'label_lexicon.dart';
import 'label_match.dart';
import 'scan_models.dart';
import 'scan_scores.dart';
import 'text_fold.dart';

final _urlRe = RegExp(
  r'(?:https?://|www\.)\S+|\b[a-z0-9-]+(?:\.[a-z0-9-]+)*\.(?:com|it|net|org|coffee|cafe|shop|de|fr|es|pt|co|io|uk|eu|ch|at|nl|be|br|us|store|bio)\b(?:/\S*)?',
  caseSensitive: false,
);
final _emailRe = RegExp(r'[\w.+-]+@[\w-]+(?:\.[\w-]+)+');
final _handleRe = RegExp(r'(?<![\w.])@[\w.]{3,}');
final _weightRe = RegExp(
  r'\b\d+(?:[.,]\d+)?\s?(?:g|gr|kg|oz|lb|lbs|ml|cl)\b',
  caseSensitive: false,
);
final _altitudeRe = RegExp(
  r'\b\d{3,4}(?:\s?[-–]\s?\d{3,4})?\s?(?:m|mt|mts|msl|masl|msnm|mslm|mamsl)\b',
  caseSensitive: false,
);
final _dateRe = RegExp(
  r'\b\d{1,2}[./-]\d{1,2}[./-]\d{2,4}\b|\b\d{4}-\d{2}-\d{2}\b|\b\d{1,2}[./]\d{4}\b',
);
final _letterRe = RegExp(r'\p{L}', unicode: true);
final _digitRe = RegExp(r'\d');
final _freeMail = {'gmail', 'hotmail', 'outlook', 'yahoo', 'icloud', 'libero'};

/// [raw] without e-mails, web addresses, handles, weights, altitudes, dates.
String stripNoisePatterns(String raw) => raw
    .replaceAll(_emailRe, ' ')
    .replaceAll(_urlRe, ' ')
    .replaceAll(_handleRe, ' ')
    .replaceAll(_weightRe, ' ')
    .replaceAll(_altitudeRe, ' ')
    .replaceAll(_dateRe, ' ');

/// Whether [raw] carries no text worth reading: fewer than 3 letters, mostly
/// digits, or only weights, altitudes, dates, web addresses and handles.
bool isNoise(String raw) {
  final rest = stripNoisePatterns(raw);
  final letters = _letterRe.allMatches(rest).length;
  final digits = _digitRe.allMatches(rest).length;
  return letters < 3 || digits * 2 >= letters + digits;
}

/// A line of a page with everything the parser derives once per line.
class ScanLine {
  /// Creates a prepared line.
  ScanLine({
    required this.page,
    required this.index,
    required this.ocr,
    required this.tokens,
    required this.noise,
    this.context,
    this.headingOnly = false,
    this.restRaw = '',
  });

  /// Page number (0 = front).
  final int page;

  /// Index in the page.
  final int index;

  /// The recognized line.
  final OcrLine ocr;

  /// Folded tokens of the whole line.
  final List<FoldedToken> tokens;

  /// Whether the line is skipped (weights, dates, …).
  final bool noise;

  /// The field announced by a heading on this line or above it, or listed
  /// by the line.
  final ScanField? context;

  /// The line is just a heading ("Notes"); its field goes to the next line.
  final bool headingOnly;

  /// What follows the heading (the whole line when the context is inherited).
  final String restRaw;

  /// Trimmed original text.
  String get raw => ocr.text.trim();

  /// Folded token strings.
  List<String> get words => [for (final t in tokens) t.text];

  /// Stable id of the line across pages.
  int get id => page * 100000 + index;
}

final _headingGapRe = RegExp(r'^[\s:\-–—|=.]+');

/// Prepares [page]: noise, headings and the context each line inherits from
/// a heading (by layout, [headingValues]) or from being a list
/// ([listField]).
List<ScanLine> prepareLines(int pageNo, OcrPage page, LabelLexicon lex) {
  final count = page.lines.length;
  final tokens = <List<FoldedToken>>[];
  final noise = <bool>[];
  final headings = <int, (Heading, String)>{};
  for (var i = 0; i < count; i++) {
    final raw = page.lines[i].text.trim();
    final toks = foldedTokens(raw);
    final words = [for (final t in toks) t.text];
    tokens.add(toks);
    noise.add(toks.isEmpty || (isNoise(raw) && !lex.hasExact(words.join())));
    if (noise[i]) continue;
    final heading = headingAt(lex, words);
    if (heading == null) continue;
    final from = toks[heading.tokenCount - 1].end;
    headings[i] = (
      heading,
      raw.substring(from).replaceFirst(_headingGapRe, '').trim(),
    );
  }
  final inherited = <int, ScanField>{};
  for (final MapEntry(key: i, value: (heading, rest)) in headings.entries) {
    if (_hasText.hasMatch(rest)) continue;
    bool sameField(int j) => matchSpans(lex, [
      for (final t in tokens[j]) t.text,
    ]).any((s) => s.entries.any((e) => e.field == heading.field));
    final at = headingValues(page.lines, i, headings.keys.toSet(), sameField);
    for (final v in at) {
      inherited.putIfAbsent(v, () => heading.field);
    }
  }
  return [
    for (var i = 0; i < count; i++)
      _line(pageNo, i, page.lines[i], tokens[i], noise[i], headings[i], () {
        final raw = page.lines[i].text.trim();
        return inherited[i] ??
            listField(lex, raw, [for (final t in tokens[i]) t.text]);
      }),
  ];
}

final _hasText = RegExp(r'[\p{L}\d]', unicode: true);

ScanLine _line(
  int pageNo,
  int i,
  OcrLine ocr,
  List<FoldedToken> tokens,
  bool noise,
  (Heading, String)? heading,
  ScanField? Function() context,
) {
  if (noise) {
    return ScanLine(
      page: pageNo,
      index: i,
      ocr: ocr,
      tokens: tokens,
      noise: true,
    );
  }
  if (heading != null) {
    final (h, rest) = heading;
    final empty = !_hasText.hasMatch(rest);
    return ScanLine(
      page: pageNo,
      index: i,
      ocr: ocr,
      tokens: tokens,
      noise: false,
      context: h.field,
      headingOnly: empty,
      restRaw: empty ? '' : rest,
    );
  }
  final ctx = context();
  return ScanLine(
    page: pageNo,
    index: i,
    ocr: ocr,
    tokens: tokens,
    noise: false,
    context: ctx,
    restRaw: ctx == null ? '' : ocr.text.trim(),
  );
}

String _capitalizeWords(String s) => s
    .split(RegExp(r'[-_.\s]+'))
    .where((w) => w.isNotEmpty)
    .map((w) => w[0].toUpperCase() + w.substring(1))
    .join(' ');

/// A roaster name guessed from a web domain, e-mail or handle in [raw].
String? webRoasterName(String raw) {
  String? fromHost(String host) {
    final parts = host.toLowerCase().split('.').where((p) => p.isNotEmpty);
    final list = parts.toList();
    if (list.length < 2) return null;
    final name = list[list.length - 2];
    if (_freeMail.contains(name) || name.length < 3) return null;
    return _capitalizeWords(name);
  }

  final email = _emailRe.firstMatch(raw);
  if (email != null) {
    final name = fromHost(email.group(0)!.split('@').last);
    if (name != null) return name;
  }
  final url = _urlRe.firstMatch(raw);
  if (url != null) {
    final host = url
        .group(0)!
        .replaceFirst(RegExp(r'^https?://', caseSensitive: false), '')
        .split('/')
        .first;
    final name = fromHost(host.replaceFirst(RegExp('^www\\.'), ''));
    if (name != null) return name;
  }
  final handle = _handleRe.firstMatch(raw);
  if (handle != null) {
    final name = handle.group(0)!.substring(1);
    if (name.length >= 3) return _capitalizeWords(name);
  }
  return null;
}

/// A text suggestion of [field], in display case.
ScanSuggestion textSuggestion(ScanField field, String text, double score) =>
    ScanSuggestion(field: field, text: displayCase(text), score: score);

bool _adjacent(ScanLine a, ScanLine b) {
  final ha = a.ocr.height;
  final hb = b.ocr.height;
  final tall = ha > hb ? ha : hb;
  final gap = b.ocr.top - (a.ocr.top + ha);
  final left = a.ocr.left > b.ocr.left ? a.ocr.left : b.ocr.left;
  final aRight = a.ocr.left + a.ocr.width;
  final bRight = b.ocr.left + b.ocr.width;
  final right = aRight < bRight ? aRight : bRight;
  final narrow = a.ocr.width < b.ocr.width ? a.ocr.width : b.ocr.width;
  return b.index == a.index + 1 &&
      gap < ha &&
      (ha - hb).abs() <= 0.2 * tall &&
      narrow > 0 &&
      right - left > 0.5 * narrow;
}

final _wordOfThree = RegExp(r'\p{L}{3}', unicode: true);

bool _nameShape(String text) =>
    text.length >= 3 &&
    _wordOfThree.hasMatch(text) &&
    text.length <= 40 &&
    text.split(RegExp(r'\s+')).length <= 6;

/// Name guesses from the front page: each [eligible] line, and runs of up to
/// three vertically adjacent lines of the same size, offered joined too.
List<ScanSuggestion> nameGuesses(List<ScanLine> eligible, double maxHeight) {
  if (eligible.isEmpty || maxHeight <= 0) return const [];
  double score(double h) =>
      ScanScores.nameBase + ScanScores.nameSize * (h / maxHeight).clamp(0, 1);
  final out = <ScanSuggestion>[];
  for (var i = 0; i < eligible.length; i++) {
    final first = eligible[i];
    if (_nameShape(first.raw)) {
      out.add(
        textSuggestion(ScanField.name, first.raw, score(first.ocr.height)),
      );
    }
    var run = first;
    var text = first.raw;
    var height = first.ocr.height;
    for (var j = i + 1; j < eligible.length && j < i + 3; j++) {
      if (!_adjacent(run, eligible[j])) break;
      run = eligible[j];
      text = '$text ${run.raw}';
      if (run.ocr.height > height) height = run.ocr.height;
      if (_nameShape(text)) {
        out.add(textSuggestion(ScanField.name, text, score(height)));
      }
    }
  }
  return out;
}
