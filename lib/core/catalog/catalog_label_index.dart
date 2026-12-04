import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/l10n.dart';
import '../sync/sync_ids.dart';
import 'catalog_kind.dart';
import 'catalog_labels.dart';

/// Per kind, the name key ([syncNameKey]) of every built-in label in every
/// locale of [l10ns], to the built-in key. The one place that lists built-in
/// labels in all languages: sync skips values with such a label, a coffee
/// link resolves a label to the built-in. If two keys share a label the first
/// in key order wins.
Map<CatalogKind, Map<String, String>> builtInLabelIndex(
  List<AppLocalizations> l10ns,
) => {
  for (final kind in CatalogKind.values)
    kind: {
      for (final l10n in l10ns)
        for (final key in kind.builtInKeys.reversed)
          syncNameKey(catalogBuiltInLabel(l10n, kind, key)): key,
    },
};

/// [builtInLabelIndex] for every supported locale.
final builtInLabelIndexProvider =
    Provider<Map<CatalogKind, Map<String, String>>>(
      (ref) => builtInLabelIndex([
        for (final locale in AppLocalizations.supportedLocales)
          lookupAppLocalizations(locale),
      ]),
    );
