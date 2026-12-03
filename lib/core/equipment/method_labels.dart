import 'package:material_ui/material_ui.dart';

import '../db/app_database.dart';
import '../l10n/l10n.dart';
import 'brew_field.dart';
import 'equipment_order.dart';
import 'method_icon.dart';

/// Display name of [method]: localized for built-ins (the raw key when the
/// translation is missing), the typed name for custom methods.
String methodLabel(AppLocalizations l10n, BrewMethod method) {
  final key = method.builtInKey;
  if (key == null) return method.name ?? '';
  final label = l10n.brewMethodName(key);
  return label.isEmpty ? key : label;
}

/// Sorts [methods]: those in [lastUsed] first (latest first), then by the
/// user's order (`sortOrder`), ties in the default order
/// ([compareDefaultMethods] on the localized label).
List<BrewMethod> sortMethods(
  List<BrewMethod> methods,
  AppLocalizations l10n, {
  Map<String, DateTime> lastUsed = const {},
}) {
  String label(BrewMethod m) => methodLabel(l10n, m);
  return [...methods]..sort((a, b) {
    final ua = lastUsed[a.id];
    final ub = lastUsed[b.id];
    if (ua != null || ub != null) {
      if (ua == null) return 1;
      if (ub == null) return -1;
      final c = ub.compareTo(ua);
      if (c != 0) return c;
    }
    return compareMethods(a, b, labelOf: label);
  });
}

/// Localized name of a value or timer phase (the UI says "Coffee in cup" for beverage).
String brewFieldLabel(AppLocalizations l10n, BrewField field) =>
    l10n.brewField(field.name);

/// The icon glyph of a [MethodIcon]; the one exhaustive enum-to-icon switch.
IconData methodIconData(MethodIcon icon) => switch (icon) {
  MethodIcon.cup => Icons.local_cafe_outlined,
  MethodIcon.pourOver => Icons.filter_alt_outlined,
  MethodIcon.machine => Icons.coffee_maker_outlined,
  MethodIcon.press => Icons.compress,
  MethodIcon.siphon => Icons.science_outlined,
  MethodIcon.kettle => Icons.emoji_food_beverage_outlined,
  MethodIcon.drop => Icons.water_drop_outlined,
  MethodIcon.cold => Icons.ac_unit,
};

/// Accessible name of a method icon (tooltips, semantics).
String methodIconLabel(AppLocalizations l10n, MethodIcon icon) =>
    l10n.methodIconName(icon.name);
