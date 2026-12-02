import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_labels.dart';
import 'package:coffee_diary/features/scan/data/label_aliases.dart';
import 'package:coffee_diary/features/scan/data/label_bag_words.dart';
import 'package:coffee_diary/features/scan/data/label_keywords.dart';
import 'package:coffee_diary/features/scan/data/scan_models.dart';
import 'package:coffee_diary/features/scan/data/text_fold.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/scan_kit.dart';

String _compact(String s) => foldText(s).replaceAll(' ', '');

void main() {
  test('every alias key is a built-in key of its kind', () {
    for (final e in labelAliases.entries) {
      for (final key in e.value.keys) {
        expect(
          e.key.builtInKeys,
          contains(key),
          reason: '${e.key.name} alias for unknown key $key',
        );
      }
    }
  });

  test('a keyword belongs to one field only', () {
    final seen = <String, ScanField>{};
    for (final e in fieldKeywords.entries) {
      for (final kw in e.value) {
        final c = _compact(kw);
        expect(seen[c], anyOf(isNull, e.key), reason: '"$kw"');
        seen[c] = e.key;
      }
    }
  });

  test('every built-in label in EN and IT reaches the lexicon', () {
    final lexicon = testLexicon();
    for (final l10n in allL10ns()) {
      for (final kind in CatalogKind.values) {
        for (final key in kind.builtInKeys) {
          final label = catalogBuiltInLabel(l10n, kind, key);
          final id = '${kind.name}:$key';
          final entries = lexicon.exact[_compact(label)] ?? const [];
          expect(
            entries.any((e) => e.itemId == id),
            isTrue,
            reason: '${l10n.localeName} $id "$label"',
          );
        }
      }
    }
  });

  test('bag words: a heading is roast or expiry, every month is named', () {
    final roast = roastDateHeadings.map(_compact).toSet();
    expect(expiryHeadings.map(_compact).where(roast.contains), isEmpty);
    expect(monthNames.values.toSet(), {for (var m = 1; m <= 12; m++) m});
    expect(monthNames.keys.where((k) => k != foldText(k)), isEmpty);
  });

  test('altitude words: headings are not roast words, units are distinct '
      'by their letters and metres or feet only (ADR-0042)', () {
    final roast = roastDateHeadings.map(_compact).toSet();
    expect(altitudeHeadings.map(_compact).where(roast.contains), isEmpty);
    final letters = altitudeUnits.keys.map(
      (k) => k.toLowerCase().replaceAll(RegExp(r'[.\s]'), ''),
    );
    expect(letters.toSet(), hasLength(altitudeUnits.length));
    expect(altitudeUnits.values.toSet(), {1, 0.3048});
  });
}
