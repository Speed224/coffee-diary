part of 'coffee_link.dart';

const int _nameCap = 90;
const int _roasterCap = 60;
const int _textCap = 45;
const int _maxVarieties = 4;
const int _maxFlavors = 6;

/// The link of [coffee] and whether something was cut or left out to fit
/// [maxCoffeeLinkBytes]. Deterministic: the same coffee gives the same link.
({String url, bool shortened}) encodeCoffeeLink(CoffeeLink coffee) {
  var shortened = false;

  String? text(String? value, int cap) {
    final clean = _clean(value);
    if (clean == null) return null;
    final (encoded, cut) = _encodeCapped(clean, cap);
    shortened |= cut;
    return encoded;
  }

  _Value? value(CoffeeLinkValue? v, int cap) {
    if (v == null) return null;
    final key = v.key;
    if (key != null) {
      if (_keyPattern.hasMatch(key)) return _Value(key);
      shortened = true;
      return null;
    }
    final clean = _clean(v.label);
    if (clean == null) return null;
    final (encoded, cut) = _encodeCapped(clean, cap);
    shortened |= cut;
    return _Value('*$encoded', custom: true);
  }

  List<_Value> list(List<CoffeeLinkValue> values, int max) {
    final out = <_Value>[];
    for (final v in values) {
      final item = value(v, _textCap);
      if (item == null) continue;
      if (out.length == max) {
        shortened = true;
        continue;
      }
      out.add(item);
    }
    return out;
  }

  final altitude = _encodeAltitude(coffee.altitude);
  final fields = _Fields(
    name: text(coffee.name, _nameCap) ?? '',
    roaster: text(coffee.roaster, _roasterCap),
    origin: value(coffee.origin, _textCap),
    region: text(coffee.region, _textCap),
    farm: text(coffee.farm, _textCap),
    altitude: altitude,
    process: value(coffee.process, _textCap),
    roast: value(coffee.roastLevel, _textCap),
    varieties: list(coffee.varieties, _maxVarieties),
    flavors: list(coffee.flavors, _maxFlavors),
    colour: coffee.labelColor?.code,
  );
  // Fixed drop order, one step at a time (spec 1.4).
  bool fits() => fields.url().length <= maxCoffeeLinkBytes;
  while (!fits()) {
    shortened = true;
    if (fields.flavors.isNotEmpty) {
      fields.flavors.removeLast();
    } else if (fields.varieties.isNotEmpty) {
      fields.varieties.removeLast();
    } else if (fields.farm != null) {
      fields.farm = null;
    } else if (fields.region != null) {
      fields.region = null;
    } else {
      // The last resort, once: tighter caps (original text, never re-cut
      // inside an escape).
      fields.name = text(coffee.name, 60) ?? '';
      fields.roaster = text(coffee.roaster, 40);
      fields.origin = value(coffee.origin, 20);
      fields.process = value(coffee.process, 20);
      fields.roast = value(coffee.roastLevel, 20);
      break;
    }
  }
  return (url: fields.url(), shortened: shortened);
}

class _Value {
  _Value(this.text, {this.custom = false});
  final String text;
  final bool custom;
}

class _Fields {
  _Fields({
    required this.name,
    this.roaster,
    this.origin,
    this.region,
    this.farm,
    this.altitude,
    this.process,
    this.roast,
    this.varieties = const [],
    this.flavors = const [],
    this.colour,
  });

  String name;
  String? roaster;
  _Value? origin;
  String? region;
  String? farm;
  String? altitude;
  _Value? process;
  _Value? roast;
  List<_Value> varieties;
  List<_Value> flavors;
  String? colour;

  String url() {
    final parts = [
      '$coffeeLinkVersion',
      name,
      roaster ?? '',
      origin?.text ?? '',
      region ?? '',
      farm ?? '',
      altitude ?? '',
      process?.text ?? '',
      roast?.text ?? '',
      varieties.map((v) => v.text).join(','),
      flavors.map((v) => v.text).join(','),
      colour ?? '',
    ];
    while (parts.length > 2 && parts.last.isEmpty) {
      parts.removeLast();
    }
    return '$coffeeLinkBase#${parts.join('~')}';
  }
}

String? _encodeAltitude(Altitude? altitude) {
  if (altitude == null) return null;
  try {
    checkAltitude(altitude.minM, altitude.maxM);
  } on ArgumentError {
    return null; // RangeError is an ArgumentError
  }
  return altitude.single
      ? '${altitude.minM}'
      : '${altitude.minM}-${altitude.maxM}';
}

final RegExp _keyPattern = RegExp(r'^[A-Za-z0-9]{1,40}$');

/// Control characters, bidi overrides and isolates (U+202A-202E, U+2066-2069)
/// and zero-width characters (U+200B-200F): never part of a shown name.
final RegExp _controls = RegExp(
  r'[\u0000-\u001F\u007F-\u009F\u200B-\u200F\u202A-\u202E\u2066-\u2069]',
);
final RegExp _spaces = RegExp(r'\s+');

/// [value] without control characters, whitespace collapsed and trimmed;
/// null when blank.
String? _clean(String? value) {
  if (value == null) return null;
  final clean = value.replaceAll(_controls, '').replaceAll(_spaces, ' ').trim();
  return clean.isEmpty ? null : clean;
}

bool _plain(int byte) =>
    (byte >= 0x30 && byte <= 0x39) ||
    (byte >= 0x41 && byte <= 0x5A) ||
    (byte >= 0x61 && byte <= 0x7A) ||
    byte == 0x2E ||
    byte == 0x5F ||
    byte == 0x2D;

/// Escapes one code point: plain bytes as they are, space as `+`, the rest
/// `%XX` in upper-case hex.
String _encodeRune(int rune) {
  final out = StringBuffer();
  for (final byte in utf8.encode(String.fromCharCode(rune))) {
    if (_plain(byte)) {
      out.writeCharCode(byte);
    } else if (byte == 0x20) {
      out.write('+');
    } else {
      out
        ..write('%')
        ..write(byte.toRadixString(16).toUpperCase().padLeft(2, '0'));
    }
  }
  return out.toString();
}

/// [value] escaped, cut at a code-point boundary so it takes at most [cap]
/// bytes; the flag says whether it was cut.
(String, bool) _encodeCapped(String value, int cap) {
  final out = StringBuffer();
  var length = 0;
  for (final rune in value.runes) {
    final piece = _encodeRune(rune);
    if (length + piece.length > cap) return (out.toString(), true);
    out.write(piece);
    length += piece.length;
  }
  return (out.toString(), false);
}
