import 'package:material_ui/material_ui.dart';

import '../../../../core/brew/grind_hints.dart';
import '../../../../core/db/app_database.dart';
import '../../../../core/equipment/brew_values.dart';
import '../../../../core/equipment/brew_values_format.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/chips_field.dart';
import '../../../../core/ui/tokens.dart';
import '../../../../core/utils/numbers.dart';

/// "Used with this coffee": the [hints] as chips under the grind setting,
/// the one equal to the typed [values] selected; a tap calls [onPicked].
class GrindHintChips extends StatelessWidget {
  const GrindHintChips({
    required this.hints,
    required this.values,
    required this.onPicked,
    this.grinder,
    super.key,
  });

  final List<GrindHint> hints;

  /// What the form holds now.
  final BrewValues values;

  final ValueChanged<GrindHint> onPicked;

  /// The grinder of the hints, for its dial text.
  final Grinder? grinder;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final typed = values.grindSetting?.trim();
    final current = (
      typed == null || typed.isEmpty ? null : typed,
      values.grindClicks,
      values.grindRpm,
    );
    String label(GrindHint h) {
      final grind = grindValueText(
        l10n,
        BrewValues(
          grindSetting: h.setting,
          grindClicks: h.clicks,
          grindRpm: h.rpm,
        ),
        grinder: grinder,
      );
      final score = h.averageScore;
      if (score == null) return grind ?? '';
      final shown = formatFieldDecimal(locale, score);
      return '$grind · ${l10n.brewGrindHintScore(shown)}';
    }

    return Padding(
      padding: const EdgeInsets.only(top: Spacing.m),
      child: ChipsField<GrindHint>(
        label: l10n.brewGrindHintsLabel,
        options: hints,
        selected: {
          for (final h in hints)
            if ((h.setting, h.clicks, h.rpm) == current) h,
        },
        labelOf: label,
        onChanged: (picked) => onPicked(picked.single),
      ),
    );
  }
}
