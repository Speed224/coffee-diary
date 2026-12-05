import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'tokens.dart';

/// The small filled star after a favourite coffee's name (R19): brown
/// (`secondary`, never amber: amber means attention), as tall as the line's
/// text at the user's text scale. A screen reader says "Favourite".
class FavoriteStar extends StatelessWidget {
  /// Creates the star; [size] is the font size of the line it follows
  /// (default: the inherited one), scaled by the text scaler.
  const FavoriteStar({this.size, super.key});

  /// Font size of the neighbouring text before text scaling.
  final double? size;

  @override
  Widget build(BuildContext context) {
    final base = size ?? DefaultTextStyle.of(context).style.fontSize ?? 14;
    return Semantics(
      label: context.l10n.coffeeFavorite,
      excludeSemantics: true,
      child: Icon(
        Icons.star_rounded,
        size: MediaQuery.textScalerOf(context).scale(base),
        color: Theme.of(context).colorScheme.secondary,
      ),
    );
  }
}

/// A coffee name followed by the [FavoriteStar] when it is a favourite
/// (R19); without the flag it is just [name].
class FavoriteName extends StatelessWidget {
  /// Creates the line: [name] is the name widget (plain or marquee text),
  /// [starSize] the font size of its text. With [expand] the name takes the
  /// whole row (a marquee needs a bounded width) and the star sits at its
  /// end; otherwise the star follows the text.
  const FavoriteName({
    required this.name,
    required this.favorite,
    this.starSize,
    this.expand = false,
    super.key,
  });

  /// The name, as a widget.
  final Widget name;

  /// Whether the star is shown.
  final bool favorite;

  /// Font size of the name's text before text scaling.
  final double? starSize;

  /// Whether the name fills the row.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    if (!favorite) return name;
    return Row(
      spacing: Spacing.xs,
      children: [
        if (expand) Expanded(child: name) else Flexible(child: name),
        FavoriteStar(size: starSize),
      ],
    );
  }
}

/// The app-bar star that toggles a coffee as favourite (R19): outlined when
/// off, filled brown when on; the tooltip says what a tap does. At least
/// 48 dp.
class FavoriteToggle extends StatelessWidget {
  /// Creates the toggle for the current [value].
  const FavoriteToggle({
    required this.value,
    required this.onChanged,
    super.key,
  });

  /// Whether the coffee is a favourite now.
  final bool value;

  /// Called with the new value.
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return IconButton(
      isSelected: value,
      icon: const Icon(Icons.star_border),
      selectedIcon: Icon(
        Icons.star,
        color: Theme.of(context).colorScheme.secondary,
      ),
      tooltip: value ? l10n.coffeeFavoriteRemove : l10n.coffeeFavoriteAdd,
      onPressed: () => onChanged(!value),
    );
  }
}
