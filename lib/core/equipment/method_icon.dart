import 'package:material_ui/material_ui.dart';

/// The icon of a brew method as stored in `brew_methods.icon` (ADR-0011,
/// ADR-0048): a library icon ([MethodIcon], stored by name) or one emoji
/// ([MethodEmoji], stored as `emoji:<emoji>`).
///
/// Icons are cosmetic: [MethodIconValue.parse] never throws and falls back to
/// the cup, so unknown names (a newer app's icon) and bad emoji values are
/// kept in the database and the export as they are.
sealed class MethodIconValue {
  /// The value stored as [stored]; unknown, invalid or null falls back to
  /// [MethodIcon.cup].
  factory MethodIconValue.parse(String? stored) {
    if (stored != null && stored.startsWith(methodEmojiPrefix)) {
      final emoji = methodEmoji(stored.substring(methodEmojiPrefix.length));
      return emoji == null ? MethodIcon.cup : MethodEmoji._(emoji);
    }
    return MethodIcon.parse(stored);
  }

  /// The text written to `brew_methods.icon`.
  String get stored;
}

/// The library of method icons (ADR-0048): the stored name, then the glyph.
///
/// Data, not code branches: add an icon with one line here and one branch in
/// the `methodIconName` ARB select. Existing names never change.
enum MethodIcon implements MethodIconValue {
  /// A cup (the default).
  cup(Icons.local_cafe_outlined),

  /// Pour-over dripper.
  pourOver(Icons.filter_alt_outlined),

  /// Espresso machine.
  machine(Icons.coffee_maker_outlined),

  /// Press (French press, AeroPress).
  press(Icons.compress),

  /// Siphon.
  siphon(Icons.science_outlined),

  /// Kettle (moka).
  kettle(Icons.emoji_food_beverage_outlined),

  /// Drop.
  drop(Icons.water_drop_outlined),

  /// Cold.
  cold(Icons.ac_unit),

  /// A mug with steam.
  mug(Icons.coffee_outlined),

  /// A cup on a saucer.
  saucer(Icons.free_breakfast_outlined),

  /// A glass.
  glass(Icons.local_drink_outlined),

  /// A bottle (cold brew, concentrate).
  bottle(Icons.liquor_outlined),

  /// A blender (iced and blended drinks).
  blender(Icons.blender_outlined),

  /// An ice cream (affogato).
  iceCream(Icons.icecream_outlined),

  /// A thermometer.
  thermometer(Icons.thermostat),

  /// An hourglass (slow methods).
  hourglass(Icons.hourglass_bottom),

  /// A scale.
  scale(Icons.scale_outlined),

  /// A lightning bolt (strong, fast).
  bolt(Icons.bolt),

  /// A flame.
  flame(Icons.local_fire_department_outlined),

  /// Heat.
  hot(Icons.whatshot_outlined),

  /// Waves.
  waves(Icons.waves),

  /// A swirl.
  swirl(Icons.cyclone),

  /// A leaf.
  leaf(Icons.eco_outlined),

  /// A flower.
  flower(Icons.local_florist_outlined),

  /// Beans.
  beans(Icons.grain),

  /// The sun (morning).
  sun(Icons.wb_sunny_outlined),

  /// The moon (evening).
  moon(Icons.nightlight_outlined),

  /// Home.
  home(Icons.home_outlined),

  /// Work.
  work(Icons.work_outline),

  /// Outdoors (camping, travel).
  outdoors(Icons.hiking);

  const MethodIcon(this.glyph);

  /// The Material glyph drawn for this icon.
  final IconData glyph;

  @override
  String get stored => name;

  /// The icon called [name]; unknown or null falls back to [cup].
  static MethodIcon parse(String? name) =>
      MethodIcon.values.asNameMap()[name] ?? MethodIcon.cup;
}

/// One emoji chosen as a method icon (ADR-0048).
@immutable
final class MethodEmoji implements MethodIconValue {
  const MethodEmoji._(this.emoji);

  /// The emoji typed as [input], or null when it is not exactly one emoji
  /// (see [methodEmoji]).
  static MethodEmoji? tryParse(String input) {
    final emoji = methodEmoji(input);
    return emoji == null ? null : MethodEmoji._(emoji);
  }

  /// The emoji: one grapheme cluster.
  final String emoji;

  @override
  String get stored => '$methodEmojiPrefix$emoji';

  @override
  bool operator ==(Object other) =>
      other is MethodEmoji && other.emoji == emoji;

  @override
  int get hashCode => emoji.hashCode;
}

/// Prefix of an emoji value in `brew_methods.icon`.
const String methodEmojiPrefix = 'emoji:';

/// Longest emoji accepted, in UTF-16 code units (a family ZWJ sequence is 11).
const int maxMethodEmojiLength = 16;

// The analyzer's regexp check does not know Unicode property escapes; the Dart
// runtime does (method_icon_test.dart), hence the ignores.
//
// A pictographic emoji: pictographs, skin tones, ZWJ, VS16 and tag characters
// (subdivision flags) only, with at least one pictograph. Any other combining
// mark in the cluster (accents, stray marks) makes it text, not an emoji.
final RegExp _pictographic = RegExp(
  // ignore: valid_regexps
  r'^(?=.*\p{Extended_Pictographic})'
  r'(?:\p{Extended_Pictographic}|[\u{1F3FB}-\u{1F3FF}\u{200D}\u{FE0F}\u{E0020}-\u{E007F}])+$',
  unicode: true,
);

/// A flag: exactly two regional indicators.
final RegExp _flag = RegExp(
  // ignore: valid_regexps
  r'^\p{Regional_Indicator}{2}$',
  unicode: true,
);

/// A keycap: `[0-9#*]`, an optional VS16, then U+20E3.
final RegExp _keycap = RegExp(r'^[0-9#*]\u{FE0F}?\u{20E3}$', unicode: true);

/// Pictographs that are text by default and an emoji only with VS16.
const Set<int> _textDefault = {
  0xA9, // ©
  0xAE, // ®
  0x203C, // ‼
  0x2049, // ⁉
  0x2122, // ™
  0x2139, // ℹ
};

/// The validation shared by the method form, import and sync (ADR-0048):
/// [input] trimmed when it is exactly one user-perceived character (a grapheme
/// cluster: ZWJ sequences, flags and skin tones count as one) of at most
/// [maxMethodEmojiLength] code units that is an emoji; otherwise null.
String? methodEmoji(String input) {
  final text = input.trim();
  if (text.isEmpty || text.length > maxMethodEmojiLength) return null;
  if (text.characters.length != 1) return null;
  if (_flag.hasMatch(text) || _keycap.hasMatch(text)) return text;
  if (!_pictographic.hasMatch(text)) return null;
  final first = text.runes.first;
  if (_textDefault.contains(first) && !text.contains('\u{FE0F}')) return null;
  return text;
}

/// Import and sync normalizer of `brew_methods.icon`: a valid emoji value is
/// written in its canonical form (`emoji: ☕ ` -> `emoji:☕`); everything else,
/// unknown names included, is kept as it is and falls back when shown.
Object? normalizeMethodIcon(Object? value) {
  if (value is! String || !value.startsWith(methodEmojiPrefix)) return value;
  final emoji = methodEmoji(value.substring(methodEmojiPrefix.length));
  return emoji == null ? value : '$methodEmojiPrefix$emoji';
}
