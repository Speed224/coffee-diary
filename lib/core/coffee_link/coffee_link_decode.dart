part of 'coffee_link.dart';

const int _maxTextChars = 200;
const int _maxListEntries = 10;
final RegExp _altitudePattern = RegExp(r'^(\d{1,5})(?:-(\d{1,5}))?$');
final RegExp _originKeyPattern = RegExp(r'^[A-Za-z]{2}$');
final RegExp _digits = RegExp(r'^\d+$');
final RegExp _hexPair = RegExp(r'^[0-9A-Fa-f]{2}$');

/// Reads [url]; never throws.
CoffeeLinkResult decodeCoffeeLink(String url) {
  try {
    return _decode(url);
  } on FormatException {
    return const CoffeeLinkInvalid();
  }
}

CoffeeLinkResult _decode(String url) {
  if (url.length > maxCoffeeLinkLength) return const CoffeeLinkInvalid();
  final uri = Uri.tryParse(url);
  final hash = url.indexOf('#');
  if (uri == null ||
      hash < 0 ||
      uri.scheme != 'https' ||
      uri.host != 'speed224.dev' ||
      (uri.path != '/coffee-diary/c/' && uri.path != '/coffee-diary/c')) {
    return const CoffeeLinkInvalid();
  }
  final fields = url.substring(hash + 1).split('~');
  final version = fields.first;
  if (!_digits.hasMatch(version)) return const CoffeeLinkInvalid();
  final number = BigInt.parse(version);
  if (number == BigInt.zero) return const CoffeeLinkInvalid();
  if (number > BigInt.from(coffeeLinkVersion)) return const CoffeeLinkTooNew();

  String? at(int i) => i < fields.length ? fields[i] : null;
  var partial = false;

  String? textAt(int i) {
    final raw = at(i);
    if (raw == null || raw.isEmpty) return null;
    final value = _decodeText(raw);
    if (value == null) partial = true;
    return value == null || value.isEmpty ? null : value;
  }

  CoffeeLinkValue? valueOf(String raw, {bool origin = false}) {
    if (raw.isEmpty) return null;
    if (raw.startsWith('*')) {
      final label = _decodeText(raw.substring(1));
      if (label == null) partial = true;
      return label == null || label.isEmpty
          ? null
          : CoffeeLinkValue.custom(label);
    }
    final ok = origin
        ? _originKeyPattern.hasMatch(raw)
        : _keyPattern.hasMatch(raw);
    if (!ok) {
      partial = true;
      return null;
    }
    return CoffeeLinkValue.builtIn(origin ? raw.toUpperCase() : raw);
  }

  CoffeeLinkValue? valueAt(int i, {bool origin = false}) {
    final raw = at(i);
    return raw == null ? null : valueOf(raw, origin: origin);
  }

  List<CoffeeLinkValue> listAt(int i) {
    final raw = at(i);
    if (raw == null || raw.isEmpty) return const [];
    final out = <CoffeeLinkValue>[];
    final seen = <String>{};
    for (final entry in raw.split(',')) {
      if (out.length == _maxListEntries) {
        partial = true; // more values than a list keeps: the rest is dropped
        break;
      }
      final item = valueOf(entry);
      if (item == null) continue;
      final id = item.key != null
          ? 'k${item.key}'
          : 'l${foldForSearch(item.label!)}';
      if (seen.add(id)) out.add(item);
    }
    return out;
  }

  final nameRaw = at(1);
  final name = nameRaw == null ? null : _decodeText(nameRaw);
  if (name == null || name.isEmpty) return const CoffeeLinkInvalid();

  Altitude? altitude;
  final altitudeRaw = at(6);
  if (altitudeRaw != null && altitudeRaw.isNotEmpty) {
    final m = _altitudePattern.firstMatch(altitudeRaw);
    if (m == null) {
      partial = true;
    } else {
      final low = int.parse(m.group(1)!);
      final high = m.group(2) == null ? low : int.parse(m.group(2)!);
      try {
        checkAltitude(low, high);
        altitude = Altitude(low, high);
      } on ArgumentError {
        partial = true;
      }
    }
  }

  final colourRaw = at(11);
  final coffee = CoffeeLink(
    name: name,
    roaster: textAt(2),
    origin: valueAt(3, origin: true),
    region: textAt(4),
    farm: textAt(5),
    altitude: altitude,
    process: valueAt(7),
    roastLevel: valueAt(8),
    varieties: listAt(9),
    flavors: listAt(10),
    labelColor: colourRaw == null ? null : LabelColor.fromCode(colourRaw),
  );
  return CoffeeLinkOk(coffee, partial: partial);
}

/// [raw] with `+` as space and `%XX` as UTF-8 bytes, cleaned like [_clean] and
/// cut to [_maxTextChars] characters; null when an escape or the UTF-8 is
/// malformed.
String? _decodeText(String raw) {
  final bytes = <int>[];
  for (var i = 0; i < raw.length; i++) {
    final c = raw.codeUnitAt(i);
    if (c == 0x2B) {
      bytes.add(0x20);
    } else if (c == 0x25) {
      final hex = i + 2 < raw.length ? raw.substring(i + 1, i + 3) : null;
      final byte = hex == null || !_hexPair.hasMatch(hex)
          ? null
          : int.parse(hex, radix: 16);
      if (byte == null) return null;
      bytes.add(byte);
      i += 2;
    } else if (c < 0x80) {
      bytes.add(c);
    } else {
      // A raw non-ASCII character: take its UTF-8 bytes (lenient).
      var end = i + 1;
      if (c >= 0xD800 && c <= 0xDBFF && end < raw.length) end++;
      bytes.addAll(utf8.encode(raw.substring(i, end)));
      i = end - 1;
    }
  }
  final String decoded;
  try {
    decoded = utf8.decode(bytes);
  } on FormatException {
    return null;
  }
  final clean = _clean(decoded) ?? '';
  final runes = clean.runes.toList();
  return runes.length > _maxTextChars
      ? String.fromCharCodes(runes.take(_maxTextChars)).trim()
      : clean;
}
