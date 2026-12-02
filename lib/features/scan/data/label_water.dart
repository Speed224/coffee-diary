import 'dart:math';

import '../../../core/equipment/water_params.dart';
import '../../../core/platform/ocr_page.dart';
import 'label_layout.dart';
import 'label_water_words.dart' as words;
import 'text_fold.dart';

// Water label reading (ADR-0039, spec r4-waters §3.2): value names and
// chemical formulas, the first number after them (skipping temperatures),
// else a number-only box on the same row. Pure Dart; words are data in
// `label_water_words.dart`.

/// One value read from a label.
class WaterReading {
  /// Creates a reading.
  const WaterReading(this.value, {this.below = false});

  /// The value, rounded to the param's decimals.
  final double value;

  /// True for "< value" (a bound: the label says less than this).
  final bool below;

  @override
  bool operator ==(Object other) =>
      other is WaterReading && other.value == value && other.below == below;

  @override
  int get hashCode => Object.hash(value, below);

  @override
  String toString() => '${below ? '< ' : ''}$value';
}

/// What a water label says.
class WaterLabelScan {
  /// Creates a scan.
  const WaterLabelScan({required this.readings, required this.lines});

  /// The values read, by param.
  final Map<WaterParam, WaterReading> readings;

  /// Every line read, page by page (for "All text read").
  final List<String> lines;
}

/// Reads the analysis values of [pages] (front first). Synchronous: a few
/// regular expressions per line.
WaterLabelScan readWaterLabel(List<OcrPage> pages) {
  final readings = <WaterParam, WaterReading>{};
  for (final page in pages) {
    final lines = [
      for (final l in page.lines)
        OcrLine(
          text: _normalize(l.text),
          left: l.left,
          top: l.top,
          width: l.width,
          height: l.height,
          confidence: l.confidence,
        ),
    ];
    final hits = [for (final l in lines) _hitsIn(l.text)];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].text;
      for (var h = 0; h < hits[i].length; h++) {
        final hit = hits[i][h];
        if (readings.containsKey(hit.tag)) continue;
        final last = h == hits[i].length - 1;
        final end = last ? line.length : hits[i][h + 1].start;
        var found = _valueIn(line.substring(hit.end, end), hit.tag);
        if (found == null && last) {
          final row = _rowValue(lines, hits, i);
          if (row != null) found = _valueIn(row, hit.tag);
        }
        if (found case _Value(:final value, :final below)) {
          final reading = _plausible(hit.tag, value, below);
          if (reading != null) readings[hit.tag] = reading;
        }
      }
    }
  }
  return WaterLabelScan(
    readings: readings,
    lines: [
      for (final p in pages)
        for (final l in p.lines)
          if (l.text.trim().isNotEmpty) l.text.trim(),
    ],
  );
}

// ---- Rule 1: normalize ----------------------------------------------------

const _sub = '₀₁₂₃₄₅₆₇₈₉';
const _sup = '⁰¹²³⁴⁵⁶⁷⁸⁹';
final Map<String, String> _ascii = {
  for (var d = 0; d < 10; d++) ...{_sub[d]: '$d', _sup[d]: '$d'},
  '⁺': '+',
  '⁻': '-',
  '−': '-',
};

/// Sub/superscript digits and signs to ASCII, one code unit each (offsets
/// are kept).
String _normalize(String s) => s.split('').map((c) => _ascii[c] ?? c).join();

// ---- Rules 2 and 3: hits ----------------------------------------------------

final List<TaggedPhrase<WaterParam>> _names = longestFirst([
  for (final MapEntry(key: p, value: names) in words.waterNames.entries)
    for (final n in names) TaggedPhrase.of(n, p),
]);

final Map<String, WaterParam> _formulaParam = {
  for (final MapEntry(key: p, value: fs) in words.waterFormulas.entries)
    for (final f in fs) f.toLowerCase(): p,
};

final RegExp _formulaRe = () {
  final all = _formulaParam.keys.toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  return RegExp(
    '(?<![\\p{L}\\d])(?:${all.map(RegExp.escape).join('|')})(?![\\p{L}\\d])',
    unicode: true,
    caseSensitive: false,
  );
}();

final _absorbGap = RegExp(r'^[\s()]*$');
final _standalone = RegExp(r'[\d+\-]');

