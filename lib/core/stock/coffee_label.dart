import '../catalog/catalog_labels.dart';
import '../catalog/country_flag.dart';
import '../db/app_database.dart';
import '../l10n/l10n.dart';
import '../ui/coffee_label_art.dart';
import '../utils/text.dart';
import 'label_color.dart';

/// The colour a coffee's label is drawn in: the chosen one, else the
/// Automatic colour derived from name and roaster (ADR-0052).
LabelColor effectiveLabelColor(Coffee coffee) =>
    LabelColor.tryParse(coffee.labelColor) ??
    defaultLabelColor(coffee.name, coffee.roaster);

/// What the generated label of [coffee] shows. [origin] is its origin value
/// (null = none): flag emoji and label for a built-in country, the label alone
/// otherwise. Unsaved previews (import) use this too.
CoffeeLabelData coffeeLabelData(
  AppLocalizations l10n,
  Coffee coffee, {
  CatalogItem? origin,
}) {
  String? originLine;
  if (origin != null) {
    final label = catalogLabel(l10n, origin);
    final flag = countryFlag(origin.builtInKey);
    originLine = label.trim().isEmpty
        ? null
        : (flag == null ? label : '$flag $label');
  }
  return CoffeeLabelData(
    name: coffee.name,
    roaster: blankToNull(coffee.roaster),
    origin: originLine,
    color: effectiveLabelColor(coffee),
  );
}
