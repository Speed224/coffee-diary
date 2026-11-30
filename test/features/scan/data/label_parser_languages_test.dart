import 'package:coffee_diary/core/platform/ocr_page.dart';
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

Set<String> _offered(LabelScan scan, ScanField field) => {
  for (final s in scan.of(field)) s.itemId ?? s.text,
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
    for (final e in cases.entries) {
      test(e.key, () {
        expect(_picked(parse(e.value.$1)), e.value.$2);
      });
    }

    test('flavor words in each language', () {
      expect(
        _picked(parse(['Notas: fresa, limón'])),
        containsAll(['flavor:flavor:strawberry', 'flavor:flavor:lemon']),
      );
      expect(
        _picked(parse(['Notes de dégustation: fraise, citron'])),
        containsAll(['flavor:flavor:strawberry', 'flavor:flavor:lemon']),
      );
      expect(
        _picked(parse(['Geschmack: Erdbeere, Zitrone'])),
        containsAll(['flavor:flavor:strawberry', 'flavor:flavor:lemon']),
      );
      expect(
        _picked(parse(['Notas: morango, limão'])),
        containsAll(['flavor:flavor:strawberry', 'flavor:flavor:lemon']),
      );
    });

    test('roast keywords with typos in another language still hold', () {
      expect(_offered(parse(['Rostgrad: Dunkel']), ScanField.roastLevel), {
        'roastLevel:dark',
      });
    });
  });

  group('demonyms', () {
    test('adjectives name the origin', () {
      final expected = {
        'Ethiopian Yirgacheffe': 'origin:ET',
        'Colombian Supremo': 'origin:CO',
        'Brazilian Santos': 'origin:BR',
        'Kenyan AA': 'origin:KE',
        'Guatemalan Antigua': 'origin:GT',
        'Peruano': 'origin:PE',
        'Etiope': 'origin:ET',
        'Colombiano': 'origin:CO',
      };
      expected.forEach((text, id) {
        expect(
          _offered(parse([text]), ScanField.origin),
          contains(id),
          reason: text,
        );
      });
    });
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

    test('"Mel" and "Miel" alone never preselect honey', () {
      expect(parse(['Mel']).preselected, isEmpty);
      expect(parse(['Miel']).preselected, isEmpty);
    });

    test('made-in and roasted-in phrases never give an origin', () {
      for (final line in [
        'Hergestellt in Italien',
        'Tostado en España',
        'Torrado em Portugal',
        'Torréfié en France',
        'Roasted in USA',
        'Prodotto in Italia',
      ]) {
        expect(parse([line]).of(ScanField.origin), isEmpty, reason: line);
      }
    });

    test('weights, dates and lot numbers are not names or values', () {
      final scan = parse(['250 g', '03/2027', 'Lot 1234', 'Net weight 250 g']);
      expect(scan.preselected, isEmpty);
      expect(scan.of(ScanField.name), isEmpty);
    });

    test('"Single origin" is not an origin', () {
      expect(
        parse(['Single Origin Ethiopia']).of(ScanField.origin),
        isNotEmpty,
      );
      expect(parse(['Single Origin']).of(ScanField.origin), isEmpty);
    });
  });

  group('blends', () {
    test('two origins in the same field line preselect none', () {
      final scan = parse(['Origen: Brasil y Colombia', 'Proceso: Lavado']);
      expect(_offered(scan, ScanField.origin), {'origin:BR', 'origin:CO'});
      expect(_picked(scan).where((p) => p.startsWith('origin:')), isEmpty);
      expect(_picked(scan), contains('process:process:washed'));
    });

    test('a blend never gets filled over a filled origin either', () {
      final scan = parse(
        ['Herkunft: Brasilien, Kolumbien'],
        filled: {ScanField.origin},
      );
      expect(scan.preselected, isEmpty);
    });
  });

  group('known roaster', () {
    test('one typo of an existing roaster keeps the stored spelling', () {
      for (final typo in ['Caffe Alpin0', 'CAFFÈ ALPINO', 'Caffè Alpjno']) {
        final scan = parse([typo, 'Variety: SL28']);
        expect(_picked(scan), contains('roaster:Caffè Alpino'), reason: typo);
      }
    });

    test('more edits score lower; an unrelated name is not matched', () {
      double known(String text) =>
          parse([text])
              .of(ScanField.roaster)
              .firstWhere((s) => s.text == 'Caffè Alpino')
              .score;
      expect(known('Caffe Alpxxo'), lessThan(known('Caffe Alpino')));
      expect(
        parse(['Torrefazione Bianchi'])
            .of(ScanField.roaster)
            .where((s) => s.text == 'Caffè Alpino'),
        isEmpty,
      );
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

    test('blank lines in a page are tolerated', () {
      final scan = parseWith(lexicon, [
        pageOf(['', '   ', 'Process: Washed', '']),
      ]);
      expect(_picked(scan), {'process:process:washed'});
    });

    test('a page of one very long line does not hang or throw', () {
      final scan = parse([List.filled(400, 'cherry').join(' ')]);
      expect(scan.of(ScanField.flavor), hasLength(1));
    });
  });

  group('timing', () {
    test('300 lines parse well under the budget (margin recorded)', () {
      // Budget: 300 ms on a CI machine. Measured on a developer laptop:
      // 20-60 ms; the assertion keeps a margin of at least 5x on purpose.
      const samples = [
        'Origen: Colombia, Huila',
        'Aufbereitung: Gewaschen',
        'Notes de dégustation: chocolat, cerise et caramel',
        'Roasted by Hazel & Pine Coffee Roasters',
        'Torra média',
        'CAFÉ ESPECIAL 250 g',
        'Variedad: Caturra, Castillo, Typica',
        'Altitud 1850 msnm',
        'Consumir preferentemente antes de 03/2027',
        'Cuvée Printemps',
      ];
      final pages = [
        for (var p = 0; p < 3; p++)
          pageOf([
            for (var i = 0; i < 100; i++) samples[(i + p) % samples.length],
          ]),
      ];
      final times = <int>[];
      late LabelScan scan;
      for (var run = 0; run < 3; run++) {
        final watch = Stopwatch()..start();
        scan = parseWith(lexicon, pages);
        times.add(watch.elapsedMilliseconds);
      }
      times.sort();
      // ignore: avoid_print
      print('300-line parse ms (sorted of 3): $times');
      expect(scan.lines, hasLength(300));
      expect(times.first, lessThan(300));
    });

    test('empty and tiny pages parse instantly', () {
      final watch = Stopwatch()..start();
      parseWith(lexicon, [const OcrPage([])]);
      expect(watch.elapsedMilliseconds, lessThan(50));
    });
  });
}
