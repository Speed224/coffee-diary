import 'dart:convert';

import '../utils/fold.dart';

/// The background colour of a coffee's generated label (ADR-0052).
///
/// Swatch colours live only in `core/ui/theme.dart`; this file is pure Dart.
enum LabelColor {
  paper('p'),
  latte('l'),
  ochre('o'),
  sage('s'),
  sky('k'),
  terracotta('t'),
  forest('f'),
  espresso('e');

  const LabelColor(this.code);

  /// The one-letter code used in coffee links. Never changes.
  final String code;

  /// The stored name to a value; unknown or null gives null.
  static LabelColor? tryParse(String? name) {
    for (final color in values) {
      if (color.name == name) return color;
    }
    return null;
  }

  /// A link code to a value; unknown gives null.
  static LabelColor? fromCode(String code) {
    for (final color in values) {
      if (color.code == code) return color;
    }
    return null;
  }
}

/// Longest stored colour name accepted by the import check (a newer palette's
/// names are kept, ADR-0052).
const int maxLabelColorNameLength = 32;

/// The one colour rule (repository, import check): null, or a name of 1 to
/// [maxLabelColorNameLength] characters. Unknown names are fine. Throws
/// [ArgumentError].
void checkLabelColor(String? name) {
  if (name == null) return;
  if (name.isEmpty || name.length > maxLabelColorNameLength) {
    throw ArgumentError.value(name, 'labelColor', 'not a label colour name');
  }
}

/// The Automatic colour: FNV-1a 32-bit over the UTF-8 of
/// `foldForSearch(name) + '\n' + foldForSearch(roaster ?? '')`, modulo 8, in
/// enum order. The web page uses the same function.
LabelColor defaultLabelColor(String name, String? roaster) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(
    '${foldForSearch(name)}\n${foldForSearch(roaster ?? '')}',
  )) {
    hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  }
  return LabelColor.values[hash % LabelColor.values.length];
}
