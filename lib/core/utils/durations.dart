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

final RegExp _plainSeconds = RegExp(r'^\d{1,9}$');
final RegExp _clock = RegExp(r'^(\d{1,3}):(\d{1,2})(?::(\d{1,2}))?$');

/// Parses `ss` (a plain number is seconds), `m:ss` or `h:mm:ss`.
///
/// After a colon, minutes and seconds must be below 60. Returns null on
/// anything else, negatives included.
Duration? parseBrewDuration(String text) {
  final t = text.trim();
  if (_plainSeconds.hasMatch(t)) return Duration(seconds: int.parse(t));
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
