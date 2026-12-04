import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/export/export_names.dart';
import '../../../core/export/png_density.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/icon_action_button.dart';
import '../../../core/ui/snack.dart';
import '../../../core/ui/tokens.dart';
import '../../stock/data/coffees_providers.dart';
import '../data/coffee_link_mapper.dart';
import 'card_preview_parts.dart';
import 'image_share_actions.dart';
import 'qr_card.dart';

/// The QR code of a coffee as a card to share or save as a 5 x 5 cm print
/// label (IM8-IM12). A missing coffee closes the screen with a message.
class QrCardScreen extends ConsumerWidget {
  /// Creates the screen for coffee [coffeeId].
  const QrCardScreen({required this.coffeeId, super.key});

  /// The coffee.
  final String coffeeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    ref.listen(coffeeViewProvider(coffeeId), (_, next) {
      if (next.hasValue && next.value == null) {
        snack(context, context.l10n.commonLoadError);
        leaveMissing(context);
      }
    });
    final state = ref.watch(coffeeViewProvider(coffeeId));
    final view = state.value;
    if (view == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: state.hasError
              ? Text(l10n.commonLoadError)
              : const CircularProgressIndicator(),
        ),
      );
    }
    final link = coffeeLinkUrl(l10n, view);
    return _QrPreview(
      name: view.coffee.name,
      link: link.url,
      shortened: link.shortened,
    );
  }
}

class _QrPreview extends ConsumerStatefulWidget {
  const _QrPreview({
    required this.name,
    required this.link,
    required this.shortened,
  });

  final String name;
  final String link;
  final bool shortened;

  @override
  ConsumerState<_QrPreview> createState() => _QrPreviewState();
}

class _QrPreviewState extends ConsumerState<_QrPreview>
    with ImageShareActions<_QrPreview> {
  final _boundary = GlobalKey();
  Brightness? _brightness;

  Brightness get _theme => _brightness ?? Theme.of(context).brightness;

  @override
  GlobalKey get boundaryKey => _boundary;

  @override
  Color get imageBackground => QrCard.backgroundOf(_theme);

  @override
  double get imagePixelRatio => qrCardPixelRatio;

  @override
  String imageFileName(DateTime now) => qrCardFileName(now);

  @override
  Uint8List finishImage(Uint8List png) => withPngDensity(png, dpi: qrCardDpi);

  @override
  String? get imageShareText =>
      context.l10n.coffeeShareText(widget.name, widget.link);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final hint = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Scaffold(
      appBar: AppBar(title: Text(l10n.coffeeQrTitle)),
      body: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(Spacing.m),
              child: Center(
                child: FittedBox(
                  child: CardFrame(
                    boundary: _boundary,
                    child: QrCard(
                      link: widget.link,
                      brightness: _theme,
                      semanticLabel: l10n.coffeeQrSemantics(widget.name),
                    ),
                  ),
                ),
              ),
            ),
          ),
          CardControls(
            brightness: _theme,
            onBrightness: (b) => setState(() => _brightness = b),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Spacing.xs,
              children: [
                Text(l10n.coffeeQrPrintHint, style: hint),
                if (widget.shortened) Text(l10n.coffeeQrShortened, style: hint),
              ],
            ),
          ),
          HandedActionArea(
            child: HandedActionPair(
              primary: IconActionButton(
                icon: Icons.share_outlined,
                label: l10n.exportShare,
                onPressed: busy ? null : shareImage,
              ),
              secondary: IconActionButton(
                tonal: true,
                icon: Icons.save_alt,
                label: l10n.shareCardSaveTitle,
                onPressed: busy ? null : saveImage,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