/// The name and formula hits of [line], in text order.
List<PhraseHit<WaterParam>> _hitsIn(String line) {
  final formulas = [
    for (final m in _formulaRe.allMatches(line))
      PhraseHit(m.start, m.end, _formulaParam[m[0]!.toLowerCase()]!),
  ];
  final absorbed = <PhraseHit<WaterParam>>{};
  final out = <PhraseHit<WaterParam>>[];
  for (final name in findPhrases(line, _names)) {
    final f = formulas
        .where((f) => f.start >= name.end && !absorbed.contains(f))
        .firstOrNull;
    if (f != null &&
        f.tag == name.tag &&
        _absorbGap.hasMatch(line.substring(name.end, f.start))) {
      absorbed.add(f);
      out.add(PhraseHit(name.start, f.end, name.tag));
    } else {
      out.add(name);
    }
  }
  for (final f in formulas) {
    if (absorbed.contains(f)) continue;
    if (!_standalone.hasMatch(line.substring(f.start, f.end))) continue;
    if (out.any((h) => f.start < h.end && h.start < f.end)) continue;
    out.add(f);
  }
  return out..sort((a, b) => a.start.compareTo(b.start));
}

// ---- Rules 4 and 6: the value ----------------------------------------------

sealed class _Found {
  const _Found();
}

class _Value extends _Found {
  const _Value(this.value, {required this.below});
  final double value;
  final bool below;
}

class _Absent extends _Found {
  const _Absent();
}

final _number = RegExp(
  r'(?<![\p{L}\d.,])(\d+(?:\.\d{3})+,\d+|\d+(?:[.,]\d+)?)(?![\d])',
  unicode: true,
);
final _thousands = RegExp(r'^[1-9]\d{0,2}\.\d{3}$');
final _thousandsDecimal = RegExp(r'^\d+(?:\.\d{3})+,\d+$');

/// A lone `c` / `oc` / `0c` / `ºc` after a number: a temperature whose
/// degree sign the OCR dropped or misread (or printed as `º`, U+00BA).
final _bareCelsius = RegExp(r'^[o0º]?c(?![\p{L}\d])', unicode: true);

final List<TaggedPhrase<bool>> _absent = longestFirst([
  for (final w in words.absentWords) TaggedPhrase.of(w, true),
]);

/// Unit words of every unit except [own].
List<String> _foreignUnits(WaterUnit own) => [
  for (final MapEntry(key: u, value: ws) in words.unitWords.entries)
    if (u != own) ...ws,
];

final Map<WaterUnit, List<String>> _foreign = {
  for (final u in WaterUnit.values) u: _foreignUnits(u),
};

/// The value of [param] in [text]: the first number followed by nothing or by
/// one of the param's unit words (a number followed by another unit, a
/// temperature or another non-value unit is skipped), optionally after a
/// below word; an absent word before it means none.
_Found? _valueIn(String text, WaterParam param) {
  var from = 0;
  final own = words.unitWords[param.unit] ?? const <String>[];
  for (final m in _number.allMatches(text)) {
    final after = text.substring(m.end).trimLeft().toLowerCase();
    if (!own.any(after.startsWith) &&
        (words.otherUnits.any(after.startsWith) ||
            _bareCelsius.hasMatch(after) ||
            _foreign[param.unit]!.any(after.startsWith))) {
      from = m.end;
      continue;
    }
    if (findPhrases(text.substring(0, m.start), _absent).isNotEmpty) {
      return const _Absent();
    }
    final before = text.substring(from, m.start).trimRight().toLowerCase();
    final below = words.belowWords.any(before.endsWith);
    final value = _parse(m[1]!);
    return value == null ? null : _Value(value, below: below);
  }
  return findPhrases(text, _absent).isNotEmpty ? const _Absent() : null;
}

/// `,` is a decimal separator; `.` too, except as thousands (`1.250`,
/// `1.250,5`). Null when the number is not finite (a 400-digit OCR run).
double? _parse(String s) {
  final v = _thousandsDecimal.hasMatch(s)
      ? double.tryParse(s.replaceAll('.', '').replaceAll(',', '.'))
      : _thousands.hasMatch(s)
      ? double.tryParse(s.replaceAll('.', ''))
      : double.tryParse(s.replaceAll(',', '.'));
  return v != null && v.isFinite ? v : null;
}

// ---- Rule 5: same row --------------------------------------------------------

/// The text of the nearest line right of line [i], on its row, that has no
/// hit of its own; null when there is none.
String? _rowValue(
  List<OcrLine> lines,
  List<List<PhraseHit<WaterParam>>> hits,
  int i,
) {
  int? best;
  for (var j = 0; j < lines.length; j++) {
    if (j == i || hits[j].isNotEmpty || !isRightOf(lines[i], lines[j])) {
      continue;
    }
    if (best == null || lines[j].left < lines[best].left) best = j;
  }
  return best == null ? null : lines[best].text;
}

// ---- Rule 7: plausible ---------------------------------------------------------

/// [value] rounded to [p]'s decimals (half up), or null outside its range.
WaterReading? _plausible(WaterParam p, double value, bool below) {
  if (!value.isFinite) return null;
  final scale = pow(10, p.decimals);
  final rounded = (value * scale).round() / scale;
  try {
    checkWaterValues({p: rounded});
  } on ArgumentError {
    return null;
  }
  return WaterReading(rounded, below: below);
}
