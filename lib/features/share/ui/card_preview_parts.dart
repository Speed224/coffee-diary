import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/settings/settings_providers.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/tokens.dart';

/// The exact image on a lifted frame: an outline and a shadow keep a card in
/// the app's own theme visible. [boundary] marks what is captured.
///
/// The outline and the shadow follow the card's [shape] exactly and nothing is
/// filled behind it, so no corner of the frame shows outside the card's rounded
/// corners (the saved image keeps those corners transparent too).
class CardFrame extends StatelessWidget {
  /// Frames [child] (the card), captured through [boundary]. [shape] is the
  /// card's own shape; null = the card theme shape the share cards use.
  const CardFrame({
    required this.boundary,
    required this.child,
    this.shape,
    super.key,
  });

  /// Key of the `RepaintBoundary` around [child].
  final GlobalKey boundary;

  /// The card.
  final Widget child;

  /// The card's shape; null = `Theme.of(context).cardTheme.shape`.
  final ShapeBorder? shape;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final card =
        shape ?? theme.cardTheme.shape ?? const RoundedRectangleBorder();
    final outlined = card is OutlinedBorder
        ? card.copyWith(side: BorderSide(color: scheme.outline))
        : card;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: ShapeDecoration(shape: outlined),
      child: Material(
        color: Colors.transparent,
        elevation: Spacing.s,
        shadowColor: scheme.shadow,
        shape: card,
        child: RepaintBoundary(key: boundary, child: child),
      ),
    );
  }
}

/// The row under a card preview: the light/dark toggle on the hand's side and
/// the card's options ([child]) beside it.
class CardControls extends ConsumerWidget {
  /// Creates the row.
  const CardControls({
    required this.brightness,
    required this.onBrightness,
    required this.child,
    super.key,
  });

  /// The card's current theme.
  final Brightness brightness;

  /// Called with the other theme when the toggle is tapped.
  final ValueChanged<Brightness> onBrightness;

  /// The options (switches, hints).
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = brightness == Brightness.dark;
    final left = ref.watch(handednessProvider).leftSide;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.s),
      child: Row(
        // The hand does not mirror in RTL: the toggle sits on its edge.
        textDirection: left ? TextDirection.ltr : TextDirection.rtl,
        children: [
          IconButton(
            isSelected: dark,
            icon: const Icon(Icons.light_mode_outlined),
            selectedIcon: const Icon(Icons.dark_mode_outlined),
            tooltip: context.l10n.shareCardDark,
            onPressed: () =>
                onBrightness(dark ? Brightness.light : Brightness.dark),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}
