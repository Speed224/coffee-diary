import '../db/app_database.dart';
import '../l10n/l10n.dart';
import '../utils/fold.dart';
import 'catalog_kind.dart';

/// Localized title of a catalog kind (field label, sheet title).
String catalogKindTitle(AppLocalizations l10n, CatalogKind kind) =>
    l10n.catalogKind(kind.name);

/// Localized label of a built-in [key]; falls back to the raw key when unknown.
///
/// This is the only `switch` over [CatalogKind] that reaches the ARB getters.
String catalogBuiltInLabel(
  AppLocalizations l10n,
  CatalogKind kind,
  String key,
) {
  final label = switch (kind) {
    CatalogKind.origin => l10n.catalogOrigin(key),
    CatalogKind.process => l10n.catalogProcess(key),
    CatalogKind.roastLevel => l10n.catalogRoastLevel(key),
    CatalogKind.variety => l10n.catalogVariety(key),
    CatalogKind.flavor => l10n.catalogFlavor(key),
    CatalogKind.species => l10n.catalogSpecies(key),
  };
  return label.isEmpty ? key : label;
}

/// Display label of [item]: localized for built-ins, the typed text for customs.
String catalogLabel(AppLocalizations l10n, CatalogItem item) {
  final key = item.builtInKey;
  return key == null
      ? item.label ?? ''
      : catalogBuiltInLabel(l10n, item.kind, key);
}

/// Section header of [item] in a grouped picker: the label of its tree root for
/// built-ins, "Added by you" for customs; null when the kind has no tree.
String? catalogGroupLabel(AppLocalizations l10n, CatalogItem item) {
  final kind = item.kind;
  if (kind.builtInParents.isEmpty) return null;
  final key = item.builtInKey;
  return key == null
      ? l10n.catalogCustomGroup
      : catalogBuiltInLabel(l10n, kind, kind.rootOf(key));
}

/// Sorts same-kind [items]: by label, or built-ins in key order then customs.
List<CatalogItem> sortCatalog(List<CatalogItem> items, AppLocalizations l10n) {
  if (items.isEmpty) return const [];
  final kind = items.first.kind;
  int byLabel(CatalogItem a, CatalogItem b) =>
      compareFolded(catalogLabel(l10n, a), catalogLabel(l10n, b));
  if (kind.sortByLabel) return [...items]..sort(byLabel);
  final order = kind.builtInKeys;
  int rank(CatalogItem i) {
    final at = i.builtInKey == null ? -1 : order.indexOf(i.builtInKey!);
    return i.builtInKey == null
        ? order.length + 1
        : (at < 0 ? order.length : at);
  }

  return [...items]..sort((a, b) {
    final r = rank(a).compareTo(rank(b));
    return r != 0 ? r : byLabel(a, b);
  });
}
