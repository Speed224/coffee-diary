import '../../../core/catalog/catalog_kind.dart';
import '../../../core/catalog/catalog_labels.dart';
import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import 'label_aliases.dart';
import 'label_lexicon.dart';
import 'scan_models.dart';

/// Builds the lexicon from the live catalog (ADR-0024).
///
/// Every catalog item, built-in and custom, the built-in labels in every
/// [l10ns] locale, [aliases], the user's [roasters] and coffee [names]
/// (ADR-0046). Lives apart from
/// `label_lexicon.dart` so the parser itself never touches localizations or
/// the database; the result is plain data that can be sent to an isolate.
LabelLexicon buildLabelLexicon({
  required List<CatalogItem> items,
  required List<AppLocalizations> l10ns,
  required Iterable<String> roasters,
  Iterable<String> names = const [],
  Map<CatalogKind, Map<String, List<String>>> aliases = labelAliases,
}) {
  final terms = <LexiconTerm>[];
  for (final item in items) {
    final field = ScanField.forKind(item.kind);
    final key = item.builtInKey;
    if (key == null) {
      final label = item.label;
      if (label != null) terms.add(LexiconTerm(field, item.id, label));
      continue;
    }
    for (final l10n in l10ns) {
      final label = catalogBuiltInLabel(l10n, item.kind, key);
      // The helper falls back to the raw key; "ET" is not a label of Ethiopia.
      if (label.isEmpty || label == key) continue;
      terms.add(LexiconTerm(field, item.id, label));
    }
    for (final alias in aliases[item.kind]?[key] ?? const <String>[]) {
      terms.add(LexiconTerm(field, item.id, alias));
    }
  }
  for (final (field, texts) in [
    (ScanField.roaster, roasters),
    (ScanField.name, names),
  ]) {
    for (final text in texts) {
      final name = text.trim();
      if (name.isNotEmpty) terms.add(LexiconTerm(field, name, name));
    }
  }
  return LabelLexicon.fromTerms(terms);
}
