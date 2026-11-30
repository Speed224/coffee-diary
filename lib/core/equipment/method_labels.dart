import 'package:material_ui/material_ui.dart';

import '../db/app_database.dart';
import '../l10n/l10n.dart';
import 'brew_field.dart';
import 'brew_method_config.dart';
import 'built_in_method.dart';
import 'method_icon.dart';

/// Display name of [method]: localized for built-ins (the raw key when the
/// translation is missing), the typed name for custom methods.
String methodLabel(AppLocalizations l10n, BrewMethod method) {
  final key = method.builtInKey;
  if (key == null) return method.name ?? '';
  final label = l10n.brewMethodName(key);
  return label.isEmpty ? key : label;
}

/// Sorts [methods]: those in [lastUsed] first (latest first), then built-ins
/// in [BuiltInMethod] order (unknown keys after them), then custom methods by
/// lower-cased label.
List<BrewMethod> sortMethods(
  List<BrewMethod> methods,
  AppLocalizations l10n, {
  Map<String, DateTime> lastUsed = const {},
}) {
  final keys = [for (final m in BuiltInMethod.values) m.name];
  int rank(BrewMethod m) {
    if (!m.isBuiltIn) return keys.length + 1;
    final at = keys.indexOf(m.builtInKey!);
    return at < 0 ? keys.length : at;
  }

  String label(BrewMethod m) => methodLabel(l10n, m).toLowerCase();
  return [...methods]..sort((a, b) {
    final ua = lastUsed[a.id];
    final ub = lastUsed[b.id];
    if (ua != null || ub != null) {
      if (ua == null) return 1;
      if (ub == null) return -1;
      final c = ub.compareTo(ua);
      if (c != 0) return c;
    }
    final r = rank(a).compareTo(rank(b));
    return r != 0 ? r : label(a).compareTo(label(b));
  });
}

/// Localized name of a value or timer phase (the UI says "Yield" for beverage).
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
