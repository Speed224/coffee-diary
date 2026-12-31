import 'package:material_ui/material_ui.dart';

import '../../../../core/brew/brew_labels.dart';
import '../../../../core/brew/extraction.dart';
import '../../../../core/equipment/brew_values.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/handed.dart';
import '../../../../core/ui/icon_action_button.dart';
import '../../../../core/ui/number_field.dart';
import '../../../../core/utils/numbers.dart';

/// The text a TDS field starts with: [tds] in [locale], empty for none.
String tdsInitialText(String locale, double? tds) =>
    tds == null ? '' : formatTds(locale, tds);

/// The TDS, a niche value at the end of the brew form (R25): an "Add TDS"
/// button that opens the field; a brew with a TDS shows the field at once.
/// Its live helper is the extraction yield, or the hint to enter Coffee in
/// cup first (R19).
class BrewTdsField extends StatefulWidget {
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
  State<BrewTdsField> createState() => _BrewTdsFieldState();
}

class _BrewTdsFieldState extends State<BrewTdsField> {
  late final bool _filled = widget.controller.text.isNotEmpty;
  bool _added = false;

  String? _helper(BuildContext context) {
    final l10n = context.l10n;
    final tds = parseDecimal(widget.controller.text);
    final ey = extractionYield(
      tds: tds,
      beverage: widget.values.beverageGrams,
      dose: widget.values.doseGrams,
    );
    if (ey != null) {
      final locale = Localizations.localeOf(context).toString();
      return brewExtractionText(l10n, locale, ey);
    }
    return tds != null && widget.values.beverageGrams == null
        ? l10n.brewExtractionNeedsCup
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (!_filled && !_added) {
      return HandedAlign(
        child: TextButton.icon(
          onPressed: () => setState(() => _added = true),
          icon: const Icon(addIcon),
          label: Text(l10n.brewAddTds),
        ),
      );
    }
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => NumberField(
        label: l10n.fieldTds,
        controller: widget.controller,
        autofocus: _added,
        decimals: tdsDecimals,
        min: tdsMin,
        max: tdsMax,
        suffixText: l10n.unitPercentSuffix,
        helperText: _helper(context),
      ),
    );
  }
}
