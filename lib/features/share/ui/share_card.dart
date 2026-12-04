import 'package:material_ui/material_ui.dart';

import '../../../core/equipment/method_icon_view.dart';
import '../../../core/equipment/water_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/coffee_label_art.dart';
import '../../../core/ui/coffee_mark.dart';
import '../../../core/ui/fit_text_height.dart';
import '../../../core/ui/status_chip.dart';
import '../../../core/ui/theme.dart';
import '../../../core/ui/tokens.dart';
import '../data/share_card_data.dart';

part 'share_card_body.dart';

/// Logical size of the exported image (4:5).
const Size shareCardSize = Size(360, 450);

/// Capture scale: 360 x 450 logical px become a 1080 x 1350 px image.
const double shareCardPixelRatio = 3;

/// Smallest share of the card height the photo band keeps when text is long.
const double shareCardPhotoMinFraction = 1 / 3;

/// The image card of a brew or a coffee (ADR-0030).
///
/// A fixed [shareCardSize] box with its own theme and no text scaling, so the
/// captured image never depends on the device: the rounded card fills the whole
/// box and everything outside its corners is transparent (no backdrop, no
/// shadow, so no margin). With a photo, the band
/// takes all the height the text does not need (at least
/// [shareCardPhotoMinFraction] of the card); past that the text shrinks.
class ShareCard extends StatelessWidget {
  /// Creates a card; the band (the [photo], or the generated label of
  /// [ShareCardData.label] when there is no photo) is shown only when
  /// [ShareCardOptions.photo] is on.
  const ShareCard({
    required this.data,
    required this.options,
    this.photo,
    this.onSettled,
    super.key,
  });

  /// What the card shows.
  final ShareCardData data;

  /// Theme variant and the photo and notes switches.
  final ShareCardOptions options;

  /// Decoded photo provider, or null for a card without photo band.
  final ImageProvider? photo;

  /// Whether the text fit has settled, after every frame (see
  /// [FitTextHeight.onSettled]); a capture waits for true.
  final ValueChanged<bool>? onSettled;

  /// The card's own background (the capture checks it is there), for
  /// [options].
  static Color backgroundOf(ShareCardOptions options) =>
      _themeOf(options).colorScheme.surface;

  static ThemeData _themeOf(ShareCardOptions options) =>
      options.brightness == Brightness.dark
      ? AppTheme.dark()
      : AppTheme.light();

  @override
  Widget build(BuildContext context) {
    final theme = _themeOf(options);
    final label = data.label;
    final showPhoto = options.photo && (photo != null || label != null);
    final body = _Body(
      data: data,
      showIcon: !showPhoto,
      showNotes: options.notes,
      showWater: options.water,
      compact: showPhoto,
      notesLines: showPhoto ? 1 : 3,
    );
    const inset = EdgeInsets.symmetric(horizontal: Spacing.m);
    return Theme(
      data: theme,
      child: MediaQuery.withNoTextScaling(
        child: SizedBox.fromSize(
          size: shareCardSize,
          child: Material(
            color: theme.colorScheme.surface,
            shape: theme.cardTheme.shape,
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showPhoto)
                  Expanded(
                    child: _PhotoAndBody(
                      band: photo != null
                          ? Image(
                              image: photo!,
                              fit: BoxFit.cover,
                              gaplessPlayback: true,
                              excludeFromSemantics: true,
                            )
                          : CoffeeLabelArt(data: label!),
                      body: Padding(padding: inset, child: body),
                      onSettled: onSettled,
                    ),
                  )
                else
                  Expanded(
                    child: Padding(
                      padding: inset.copyWith(top: Spacing.m),
                      child: FitTextHeight(onSettled: onSettled, child: body),
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(
                    Spacing.m,
                    0,
                    Spacing.m,
                    Spacing.m,
                  ),
                  child: _Footer(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The image band (photo, or generated label) over the text: the text keeps
/// its natural height up to what leaves the band its minimum, the band fills
/// the rest (a photo is covered and cropped, never stretched).
class _PhotoAndBody extends StatelessWidget {
  const _PhotoAndBody({
    required this.band,
    required this.body,
    required this.onSettled,
  });

  final Widget band;
  final Widget body;
  final ValueChanged<bool>? onSettled;

  @override
  Widget build(BuildContext context) {
    final minPhoto = shareCardSize.height * shareCardPhotoMinFraction;
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: band),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: (constraints.maxHeight - minPhoto).clamp(
                0,
                double.infinity,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.only(top: Spacing.s),
              child: FitTextHeight(
                shrinkWrap: true,
                onSettled: onSettled,
                child: body,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
