import 'dart:math' as math;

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

  /// A kind, not a state: brown tint (roaster).
  secondary,

  /// A kind, not a state: brand-red tint (roast date).
  primary,
}

/// A small outlined pill with a status [label].
class StatusChip extends StatelessWidget {
  /// Creates a chip colored by [tone].
  const StatusChip({
    required this.label,
    required this.tone,
    this.dense = false,
    this.compact = false,
    this.maxLines = 1,
    this.icon,
    this.semanticsLabel,
    super.key,
  });

  /// Opacity of the fill of the filled tones ([StatusTone.secondary],
  /// [StatusTone.primary]) over the surface.
  static const double fillAlpha = 0.10;

  /// Short text.
  final String label;

  /// Color meaning.
  final StatusTone tone;

  /// Tighter height and padding, for non-interactive uses such as the share
  /// card image.
  final bool dense;

  /// Smaller text (11 sp) and tighter padding, for several chips on one line
  /// (the bag row); implies [dense].
  final bool compact;

  /// Lines the text may take; more than one wraps instead of ellipsizing the
  /// first line (long guided text).
  final int maxLines;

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
      StatusTone.secondary => (scheme.secondary, Colors.transparent),
      StatusTone.primary => (scheme.primary, Colors.transparent),
    };
    final fill = switch (tone) {
      StatusTone.secondary => scheme.secondary.withValues(alpha: fillAlpha),
      StatusTone.primary => scheme.primary.withValues(alpha: fillAlpha),
      _ => Colors.transparent,
    };
    final textTheme = Theme.of(context).textTheme;
    final textStyle = compact ? textTheme.labelSmall : textTheme.labelMedium;
    final dense = this.dense || compact;
    // The icon lives inside the label, so the chip's own symmetric padding
    // puts it as far from the start border as the text is from the end one.
    final iconSize = MediaQuery.textScalerOf(context)
        .scale(textStyle?.fontSize ?? 14);
    // Dense chips shave height off Material's 32 dp minimum (it applies half
    // of the density offset, on top of 2 dp); choose it so the chip is 26 dp
    // at normal text and grows with large text.
    final lineHeight = MediaQuery.textScalerOf(context)
        .scale((textStyle?.fontSize ?? 14) * (textStyle?.height ?? 1.5));
    final denseAdjust =
        2 * (math.max(26, lineHeight + 4) - math.max(32, lineHeight) - 2);
    final side = compact ? Sizes.compactChipPadding : Spacing.s;
    final labelText = Text(
      label,
      maxLines: maxLines,
      softWrap: maxLines > 1,
      overflow: TextOverflow.ellipsis,
    );
    final chip = Chip(
      label: icon == null
          ? labelText
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: Icon(icon, color: text, size: iconSize),
                ),
                const SizedBox(width: Spacing.xs),
                Flexible(child: labelText),
              ],
            ),
      labelStyle: textStyle?.copyWith(color: text),
      side: BorderSide(color: border),
      backgroundColor: fill,
      visualDensity: dense
          ? VisualDensity(horizontal: -4, vertical: denseAdjust / 4)
          : VisualDensity.compact,
      padding: dense || icon != null ? EdgeInsets.zero : null,
      labelPadding: dense || icon != null
          ? EdgeInsets.symmetric(horizontal: side)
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

/// A one-line [label] followed by an optional [tag] (a dense [StatusChip]).
/// Both ellipsize when space is short; below [Sizes.taggedLabelRow] the tag
/// moves under the label. Used by list rows and picker tiles (ADR-0043).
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
    final text = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    return LayoutBuilder(
      builder: (context, constraints) =>
          constraints.maxWidth >= Sizes.taggedLabelRow
          ? Row(
              children: [
                Flexible(flex: 2, child: text),
                const SizedBox(width: Spacing.s),
                Flexible(child: tag),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [text, tag],
            ),
    );
  }
}
