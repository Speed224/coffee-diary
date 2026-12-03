import 'package:material_ui/material_ui.dart';

import '../brew/pour_grams.dart';
import '../l10n/l10n.dart';
import 'number_field.dart';
import 'tokens.dart';

/// The grams field of one pour or of the bloom water: 0–5000 g, one
/// decimal (the [checkPourGrams] limits).
class PourGramsField extends StatelessWidget {
  /// Creates the field; [label] defaults to "Grams".
  const PourGramsField({required this.controller, this.label, super.key});

  /// Holds the typed grams.
  final TextEditingController controller;

  /// Field label.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return NumberField(
      label: label ?? l10n.pourGramsLabel,
      controller: controller,
      decimals: pourGramsDecimals,
      min: 0,
      max: maxPourGrams,
      suffixText: l10n.unitGramsSuffix,
    );
  }
}

/// One row of a pours block on the brew form: what happened (label, then
/// the time and split under it, wrapping on narrow screens) and a
/// [PourGramsField] at the end.
class PourGramsRow extends StatelessWidget {
  /// Creates the row.
  const PourGramsRow({
    required this.label,
    required this.time,
    required this.controller,
    this.split,
    this.icon,
    this.tint,
    super.key,
  });

  /// Row label: "Blooming" or the pour number.
  final String label;

  /// The time or interval, formatted.
  final String time;

  /// Text after the time; omitted when null.
  final String? split;

  /// Optional leading icon.
  final IconData? icon;

  /// Color of icon and label.
  final Color? tint;

  /// Holds the typed grams.
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    return Row(
      spacing: Spacing.s,
      children: [
        if (icon != null) Icon(icon, size: 20, color: tint),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: text.bodyLarge?.copyWith(color: tint)),
              Text(
                [time, ?split].join(' · '),
                style: text.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          width: Sizes.pourGramsField,
          child: PourGramsField(controller: controller),
        ),
      ],
    );
  }
}
