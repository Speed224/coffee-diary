/// Formats [d] as `m:ss`, or `h:mm:ss` from one hour; seconds rounded down.
String formatBrewDuration(Duration d) {
  final total = d.inSeconds < 0 ? 0 : d.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  final ss = s.toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$ss';
  return '$m:$ss';
}

/// Most digits a time typed without separators may have (`hhmmss`).
const int maxDurationDigits = 6;

final RegExp _digits = RegExp(r'^\d+$');
final RegExp _clock = RegExp(r'^(\d{1,3}):(\d{1,2})(?::(\d{1,2}))?$');

/// Lays out [digits] like a stopwatch entry: the last two are seconds, the two
/// before are minutes, the rest hours (`316` -> `3:16`, `10000` -> `1:00:00`).
///
/// One or two digits stay as typed (seconds). Leading zeros of the minutes and
/// hours are dropped (`0030` -> `0:30`). Expects digits only.
String formatDurationDigits(String digits) {
  if (digits.length <= 2) return digits;
  final ss = digits.substring(digits.length - 2);
  final rest = digits.substring(0, digits.length - 2);
  if (rest.length <= 2) return '${int.parse(rest)}:$ss';
  final mm = rest.substring(rest.length - 2);
  final hours = int.parse(rest.substring(0, rest.length - 2));
  if (hours == 0) return '${int.parse(mm)}:$ss';
  return '$hours:$mm:$ss';
}

/// Parses a typed time: `m:ss`, `h:mm:ss`, or digits only.
///
/// Digits only are read like a stopwatch entry ([formatDurationDigits]): one or
/// two digits are seconds, `316` is 3:16, `10000` is 1:00:00; more than
/// [maxDurationDigits] digits are null. After a colon, minutes and seconds
/// must be below 60. Returns null on anything else, negatives included.
Duration? parseBrewDuration(String text) {
  final t = text.trim();
  if (_digits.hasMatch(t)) {
    if (t.length <= 2) return Duration(seconds: int.parse(t));
    if (t.length > maxDurationDigits) return null;
    return parseBrewDuration(formatDurationDigits(t));
  }
  final match = _clock.firstMatch(t);
  if (match == null) return null;
  final a = int.parse(match.group(1)!);
  final b = int.parse(match.group(2)!);
  final c = match.group(3);
  final hours = c == null ? 0 : a;
  final minutes = c == null ? a : b;
  final seconds = c == null ? b : int.parse(c);
  if (seconds >= 60 || (c != null && minutes >= 60)) return null;
  return Duration(hours: hours, minutes: minutes, seconds: seconds);
}
