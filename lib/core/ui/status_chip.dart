import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'tokens.dart';

/// Meaning of a [StatusChip], mapped to theme roles.
enum StatusTone {
  /// Good news (green).
  positive,

  /// Needs attention soon (amber).
  warning,

  /// Something is wrong (error red).
  danger,

  /// Plain information (ink).
  neutral,
}

/// A small outlined pill with a status [label].
class StatusChip extends StatelessWidget {
  /// Creates a chip colored by [tone].
  const StatusChip({
    required this.label,
    required this.tone,
    this.dense = false,
    this.icon,
    this.semanticsLabel,
    super.key,
  });

  /// Short text.
  final String label;

  /// Color meaning.
  final StatusTone tone;

  /// Tighter height and padding, for non-interactive uses such as the share
  /// card image.
  final bool dense;

  /// A small leading icon in the text colour.
  final IconData? icon;

  /// Read by screen readers instead of [label] (e.g. the meaning of [icon]).
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = AppTheme.colorsOf(context);
    final (text, border) = switch (tone) {
      StatusTone.positive => (scheme.tertiary, colors.tertiaryOutline),
      StatusTone.warning => (colors.warning, colors.warningOutline),
      StatusTone.danger => (scheme.error, scheme.error),
      StatusTone.neutral => (scheme.onSurfaceVariant, scheme.outline),
    };
    final textStyle = Theme.of(context).textTheme.labelMedium;
    final chip = Chip(
      avatar: icon == null
          ? null
          : Icon(icon, color: text, size: textStyle?.fontSize),
      label: Text(label),
      labelStyle: textStyle?.copyWith(color: text),
      side: BorderSide(color: border),
      backgroundColor: Colors.transparent,
      visualDensity: dense
          ? const VisualDensity(horizontal: -4, vertical: -4)
          : VisualDensity.compact,
      padding: dense ? EdgeInsets.zero : null,
      labelPadding: dense
          ? const EdgeInsets.symmetric(horizontal: Spacing.s)
          : null,
      materialTapTargetSize: dense ? MaterialTapTargetSize.shrinkWrap : null,
    );
    final semantics = semanticsLabel;
    if (semantics == null) return chip;
    return Semantics(
      label: '$label, $semantics',
      excludeSemantics: true,
      child: chip,
    );
  }
}

/// A one-line [label] followed by an optional [tag] (a dense [StatusChip]);
/// the label ellipsizes first. Used by list rows and picker tiles.
class TaggedLabel extends StatelessWidget {
  /// Creates the label.
  const TaggedLabel({required this.label, this.tag, super.key});

  /// The text.
  final String label;

  /// Shown after the text; none when null.
  final Widget? tag;

  @override
  Widget build(BuildContext context) {
    final tag = this.tag;
    if (tag == null) return Text(label);
    return Row(
      children: [
        Flexible(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        const SizedBox(width: Spacing.s),
        tag,
      ],
    );
  }
}
