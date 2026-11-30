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
  /// Smallest touch target.
  static const double minTouch = 48;

  /// Illustrative icon in an empty state.
  static const double emptyStateIcon = 48;

  /// Height of the timer button.
  static const double timerHeight = 72;

  /// Minimum width of the timer button.
  static const double timerMinWidth = 160;

  /// Height of the large score bar (overall rating).
  static const double scoreBarLarge = 56;

  /// Height of the compact score bar (diary rows and chips).
  static const double scoreBarCompact = 24;

  /// Bottom list padding so the FAB never covers the last row (56 + 16 + 16).
  static const double fabClearance = 88;

  /// Same, for a list with a small FAB stacked above the main one
  /// (88 + 40 + 16).
  static const double fabStackClearance = 144;
}
