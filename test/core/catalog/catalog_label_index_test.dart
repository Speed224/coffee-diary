import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_label_index.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final index = builtInLabelIndex([
    for (final locale in AppLocalizations.supportedLocales)
      lookupAppLocalizations(locale),
  ]);

  test('a built-in label in any locale, folded, gives its key', () {
    expect(index[CatalogKind.process]!['washed'], 'washed');
    expect(index[CatalogKind.process]!['lavato'], 'washed');
    expect(index[CatalogKind.roastLevel]!['light'], 'light');
    expect(index[CatalogKind.origin]!['ethiopia'], 'ET');
    expect(index[CatalogKind.process]!['geisha'], isNull);
  });

  test('every built-in key is reachable from some label', () {
    for (final kind in CatalogKind.values) {
      expect(index[kind]!.values.toSet(), containsAll(kind.builtInKeys));
    }
  });
}
