import 'package:material_ui/material_ui.dart';

/// Everything a share card shows, already localized; built by the mappers and
/// drawn by `ShareCard`.
@immutable
class ShareCardData {
  /// Creates card data; blank strings must not reach it.
  const ShareCardData({
    required this.icon,
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.lines = const [],
    this.recipe = const [],
    this.score,
    this.tasteLine,
    this.flavors = const [],
    this.notes,
    this.photoPath,
  });

  /// Method icon (brew) or the cup (coffee).
  final IconData icon;

  /// `V60 · 30 Nov 2026` or the roaster.
  final String? eyebrow;

  /// Coffee name, or the method name of a bag-less brew.
  final String title;

  /// Roaster (brew card only).
  final String? subtitle;

  /// Origin line (flag first), process and roast, varieties.
  final List<String> lines;

  /// Recipe chip labels.
  final List<String> recipe;

  /// Overall score, 1 to 10.
  final int? score;

  /// `Aroma 8 · Body 7`.
  final String? tasteLine;

  /// Flavor chip labels in wheel order, the last one may be `+N`.
  final List<String> flavors;

  /// Rating notes (brew) or coffee notes.
  final String? notes;

  /// Relative `photos/<uuid>.jpg` of the coffee.
  final String? photoPath;

  /// Whether the card has a photo to show.
  bool get hasPhoto => photoPath != null;

  /// Whether the card has notes to show.
  bool get hasNotes => notes != null;
}

/// What the user picked in the preview.
@immutable
class ShareCardOptions {
  /// Creates options; photo and notes are shown by default.
  const ShareCardOptions({
    required this.brightness,
    this.photo = true,
    this.notes = true,
  });

  /// Light or dark card.
  final Brightness brightness;

  /// Whether the photo band is drawn.
  final bool photo;

  /// Whether the notes are drawn.
  final bool notes;

  /// A copy with the given fields replaced.
  ShareCardOptions copyWith({
    Brightness? brightness,
    bool? photo,
    bool? notes,
  }) => ShareCardOptions(
    brightness: brightness ?? this.brightness,
    photo: photo ?? this.photo,
    notes: notes ?? this.notes,
  );
}
