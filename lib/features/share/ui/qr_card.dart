import 'package:material_ui/material_ui.dart';

import '../../../core/ui/coffee_mark.dart';
import '../../../core/ui/qr_code_view.dart';
import '../../../core/ui/theme.dart';
import '../../../core/ui/tokens.dart';

/// Logical size of the QR card (square).
const Size qrCardSize = Size(360, 360);

/// Pixels of the saved image: 5.0 cm at [qrCardDpi].
const int qrCardPixels = 1181;

/// Print density written into the saved PNG.
const int qrCardDpi = 600;

/// Capture scale: [qrCardSize] becomes [qrCardPixels] pixels.
double get qrCardPixelRatio => qrCardPixels / qrCardSize.width;

/// The QR card of a coffee (ADR-0051): the import [link] as a code with the
/// app mark in the centre, in the Carta light or dark theme.
///
/// A fixed [qrCardSize] box with its own theme, no text and no text scaling,
/// so the captured image never depends on the device. The card is the theme
/// surface with rounded corners (transparent outside them); the code sits on
/// a light paper tile in both variants, because inverted codes are not read
/// by every scanner: in light the tile blends with the card, in dark it is a
/// light tile in a night frame.
class QrCard extends StatelessWidget {
  /// Creates the card for [link].
  const QrCard({
    required this.link,
    required this.brightness,
    this.semanticLabel,
    super.key,
  });

  /// The text encoded (the coffee link).
  final String link;

  /// Light or dark card.
  final Brightness brightness;

  /// Screen reader label (`coffeeQrSemantics`).
  final String? semanticLabel;

  /// The card's own background, for [brightness].
  static Color backgroundOf(Brightness brightness) =>
      _themeOf(brightness).colorScheme.surface;

  static ThemeData _themeOf(Brightness brightness) =>
      brightness == Brightness.dark ? AppTheme.dark() : AppTheme.light();

  @override
  Widget build(BuildContext context) {
    final theme = _themeOf(brightness);
    return Theme(
      data: theme,
      child: SizedBox.fromSize(
        size: qrCardSize,
        child: Material(
          color: theme.colorScheme.surface,
          shape: theme.cardTheme.shape,
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(Spacing.m),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(Radii.field),
              child: QrCodeView(
                data: link,
                ink: BrandColors.ink,
                paper: BrandColors.paper,
                markColors: CoffeeMarkColors.brandLight,
                snapRatio: qrCardPixelRatio,
                semanticLabel: semanticLabel,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
