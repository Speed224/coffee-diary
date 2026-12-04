// The coffee link, format v1 (ADR-0050): a coffee's "scheda" as an https link
// whose data sit in the URL fragment. Pure Dart; the web page has a second
// decoder kept in step by test/fixtures/coffee_link/vectors.json.

import 'dart:convert';

import '../stock/altitude.dart';
import '../stock/label_color.dart';
import '../utils/fold.dart';

/// The page every link points at; the data follow the `#`.
const String coffeeLinkBase = 'https://speed224.dev/coffee-diary/c/';

/// The format version this app writes and reads.
const int coffeeLinkVersion = 1;

/// Longest link the QR code takes (QR version 17 at level H, ADR-0051).
const int maxCoffeeLinkBytes = 280;

/// Longest link the decoder reads.
const int maxCoffeeLinkLength = 4096;

/// A catalog value in a link: a built-in key or a custom label (exactly one
/// is set).
class CoffeeLinkValue {
  /// A built-in value, by the key as stored (`ET`, `washed`).
  const CoffeeLinkValue.builtIn(String this.key) : label = null;

  /// A custom or synced value, by its label.
  const CoffeeLinkValue.custom(String this.label) : key = null;

  /// The built-in key, or null.
  final String? key;

  /// The custom label, or null.
  final String? label;

  @override
  bool operator ==(Object other) =>
      other is CoffeeLinkValue && other.key == key && other.label == label;

  @override
  int get hashCode => Object.hash(key, label);

  @override
  String toString() => key ?? '*$label';
}

/// The coffee carried by a link (format v1).
class CoffeeLink {
  /// Creates a link's coffee; [name] is required.
  const CoffeeLink({
    required this.name,
    this.roaster,
    this.origin,
    this.region,
    this.farm,
    this.altitude,
    this.process,
    this.roastLevel,
    this.varieties = const [],
    this.flavors = const [],
    this.labelColor,
  });

  /// Coffee name.
  final String name;

  /// Roaster.
  final String? roaster;

  /// Country of origin.
  final CoffeeLinkValue? origin;

  /// Region within the country.
  final String? region;

  /// Farm or producer.
  final String? farm;

  /// Growing altitude in metres.
  final Altitude? altitude;

  /// Processing method.
  final CoffeeLinkValue? process;

  /// Roast level.
  final CoffeeLinkValue? roastLevel;

  /// Varieties, in display order.
  final List<CoffeeLinkValue> varieties;

  /// Flavour notes, in display order.
  final List<CoffeeLinkValue> flavors;

  /// The chosen label colour; null = Automatic (never travels as a guess).
  final LabelColor? labelColor;
}

/// What [decodeCoffeeLink] found.
sealed class CoffeeLinkResult {
  const CoffeeLinkResult();
}

/// A readable coffee; [partial] when some field was dropped.
final class CoffeeLinkOk extends CoffeeLinkResult {
  /// Creates the result.
  const CoffeeLinkOk(this.coffee, {this.partial = false});

  /// The coffee.
  final CoffeeLink coffee;

  /// Whether at least one field could not be read and was left out.
  final bool partial;
}

/// Not a Coffee Diary coffee link (foreign, damaged or without a name).
final class CoffeeLinkInvalid extends CoffeeLinkResult {
  /// Creates the result.
  const CoffeeLinkInvalid();
}

/// A link of a newer format version.
final class CoffeeLinkTooNew extends CoffeeLinkResult {
  /// Creates the result.
  const CoffeeLinkTooNew();
}

// ---------------------------------------------------------------- encoding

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

// ---------------------------------------------------------------- decoding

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
