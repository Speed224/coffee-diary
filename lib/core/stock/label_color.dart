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
