import '../../../core/platform/ocr_page.dart';
import '../../../core/utils/dates.dart';
import 'label_bag_words.dart' as words;
import 'scan_models.dart';
import 'text_fold.dart';

// Bag facts of a label (owner feedback 2026-12-01): the roast date next to a
// roast heading, the net weight and a price with a currency mark. Rules here,
// words in `label_bag_words.dart` (ADR-0024).

/// A roast date older than this many days is a misread, not a fresh bag.
const roastDateMaxAgeDays = 3 * 365;

/// Reads the roast date, net weight and price of [pages]; [today] is the
/// local date (a roast date is never after it).
BagFacts readBagFacts(List<OcrPage> pages, DateTime today) => BagFacts(
  roastDate: _roastDate(pages, calendarDateUtc(today)),
  weightGrams: _weight(pages),
  price: _price(pages),
);

// ---- Headings -------------------------------------------------------------

final List<(List<String>, bool)> _headings = () {
  final out = [
    for (final h in words.roastDateHeadings) (tokens(foldText(h)), true),
    for (final h in words.expiryHeadings) (tokens(foldText(h)), false),
  ]..sort((a, b) => b.$1.length.compareTo(a.$1.length));
  return out;
}();

/// Headings of [raw]: (raw offset, is it a roast heading), in line order.
List<(int, bool)> _headingsIn(String raw) {
  final toks = foldedTokens(raw);
  final out = <(int, bool)>[];
  var i = 0;
  while (i < toks.length) {
    var used = 1;
    for (final (phrase, roast) in _headings) {
      if (i + phrase.length > toks.length) continue;
      var same = true;
      for (var k = 0; k < phrase.length && same; k++) {
        same = toks[i + k].text == phrase[k];
      }
      if (!same) continue;
      out.add((toks[i].start, roast));
      used = phrase.length;
      break;
    }
    i += used;
  }
  return out;
}

// ---- Dates ----------------------------------------------------------------

final _numeric = RegExp(
  r'(?<!\d)(\d{1,2})\s?[./-]\s?(\d{1,2})\s?[./-]\s?(\d{4}|\d{2})(?!\d)',
);
final _iso = RegExp(r'(?<!\d)(\d{4})-(\d{1,2})-(\d{1,2})(?!\d)');
final _dayMonth = RegExp(
  r'(?<!\d)(\d{1,2})(?:st|nd|rd|th)?\.?\s*(\p{L}{3,})\.?,?\s*(\d{4})(?!\d)',
  unicode: true,
  caseSensitive: false,
);
final _monthDay = RegExp(
  r'(?<!\p{L})(\p{L}{3,})\.?\s*(\d{1,2})(?:st|nd|rd|th)?,?\s*(\d{4})(?!\d)',
  unicode: true,
  caseSensitive: false,
);

DateTime? _date(int y, int m, int d) {
  if (y < 100) y += 2000;
  if (m < 1 || m > 12 || d < 1) return null;
  final date = DateTime.utc(y, m, d);
  return date.month == m && date.day == d ? date : null;
}

int? _month(String word) => words.monthNames[foldText(word)];

/// Dates written in [raw] with their raw offset.
List<(int, DateTime)> _datesIn(String raw) {
  final out = <(int, DateTime)>[];
  void add(int at, DateTime? date) {
    if (date != null && !out.any((e) => e.$1 == at)) out.add((at, date));
  }

  for (final m in _iso.allMatches(raw)) {
    add(m.start, _date(_int(m[1]), _int(m[2]), _int(m[3])));
  }
  for (final m in _numeric.allMatches(raw)) {
    final a = _int(m[1]);
    final b = _int(m[2]);
    // Day first unless only month-first can be a date (US "02/23/2026").
    final usOnly = b > 12 && a <= 12;
    add(m.start, _date(_int(m[3]), usOnly ? a : b, usOnly ? b : a));
  }
  for (final m in _dayMonth.allMatches(raw)) {
    final month = _month(m[2]!);
    if (month != null) add(m.start, _date(_int(m[3]), month, _int(m[1])));
  }
  for (final m in _monthDay.allMatches(raw)) {
    final month = _month(m[1]!);
    if (month != null) add(m.start, _date(_int(m[3]), month, _int(m[2])));
  }
  return out;
}

int _int(String? s) => int.parse(s!);

bool _plausible(DateTime date, DateTime today) =>
    !date.isAfter(today) &&
    today.difference(date).inDays <= roastDateMaxAgeDays;

