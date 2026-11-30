import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_labels.dart';
import 'package:coffee_diary/features/scan/data/label_aliases.dart';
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

  test('aliases are never blank and every origin key has some words', () {
    for (final e in labelAliases.entries) {
      for (final list in e.value.values) {
        expect(list, isNotEmpty);
        for (final alias in list) {
          expect(foldText(alias), isNotEmpty, reason: alias);
        }
      }
    }
    // Every origin is covered by its EN/IT labels; aliases add ES/PT/FR/DE
    // names where they differ: spot-check the ones the spec names.
    final origin = labelAliases[CatalogKind.origin]!;
    for (final key in ['CI', 'CD', 'PG', 'TL', 'US', 'MM', 'DO']) {
      expect(origin[key], isNotEmpty, reason: key);
    }
  });

  test('no keyword of one field is an alias of another field', () {
    final aliasFields = <String, ScanField>{};
    for (final e in labelAliases.entries) {
      final field = ScanField.forKind(e.key);
      for (final list in e.value.values) {
        for (final alias in list) {
          aliasFields[_compact(alias)] = field;
        }
      }
    }
    for (final e in fieldKeywords.entries) {
      for (final kw in e.value) {
        final other = aliasFields[_compact(kw)];
        expect(
          other == null || other == e.key,
          isTrue,
          reason: 'keyword "$kw" of ${e.key.name} is an alias of $other',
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

  test('every keyword field except name has words in all six languages', () {
    const samples = <ScanField, Map<String, String>>{
      ScanField.roaster: {
        'en': 'roasted by',
        'it': 'torrefatto da',
        'es': 'tostado por',
        'pt': 'torrado por',
        'fr': 'torréfié par',
        'de': 'geröstet von',
      },
      ScanField.origin: {
        'en': 'origin',
        'it': 'origine',
        'es': 'origen',
        'pt': 'origem',
        'fr': 'pays',
        'de': 'herkunft',
      },
      ScanField.process: {
        'en': 'process',
        'it': 'lavorazione',
        'es': 'proceso',
        'pt': 'processamento',
        'fr': 'traitement',
        'de': 'aufbereitung',
      },
      ScanField.roastLevel: {
        'en': 'roast level',
        'it': 'tostatura',
        'es': 'tueste',
        'pt': 'torra',
        'fr': 'torréfaction',
        'de': 'röstung',
      },
      ScanField.variety: {
        'en': 'variety',
        'it': 'varietà',
        'es': 'variedad',
        'pt': 'variedade',
        'fr': 'variété',
        'de': 'sorte',
      },
      ScanField.flavor: {
        'en': 'notes',
        'it': 'sentori',
        'es': 'notas',
        'pt': 'notas',
        'fr': 'notes de dégustation',
        'de': 'geschmack',
      },
      ScanField.region: {
        'en': 'region',
        'it': 'regione',
        'es': 'departamento',
        'pt': 'região',
        'fr': 'zone',
        'de': 'gebiet',
      },
      ScanField.farm: {
        'en': 'farm',
        'it': 'azienda agricola',
        'es': 'finca',
        'pt': 'fazenda',
        'fr': 'ferme',
        'de': 'erzeuger',
      },
    };
    for (final field in ScanField.values.where((f) => f != ScanField.name)) {
      final folded = {for (final k in fieldKeywords[field]!) _compact(k)};
      expect(folded, isNotEmpty, reason: field.name);
      for (final e in samples[field]!.entries) {
        expect(
          folded,
          contains(_compact(e.value)),
          reason: '${field.name}/${e.key}: ${e.value}',
        );
      }
    }
    expect(fieldKeywords.containsKey(ScanField.name), isFalse);
  });

  test(
    'boilerplate, negative phrases and roaster words cover all languages',
    () {
      final boiler = {for (final b in boilerplateWords) _compact(b)};
      for (final w in [
        'single origin',
        'monorigine',
        'whole bean',
        'in grani',
        'peso netto',
        'granos enteros',
        'grains entiers',
        'ganze bohne',
        'best before',
        'lotto',
      ]) {
        expect(boiler, contains(_compact(w)), reason: w);
      }
      final negative = {for (final b in originNegativePhrases) _compact(b)};
      for (final w in [
        'roasted in',
        'tostato in',
        'made in',
        'prodotto in',
        'imported by',
        'importato da',
        'tostado en',
        'torrado em',
        'gerostet in',
      ]) {
        expect(negative, contains(_compact(w)), reason: w);
      }
      expect(roasterWords, isNotEmpty);
    },
  );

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

  test('aliases reach the lexicon and flag their own keywords', () {
    final lexicon = testLexicon();
    final hit = lexicon.exact[_compact('Äthiopien')]!;
    expect(hit.single.itemId, 'origin:ET');
    final medium = lexicon.exact[_compact('medium roast')]!.single;
    expect(medium.hasKeyword, isTrue);
    expect(lexicon.exact[_compact('Medium-light')]!.single.hasKeyword, isFalse);
    expect(lexicon.exact[_compact('SL 28')]!.single.itemId, 'variety:sl28');
  });
}
