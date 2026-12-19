import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'crossed_icon.dart';
import 'tokens.dart';

/// The floppy disk every Save shows, without a label (owner, round 6).
const IconData saveIcon = Icons.save_outlined;

/// The "+" every add action shows, without a label (owner, round 6).
const IconData addIcon = Icons.add;

/// The star every "Rate" action shows (the brew detail FAB without a label,
/// owner, round 7).
const IconData rateIcon = Icons.star_outline;

/// The circular arrow every "Brew again" action shows (R19).
const IconData brewAgainIcon = Icons.refresh;

/// The lightbulb of the Suggestions page: app-bar icon and empty state (R22).
const IconData suggestIcon = Icons.lightbulb_outline;

/// A filled, icon-only primary action named by its localized [label]: the
/// label is the tooltip (long press) and the button's semantic name. At least
/// 48 dp in both directions.
///
/// [IconActionButton.save] is the Save inside bars (the brew timer); a form's
/// Save alone floats ([IconFab.save]).
class IconActionButton extends StatelessWidget {
  /// Shows [icon]; [label] names the action.
  const IconActionButton({
    required this.icon,
    required String this.label,
    required this.onPressed,
    this.tonal = false,
    this.crossed = false,
    this.style,
    super.key,
  });

  /// The floppy-disk Save, named by `commonSave`.
  const IconActionButton.save({
    required this.onPressed,
    this.tonal = false,
    this.style,
    super.key,
  }) : icon = saveIcon,
       label = null,
       crossed = false;

  /// The glyph.
  final IconData icon;

  /// Tooltip and semantic name; null for `commonSave`.
  final String? label;

  /// The action; null disables the button.
  final VoidCallback? onPressed;

  /// The lighter tonal variant (a secondary action).
  final bool tonal;

  /// Shows [icon] slashed ([CrossedIcon]), for glyphs without an "off"
  /// variant.
  final bool crossed;

  /// Merged over the 48 dp minimum (e.g. the timer pill's size).
  final ButtonStyle? style;

  @override
  Widget build(BuildContext context) {
    // IconButton puts the tooltip on the button's own semantics node, so it
    // is the name screen readers announce.
    final name = label ?? context.l10n.commonSave;
    final child = crossed ? CrossedIcon(icon) : Icon(icon);
    // The given style wins over the minimum.
    final style = this.style?.merge(_minimum) ?? _minimum;
    return tonal
        ? IconButton.filledTonal(
            onPressed: onPressed,
            tooltip: name,
            style: style,
            icon: child,
          )
        : IconButton.filled(
            onPressed: onPressed,
            tooltip: name,
            style: style,
            icon: child,
          );
  }

  static final _minimum = IconButton.styleFrom(
    minimumSize: const Size.square(Sizes.minTouch),
  );
}

/// An icon-only regular FAB named by its localized [label] (tooltip and
/// screen reader).
///
/// [IconFab.save] is the floating Save of forms (owner, round 7: no bar for
/// Save alone). Without [onPressed] (e.g. while a save runs) it looks
/// disabled, grey, so the state stays visible and a second tap does nothing.
class IconFab extends StatelessWidget {
  /// Shows [icon]; [label] names the action.
  const IconFab({
    required this.icon,
    required String this.label,
    required this.onPressed,
    this.small = false,
    super.key,
  });

  /// The floppy-disk Save, named by `commonSave`.
  const IconFab.save({required this.onPressed, super.key})
    : icon = saveIcon,
      label = null,
      small = false;

  /// The glyph.
  final IconData icon;

  /// Tooltip and semantic name; null for `commonSave`.
  final String? label;

  /// The action; null disables the button.
  final VoidCallback? onPressed;

  /// The small FAB (a companion, e.g. Stock's "Add coffee from photo").
  final bool small;

  @override
  Widget build(BuildContext context) {
    final colors = _fabColors(context, enabled: onPressed != null);
    final fab = small ? FloatingActionButton.small : FloatingActionButton.new;
    return fab(
      heroTag: null,
      tooltip: label ?? context.l10n.commonSave,
      onPressed: onPressed,
      backgroundColor: colors.background,
      foregroundColor: colors.foreground,
      child: Icon(icon),
    );
  }
}

/// A FAB has no disabled look of its own: without an action it turns grey
/// (`surfaceContainerHighest` / `disabledColor`); nulls keep the theme's.
({Color? background, Color? foreground}) _fabColors(
  BuildContext context, {
  required bool enabled,
}) {
  if (enabled) return (background: null, foreground: null);
  final theme = Theme.of(context);
  return (
    background: theme.colorScheme.surfaceContainerHighest,
    foreground: theme.disabledColor,
  );
}

/// The lone labelled action floating on a page that is neither Save nor add
/// ("Fill the form", "Continue" on the label review): an extended FAB that
/// keeps its text (owner, round 6), placed like Save by handedness (round 7).
/// Without [onPressed] (e.g. while it runs) it looks disabled, like
/// [IconFab].
class LabelFab extends StatelessWidget {
  /// Shows [label].
  const LabelFab({required this.label, required this.onPressed, super.key});

  /// The visible text, also the semantic name.
  final String label;

  /// The action; null disables the button.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = _fabColors(context, enabled: onPressed != null);
    return FloatingActionButton.extended(
      heroTag: null,
      onPressed: onPressed,
      backgroundColor: colors.background,
      foregroundColor: colors.foreground,
      label: Text(label),
    );
  }
}

/// The add FAB of a page: the "+" alone, named by [label] (tooltip and
/// screen reader).
class AddFab extends IconFab {
  /// Runs [onPressed]; [label] names what it adds ("Add bag").
  const AddFab({required super.label, required super.onPressed, super.key})
    : super(icon: addIcon);
}
