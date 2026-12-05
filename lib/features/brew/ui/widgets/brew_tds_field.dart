import 'package:material_ui/material_ui.dart';

import '../../../../core/brew/brew_labels.dart';
import '../../../../core/brew/extraction.dart';
import '../../../../core/equipment/brew_values.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/number_field.dart';
import '../../../../core/utils/numbers.dart';

/// The text a TDS field starts with: [tds] in [locale], empty for none.
String tdsInitialText(String locale, double? tds) =>
    tds == null ? '' : formatTds(locale, tds);

/// The TDS field with its live helper: the extraction yield, or the hint to
/// enter Coffee in cup first (R19).
class BrewTdsField extends StatelessWidget {
  /// Creates the field on [controller]; [values] are the brew's other values.
  const BrewTdsField({
    required this.controller,
    required this.values,
    super.key,
  });

  /// The TDS text.
  final TextEditingController controller;

  /// The dose and the coffee in cup the extraction is computed from.
  final BrewValues values;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final l10n = context.l10n;
      final tds = parseDecimal(controller.text);
      final ey = extractionYield(
        tds: tds,
        beverage: values.beverageGrams,
        dose: values.doseGrams,
      );
      final helper = ey != null
          ? brewExtractionText(
              l10n,
              Localizations.localeOf(context).toString(),
              ey,
            )
          : tds != null && values.beverageGrams == null
          ? l10n.brewExtractionNeedsCup
          : null;
      return NumberField(
        label: l10n.fieldTds,
        controller: controller,
        decimals: tdsDecimals,
        min: tdsMin,
        max: tdsMax,
        suffixText: l10n.unitPercentSuffix,
        helperText: helper,
      );
    },
  );
}
