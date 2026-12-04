import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/settings/settings_providers.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/tokens.dart';

/// The exact image on a lifted frame: an outline and a shadow keep a card in
/// the app's own theme visible. [boundary] marks what is captured.
class CardFrame extends StatelessWidget {
  /// Frames [child] (the card), captured through [boundary].
  const CardFrame({required this.boundary, required this.child, super.key});

  /// Key of the `RepaintBoundary` around [child].
  final GlobalKey boundary;

  /// The card.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(border: Border.all(color: scheme.outline)),
      child: Material(
        elevation: Spacing.s,
        shadowColor: scheme.shadow,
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
