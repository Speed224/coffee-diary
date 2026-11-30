/// The UTF-8 byte order mark spreadsheets use to detect the encoding.
const String csvBom = '﻿';

/// One CSV record (RFC 4180): cells joined by commas, quoted when they hold a
/// comma, a quote, a line break or leading/trailing spaces; `null` is empty;
/// ends with CRLF. Cells are written as given: pass text through [csvText] and
/// numbers through [csvNumber] first.
String encodeCsvRow(List<String?> cells) =>
    '${cells.map(_quoted).join(',')}\r\n';

String _quoted(String? cell) {
  if (cell == null || cell.isEmpty) return '';
  final needsQuotes =
      cell.contains(RegExp(r'[,"\r\n]')) ||
      cell.startsWith(' ') ||
      cell.endsWith(' ');
  return needsQuotes ? '"${cell.replaceAll('"', '""')}"' : cell;
}

/// A text cell made safe for spreadsheets: one starting with `=`, `+`, `-`,
/// `@`, a tab or a carriage return gets a leading `'` so it is never read as
/// a formula (ADR-0018). Numbers must not pass through here.
String? csvText(String? text) {
  if (text == null || text.isEmpty) return text;
  return '=+-@\t\r'.contains(text[0]) ? "'$text" : text;
}

/// A number as plain text, independent of the locale: `.` separator, no
/// exponent, at most [decimals] decimals, trailing zeros dropped (18.0 gives
/// `18`, 16.666 gives `16.7`). `null` and non-finite give an empty cell.
String csvNumber(num? v, {int decimals = 1}) {
  if (v == null || !v.isFinite) return '';
  final value = v.toDouble();
  var text = value.abs() >= 1e21
      ? BigInt.from(value).toString()
      : value.toStringAsFixed(decimals);
  if (text.contains('.')) {
    text = text.replaceFirst(RegExp(r'\.?0+$'), '');
  }
  return text == '-0' ? '0' : text;
}

/// `yyyy-MM-dd HH:mm` of [utc] in the local time zone.
String csvDateTime(DateTime utc) {
  final t = utc.toLocal();
  return '${csvDate(t)} ${_two(t.hour)}:${_two(t.minute)}';
}

/// `yyyy-MM-dd` of a date-only value, without any zone shift.
String csvDate(DateTime dateOnly) =>
    '${dateOnly.year.toString().padLeft(4, '0')}-'
    '${_two(dateOnly.month)}-${_two(dateOnly.day)}';

String _two(int n) => n.toString().padLeft(2, '0');
