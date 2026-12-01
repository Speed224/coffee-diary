import 'package:coffee_diary/core/ui/coffee_mark.dart';

/// What a target shows; decides the mark size and whether paper is painted.
enum BrandKind {
  /// Full square icon on paper.
  iconFull(0.62),

  /// Android adaptive foreground: transparent, mark inside the 66/108 safe zone.
  adaptiveForeground(0.61),

  /// Android themed icon layer: one color, transparent.
  monochrome(0.61),

  /// Launch image: transparent mark.
  splashMark(0.8),

  /// Android 12+ splash icon: 240 dp canvas, the system masks the central
  /// 160 dp circle, so the mark stays well inside it.
  splashIcon12(0.5),

  /// Store banner: mark on paper.
  featureGraphic(0.6);

  const BrandKind(this.fill);

  /// Fraction of the shortest side taken by the mark.
  final double fill;
}

/// One output file.
class BrandTarget {
  /// Creates a target; [alpha] false writes an RGB PNG.
  const BrandTarget(
    this.path,
    this.width,
    this.height,
    this.kind,
    this.colors, {
    this.alpha = true,
  });

  /// Square target.
  const BrandTarget.square(
    String path,
    int size,
    BrandKind kind,
    CoffeeMarkColors colors, {
    bool alpha = true,
  }) : this(path, size, size, kind, colors, alpha: alpha);

  /// Path from the repository root.
  final String path;

  /// Width in pixels.
  final int width;

  /// Height in pixels.
  final int height;

  /// What the file is.
  final BrandKind kind;

  /// Colors (with or without paper).
  final CoffeeMarkColors colors;

  /// False for RGB output.
  final bool alpha;
}

const _android = 'android/app/src/main/res';
const _ios = 'ios/Runner/Assets.xcassets';
const _densities = {
  'mdpi': 1.0,
  'hdpi': 1.5,
  'xhdpi': 2.0,
  'xxhdpi': 3.0,
  'xxxhdpi': 4.0,
};
const _scales = {'': 1, '@2x': 2, '@3x': 3};

/// Every generated file, as data.
final List<BrandTarget> brandTargets = [
  for (final MapEntry(key: d, value: f) in _densities.entries) ...[
    BrandTarget.square(
      '$_android/mipmap-$d/ic_launcher_foreground.png',
      (108 * f).round(),
      BrandKind.adaptiveForeground,
      CoffeeMarkColors.brandLight.withoutPaper(),
    ),
    BrandTarget.square(
      '$_android/mipmap-$d/ic_launcher_monochrome.png',
      (108 * f).round(),
      BrandKind.monochrome,
      CoffeeMarkColors.mono,
    ),
    BrandTarget.square(
      '$_android/drawable-$d/splash_mark.png',
      (96 * f).round(),
      BrandKind.splashMark,
      CoffeeMarkColors.brandLight.withoutPaper(),
    ),
    BrandTarget.square(
      '$_android/drawable-$d/splash_icon.png',
      (240 * f).round(),
      BrandKind.splashIcon12,
      CoffeeMarkColors.brandLight.withoutPaper(),
    ),
    BrandTarget.square(
      '$_android/drawable-night-$d/splash_icon.png',
      (240 * f).round(),
      BrandKind.splashIcon12,
      CoffeeMarkColors.brandDark.withoutPaper(),
    ),
    BrandTarget.square(
      '$_android/drawable-night-$d/splash_mark.png',
      (96 * f).round(),
      BrandKind.splashMark,
      CoffeeMarkColors.brandDark.withoutPaper(),
    ),
  ],
  for (final MapEntry(key: s, value: n) in _scales.entries) ...[
    BrandTarget.square(
      '$_ios/LaunchMark.imageset/LaunchMark$s.png',
      120 * n,
      BrandKind.splashMark,
      CoffeeMarkColors.brandLight.withoutPaper(),
    ),
    BrandTarget.square(
      '$_ios/LaunchMark.imageset/LaunchMark-dark$s.png',
      120 * n,
      BrandKind.splashMark,
      CoffeeMarkColors.brandDark.withoutPaper(),
    ),
  ],
  const BrandTarget.square(
    '$_ios/AppIcon.appiconset/AppIcon-1024.png',
    1024,
    BrandKind.iconFull,
    CoffeeMarkColors.brandLight,
    alpha: false,
  ),
  const BrandTarget.square(
    'fastlane/metadata/android/en-US/images/icon.png',
    512,
    BrandKind.iconFull,
    CoffeeMarkColors.brandLight,
  ),
  const BrandTarget(
    'fastlane/metadata/android/en-US/images/featureGraphic.png',
    1024,
    500,
    BrandKind.featureGraphic,
    CoffeeMarkColors.brandLight,
    alpha: false,
  ),
];
