// Generates the label file of the coffee link web page (ADR-0050, spec R15 7.1):
// every built-in catalog key with its English and Italian label, read from the
// ARB through `catalogBuiltInLabel`, so the page never has its own copy.
//
// Run from the repo root (see docs/specs/r15-coffee-qr-import.md section 7.1):
//
//   COFFEE_CATALOG_OUT=../Portfolio/src/data/coffee-diary-catalog.json \
//     flutter test tool/web/catalog_labels_test.dart
//
// Without COFFEE_CATALOG_OUT the file goes to build/web/coffee-diary-catalog.json.
// Copy it into the website repo again whenever built-in values or their labels change.

import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_labels.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('writes the built-in labels of every catalog kind (en + it)', () {
    final l10n = {
      'en': lookupAppLocalizations(const Locale('en')),
      'it': lookupAppLocalizations(const Locale('it')),
    };
    final out = <String, Map<String, Map<String, String>>>{
      for (final kind in CatalogKind.values)
        kind.name: {
          for (final lang in l10n.keys)
            lang: {
              for (final key in kind.builtInKeys)
                key: catalogBuiltInLabel(l10n[lang]!, kind, key),
            },
        },
    };
    final path =
        Platform.environment['COFFEE_CATALOG_OUT'] ??
        'build/web/coffee-diary-catalog.json';
    final file = File(path)..parent.createSync(recursive: true);
    file.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(out)}\n',
    );
    // The website keeps a copy: it must be the file this test writes.
    final web = File('../Portfolio/src/data/coffee-diary-catalog.json');
    if (web.existsSync()) {
      expect(web.readAsStringSync(), file.readAsStringSync());
    }
    expect(out['origin']!['en']!['ET'], 'Ethiopia');
    expect(out['origin']!['it']!['ET'], 'Etiopia');
  });
}