/// Gap between two boxes along x and y (0 when they overlap).
(double, double) _gap(OcrLine a, OcrLine b) {
  double gap(double a0, double a1, double b0, double b1) =>
      b0 > a1 ? b0 - a1 : (a0 > b1 ? a0 - b1 : 0);
  return (
    gap(a.left, a.left + a.width, b.left, b.left + b.width),
    gap(a.top, a.top + a.height, b.top, b.top + b.height),
  );
}

DateTime? _roastDate(List<OcrPage> pages, DateTime today) {
  for (final page in pages) {
    final lines = page.lines;
    final heads = [for (final l in lines) _headingsIn(l.text)];
    final dates = [for (final l in lines) _datesIn(l.text)];
    // 1. A date after a heading on its own line: the closest heading before it
    //    says what the date is ("Roasted 01/02/26 Best before 01/02/27").
    for (var i = 0; i < lines.length; i++) {
      if (heads[i].isEmpty) continue;
      for (final (at, date) in dates[i]) {
        final before = heads[i].where((h) => h.$1 <= at).lastOrNull;
        final (_, roast) = before ?? heads[i].first;
        if (roast && _plausible(date, today)) return date;
      }
    }
    // 2. A date line next to a heading-only line (a stamp: "Roasted on" above
    //    or beside "23/02/2026"); the nearest heading wins.
    DateTime? best;
    var bestGap = double.infinity;
    for (var i = 0; i < lines.length; i++) {
      if (heads[i].isNotEmpty || dates[i].isEmpty) continue;
      (bool, double)? nearest;
      for (var h = 0; h < lines.length; h++) {
        if (heads[h].isEmpty || dates[h].isNotEmpty) continue;
        final head = lines[h];
        final side = head.width < head.height ? head.width : head.height;
        final (gx, gy) = _gap(head, lines[i]);
        if (gx > 4 * side || gy > 4 * side) continue;
        if (nearest == null || gx + gy < nearest.$2) {
          nearest = (heads[h].every((e) => e.$2), gx + gy);
        }
      }
      if (nearest == null || !nearest.$1 || nearest.$2 >= bestGap) continue;
      for (final (_, date) in dates[i]) {
        if (!_plausible(date, today)) continue;
        best = date;
        bestGap = nearest.$2;
        break;
      }
    }
    if (best != null) return best;
  }
  return null;
}

// ---- Weight and price -----------------------------------------------------

final _units =
    (words.weightUnits.keys.toList()..sort((a, b) => b.length - a.length))
        .map(RegExp.escape)
        .join('|');
final _weightRe = RegExp(
  '(?<![\\d.,])(\\d+(?:[.,]\\d+)?)\\s?($_units)\\.?(?!\\p{L})',
  unicode: true,
  caseSensitive: false,
);

double? _decimal(String s) => double.tryParse(s.replaceAll(',', '.'));

int? _weight(List<OcrPage> pages) {
  int? metric;
  int? imperial;
  for (final page in pages) {
    for (final line in page.lines) {
      for (final m in _weightRe.allMatches(line.text)) {
        final value = _decimal(m[1]!);
        final unit = words.weightUnits[m[2]!.toLowerCase()];
        if (value == null || unit == null) continue;
        final grams = (value * unit).round();
        if (grams < words.bagGramsRange.min ||
            grams > words.bagGramsRange.max) {
          continue;
        }
        if (unit == words.weightUnits['oz']) {
          if (imperial == null || grams > imperial) imperial = grams;
        } else if (metric == null || grams > metric) {
          metric = grams;
        }
      }
    }
  }
  return metric ?? imperial;
}

final _marks = words.currencyMarks.map(RegExp.escape).join('|');
final _priceRe = RegExp(
  '(?:(?<!\\p{L})(?:$_marks)\\s?(\\d{1,4}[.,]\\d{2})(?!\\d))'
  '|(?:(?<![\\d.,])(\\d{1,4}[.,]\\d{2})\\s?(?:$_marks)(?!\\p{L}))',
  unicode: true,
  caseSensitive: false,
);

double? _price(List<OcrPage> pages) {
  for (final page in pages) {
    for (final line in page.lines) {
      final m = _priceRe.firstMatch(line.text);
      final value = m == null ? null : _decimal(m[1] ?? m[2]!);
      if (value != null && value > 0) return value;
    }
  }
  return null;
}
