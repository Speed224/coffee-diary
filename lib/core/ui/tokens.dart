import 'dart:ui' show Size;

/// Spacing scale in dp.
abstract final class Spacing {
  /// 4 dp.
  static const double xs = 4;

  /// 8 dp.
  static const double s = 8;

  /// 16 dp.
  static const double m = 16;

  /// 24 dp.
  static const double l = 24;

  /// 32 dp.
  static const double xl = 32;

  /// Safe margin from the left and right screen edges (24 dp) for buttons,
  /// links and their labels: curved and rounded displays cut what sits closer
  /// (owner, 2026-12-04). Alignment by handedness stays, never flush to the
  /// edge. Used by `HandedActionArea`, `HandedFabLocation` and sheet bodies.
  static const double edgeSafe = l;
}

/// Corner radii in dp. Buttons, chips and the FAB are stadium shaped.
abstract final class Radii {
  /// Text fields.
  static const double field = 12;

  /// Cards and sheets.
  static const double card = 16;
}

/// Minimum interactive sizes in dp.
abstract final class Sizes {
  /// Horizontal padding inside a compact chip (several chips on one line).
  static const double compactChipPadding = 6;

  /// Smallest touch target.
  static const double minTouch = 48;

  /// Width of the percentage field of an origin card.
  static const double percentField = 104;

  /// Default icon side (Material's 24 dp); a method emoji falls back to it.
  static const double icon = 24;

  /// Illustrative icon in an empty state.
  static const double emptyStateIcon = 48;

  /// Narrowest destination in the centered bottom navigation (center
  /// handedness); a wider label widens every destination.
  static const double navCenterItem = 72;

  /// Height of the timer button.
  static const double timerHeight = 72;

  /// Minimum width of the elapsed-time display of the timer bar.
  static const double timerMinWidth = 160;

  /// Width of the big icon-only timer button (R8): beside it fit Pause,
  /// Undo and Reset at 360 dp.
  static const double timerPillWidth = 112;

  /// The primary button of a compact bar above the keyboard.
  static const Size compactPill = Size(
    timerPillWidth * 0.75,
    timerHeight * 0.75,
  );

  /// Icon of the pill-sized buttons ([timerHeight] tall, labelled or not);
  /// 48 dp buttons keep the standard 24.
  static const double pillIcon = 32;

  /// Height of the slim progress bar under a list row title.
  static const double slimBar = 4;

  /// Height of the large score bar (overall rating).
  static const double scoreBarLarge = 56;

  /// Height of the compact score bar (diary rows and chips).
  static const double scoreBarCompact = 24;

  /// Bottom list padding so a FAB above the navigation bar never covers the
  /// last row (56 + 16 + 16).
  static const double fabClearance = 88;

  /// Height of the bottom navigation bar without the system inset (also the
  /// theme's `NavigationBarThemeData.height`). Pages without the bar lift
  /// their FAB by it, so every FAB sits at the same height.
  static const double navBar = 80;

  /// Narrowest title that keeps a tag on the same line (TaggedLabel); a
  /// narrower one puts the tag under the label.
  static const double taggedLabelRow = 160;

  /// Width of a grams field beside a pour's times (ADR-0047): "5000.5 g"
  /// with its label.
  static const double pourGramsField = 104;

  /// Diameter of the icon circle on the share card.
  static const double shareCardIcon = 32;

  /// Side of the brand mark in the share card footer.
  static const double shareCardMark = 18;

  /// Glyph inside the share card icon circle and before the notes quote.
  static const double shareCardGlyph = 16;
}
