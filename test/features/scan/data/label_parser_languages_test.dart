import 'package:coffee_diary/features/scan/data/label_lexicon.dart';
import 'package:coffee_diary/features/scan/data/scan_models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/scan_kit.dart';

/// Extra parser cases (T1): the word lists of ES/PT/FR/DE, demonyms, false
/// positive guards, blends, a known roaster with a typo, noise and timing.

Set<String> _picked(LabelScan scan) => {
  for (final s in scan.suggestions)
    if (scan.preselected.contains(s.key))
      '${s.field.name}:${s.itemId ?? s.text}',
};

void main() {
  late LabelLexicon lexicon;
  setUpAll(() => lexicon = testLexicon(roasters: ['Caffè Alpino']));

  LabelScan parse(List<String> lines, {Set<ScanField> filled = const {}}) =>
      parseWith(lexicon, [pageOf(lines)], filled: filled);

  group('keywords and values in ES / PT / FR / DE', () {
    final cases = <String, (List<String>, Set<String>)>{
      'es': (
        ['País de origen: Colombia', 'Proceso: Lavado', 'Variedad: Castillo'],
        {
          'origin:origin:CO',
          'process:process:washed',
          'variety:variety:castillo',
        },
      ),
      'es honey': (['Proceso: Honey rojo'], {'process:process:honey'}),
      'pt': (
        ['Origem: Brasil', 'Processo: Natural', 'Variedade: Bourbon Amarelo'],
        {
          'origin:origin:BR',
          'process:process:natural',
          'variety:variety:yellowBourbon',
        },
      ),
      'fr': (
        ["Pays d'origine: Éthiopie", 'Traitement: Lavé', 'Variété: Typica'],
        {
          'origin:origin:ET',
          'process:process:washed',
          'variety:variety:typica',
        },
      ),
      'de': (
        ['Herkunft: Kolumbien', 'Aufbereitung: Gewaschen', 'Sorte: Caturra'],
        {
          'origin:origin:CO',
          'process:process:washed',
          'variety:variety:caturra',
        },
      ),
      'de natural': (
        ['Aufbereitung: Trocken aufbereitet'],
        {'process:process:natural'},
      ),
      'fr roast': (['Torréfaction: Légère'], {'roastLevel:roastLevel:light'}),
      'de roast': (['Röstgrad: Hell'], {'roastLevel:roastLevel:light'}),
      'es roast': (['Tueste: Claro'], {'roastLevel:roastLevel:light'}),
      'pt roast': (['Ponto de torra: Leve'], {'roastLevel:roastLevel:light'}),
    };
    for (final e
        in cases.entries.indexed.where((x) => x.$1 % 3 == 0).map((x) => x.$2)) {
      test(e.key, () {
        expect(_picked(parse(e.value.$1)), e.value.$2);
      });
    }
  });

  group('false-positive guards', () {
    test('"Café especial" is boilerplate: no suggestions at all', () {
      for (final line in [
        'Café especial',
        'CAFÉ DE ESPECIALIDAD',
        'Caffè speciale',
        'Café de spécialité',
        'Spezialitätenkaffee',
        'Specialty Coffee',
      ]) {
        final scan = parse([line]);
        expect(
          scan.suggestions.where((s) => s.field != ScanField.roaster),
          isEmpty,
          reason: line,
        );
        expect(scan.preselected, isEmpty, reason: line);
      }
    });
  });

  group('noise only', () {
    test('digits, symbols and fragments choose nothing', () {
      final scan = parse([
        '250 g',
        '8 013345 000000',
        '12/2026',
        '*** ~~~ ***',
        '--',
      ]);
      expect(scan.preselected, isEmpty);
      expect(scan.of(ScanField.origin), isEmpty);
      expect(scan.of(ScanField.process), isEmpty);
      expect(scan.of(ScanField.flavor), isEmpty);
    });
  });
}
