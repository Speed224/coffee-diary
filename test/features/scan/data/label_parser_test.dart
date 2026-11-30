import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_labels.dart';
import 'package:coffee_diary/core/platform/ocr_page.dart';
import 'package:coffee_diary/features/scan/data/label_lexicon.dart';
import 'package:coffee_diary/features/scan/data/label_parser.dart';
import 'package:coffee_diary/features/scan/data/scan_models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/scan_kit.dart';

/// `field:itemId-or-text` of the preselected suggestions.
Set<String> picked(LabelScan scan) => {
  for (final s in scan.suggestions)
    if (scan.preselected.contains(s.key)) _id(s),
};

/// `field:itemId-or-text` of all suggestions of [field].
Set<String> offered(LabelScan scan, ScanField field) => {
  for (final s in scan.of(field)) _id(s),
};

String _id(ScanSuggestion s) => '${s.field.name}:${s.itemId ?? s.text}';

ScanSuggestion only(LabelScan scan, ScanField field, [String? id]) =>
    scan.of(field).singleWhere((s) => id == null || s.itemId == id);

void main() {
  late LabelLexicon lexicon;

  setUpAll(() {
    lexicon = testLexicon(roasters: ['Caffè Alpino']);
  });

  LabelScan parse(
    List<String> lines, {
    Set<ScanField> filled = const {},
    LabelLexicon? lex,
  }) => parseWith(lex ?? lexicon, [pageOf(lines)], filled: filled);

  group('fixtures', () {
    test('en_specialty: front + back with key-value lines', () {
      final scan = parseWith(lexicon, loadOcr('en_specialty'));
      expect(picked(scan), {
        'roaster:Hazel & Pine Coffee Roasters',
        'name:Gatomba Hill',
        'origin:origin:KE',
        'process:process:washed',
        'roastLevel:roastLevel:light',
        'variety:variety:sl28',
        'variety:variety:sl34',
        'flavor:flavor:blackcurrant',
        'flavor:flavor:grapefruit',
        'flavor:flavor:brownSugar',
        'region:Nyeri',
        'farm:Karindundu Estate',
      });
      expect(
        offered(scan, ScanField.roaster),
        contains('roaster:Hazelandpine'),
      );
      expect(scan.lines, contains('Origin: Kenya'));
      expect(scan.lines.first, 'Hazel & Pine Coffee Roasters');
    });

    test('it_torrefazione: Origine/Lavorazione/Varietà/Sentori', () {
      final scan = parseWith(lexicon, loadOcr('it_torrefazione'));
      expect(picked(scan), {
        'roaster:Torrefazione Rossi',
        'name:Hambela',
        'origin:origin:ET',
        'process:process:natural',
        'roastLevel:roastLevel:medium',
        'variety:variety:ethiopianLandrace',
        'flavor:flavor:darkChocolate',
        'flavor:flavor:cherry',
        'flavor:flavor:jasmine',
      });
      // "Guji" on the origin line is an unknown value: offered as a region.
      expect(offered(scan, ScanField.region), {'region:Guji'});
      expect(
        offered(scan, ScanField.flavor),
        isNot(contains('flavor:flavor:chocolate')),
      );
    });

    test('es_pt: Spanish label', () {
      final scan = parseWith(lexicon, loadOcr('es_pt'));
      expect(picked(scan), {
        'roaster:Tostadores del Sur',
        'name:La Esperanza',
        'origin:origin:CO',
        'process:process:washed',
        'roastLevel:roastLevel:medium',
        'variety:variety:castillo',
        'flavor:flavor:milkChocolate',
        'flavor:flavor:orange',
        'flavor:flavor:brownSugar',
        'region:Huila',
        'farm:El Paraiso',
      });
    });

    test('pt_br: Portuguese label', () {
      final scan = parseWith(lexicon, loadOcr('pt_br'));
      expect(
        picked(scan),
        containsAll([
          'origin:origin:BR',
          'process:process:natural',
          'roastLevel:roastLevel:medium',
          'variety:variety:yellowBourbon',
          'flavor:flavor:chocolate',
          'flavor:flavor:almond',
          'flavor:flavor:caramel',
          'farm:Boa Vista',
        ]),
      );
      expect(picked(scan), isNot(contains('variety:variety:bourbon')));
      expect(offered(scan, ScanField.variety), {
        'variety:variety:yellowBourbon',
      });
    });

    test('de_herkunft: German label', () {
      final scan = parseWith(lexicon, loadOcr('de_herkunft'));
      expect(picked(scan), {
        'roaster:Rösterei Bergblick',
        'name:Kaffee No. 7',
        'origin:origin:ET',
        'process:process:washed',
        'roastLevel:roastLevel:light',
        'variety:variety:ethiopianLandrace',
        'flavor:flavor:darkChocolate',
        'flavor:flavor:blueberry',
        'flavor:flavor:jasmine',
      });
    });

    test('fr_origine: French label', () {
      final scan = parseWith(lexicon, loadOcr('fr_origine'));
      expect(picked(scan), {
        'roaster:Torréfacteur Les Deux Rives',
        'name:Cuvée Printemps',
        'origin:origin:CO',
        'process:process:washed',
        'roastLevel:roastLevel:medium',
        'variety:variety:caturra',
        'flavor:flavor:darkChocolate',
        'flavor:flavor:cherry',
        'flavor:flavor:caramel',
      });
    });

    test('messy: caps, typos, split name, "Roasted in USA", honey twice', () {
      final scan = parseWith(lexicon, loadOcr('messy'));
      expect(picked(scan), {
        'roaster:Sunrise Roasters',
        'name:Morning Glory',
        'origin:origin:ET',
        'process:process:honey',
        'variety:variety:sl28',
        'flavor:flavor:honey',
        'flavor:flavor:caramel',
        'flavor:flavor:plum',
        'region:Sidamo',
      });
      // "Roasted in USA" must not suggest the United States.
      expect(offered(scan, ScanField.origin), {'origin:origin:ET'});
      // The split name is offered both whole and in parts.
      expect(
        offered(scan, ScanField.name),
        containsAll(['name:Morning Glory', 'name:Morning', 'name:Glory']),
      );
    });

    test('blend: two origins, none preselected', () {
      final scan = parseWith(lexicon, loadOcr('blend'));
      expect(
        offered(scan, ScanField.origin),
        containsAll(['origin:origin:ET', 'origin:origin:CO']),
      );
      expect(picked(scan).where((p) => p.startsWith('origin:')), isEmpty);
      expect(picked(scan), contains('process:process:washed'));
      expect(picked(scan), contains('roastLevel:roastLevel:medium'));
      expect(picked(scan), contains('name:House Blend'));
    });

    test('known_roaster: stored spelling despite one OCR typo', () {
      final scan = parseWith(lexicon, loadOcr('known_roaster'));
      expect(picked(scan), {'roaster:Caffè Alpino', 'name:Miscela Rossa'});
      final known = scan
          .of(ScanField.roaster)
          .firstWhere((s) => s.text == 'Caffè Alpino');
      expect(known.score, closeTo(ScanScores.knownRoaster - 0.15, 1e-9));
    });

    test('noise_only: nothing is chosen, only a web guess is offered', () {
      final scan = parseWith(lexicon, loadOcr('noise_only'));
      expect(scan.preselected, isEmpty);
      expect(offered(scan, ScanField.roaster), {'roaster:Example'});
      expect(scan.suggestions, hasLength(1));
      expect(scan.suggestions.single.score, ScanScores.roasterWeb);
      expect(scan.lines, hasLength(6));
    });

    test('empty input gives an empty scan', () {
      for (final pages in [
        <OcrPage>[],
        [const OcrPage([])],
      ]) {
        final scan = parseWith(lexicon, pages);
        expect(scan.suggestions, isEmpty);
        expect(scan.preselected, isEmpty);
        expect(scan.lines, isEmpty);
      }
    });
  });

  group('scores', () {
    double score(List<String> lines, ScanField f, String id) =>
        only(parse(lines), f, id).score;

    test('exact, one edit, two edits', () {
      expect(
        score(['Process: Washed'], ScanField.process, 'process:washed'),
        closeTo(ScanScores.exact + ScanScores.context, 1e-9),
      );
      expect(
        score(['Ethiopla'], ScanField.origin, 'origin:ET'),
        closeTo(ScanScores.oneEdit, 1e-9),
      );
      expect(
        score(
          ['Notes: ciocco1ato fondenle'],
          ScanField.flavor,
          'flavor:darkChocolate',
        ),
        closeTo(ScanScores.twoEdits + ScanScores.context, 1e-9),
      );
    });

    test('no fuzzy match below six letters or beyond the limit', () {
      expect(
        parse(['Keny']).suggestions.where((s) => s.field == ScanField.origin),
        isEmpty,
      );
      expect(
        parse(['Ethopla']).suggestions
            .where((s) => s.field == ScanField.origin),
        isEmpty,
      );
    });

    test('context line adds, other context subtracts', () {
      expect(
        score(['Origin: Kenya'], ScanField.origin, 'origin:KE'),
        closeTo(0.9, 1e-9),
      );
      expect(
        score(['Origine: Kenya'], ScanField.origin, 'origin:KE'),
        closeTo(0.9, 1e-9),
      );
      expect(
        score(['Notes: Kenya'], ScanField.origin, 'origin:KE'),
        closeTo(0.3, 1e-9),
      );
    });

    test('keywords tolerate typos', () {
      expect(
        score(['Origln: Kenya'], ScanField.origin, 'origin:KE'),
        closeTo(0.9, 1e-9),
      );
    });

    test('ambiguous across kinds is penalized', () {
      final scan = parse(['Honey']);
      expect(
        only(scan, ScanField.process, 'process:honey').score,
        closeTo(0.4, 1e-9),
      );
      expect(
        only(scan, ScanField.flavor, 'flavor:honey').score,
        closeTo(0.4, 1e-9),
      );
      expect(scan.preselected, isEmpty);
      // With a heading the right kind wins and the other is dropped.
      final ctx = parse(['Process: Honey']);
      expect(ctx.of(ScanField.flavor), isEmpty);
      expect(only(ctx, ScanField.process).score, closeTo(0.9, 1e-9));
    });

    test('roast words need context unless they hold a keyword', () {
      expect(
        score(['Medium'], ScanField.roastLevel, 'roastLevel:medium'),
        closeTo(0.4, 1e-9),
      );
      expect(
        score(['Medium roast'], ScanField.roastLevel, 'roastLevel:medium'),
        closeTo(0.9, 1e-9),
      );
      expect(
        score(['Roast: Medium'], ScanField.roastLevel, 'roastLevel:medium'),
        closeTo(0.9, 1e-9),
      );
      expect(parse(['Medium']).preselected, isEmpty);
    });

    test('negative phrase drops an origin', () {
      expect(parse(['Roasted in Brazil']).suggestions, isEmpty);
      expect(parse(['Made in Italy']).suggestions, isEmpty);
      expect(
        score(['Brazil'], ScanField.origin, 'origin:BR'),
        closeTo(0.6, 1e-9),
      );
    });

    test('low OCR confidence subtracts', () {
      final scan = parseWith(lexicon, [
        const OcrPage([
          OcrLine(
            text: 'Washed',
            left: .1,
            top: .1,
            width: .3,
            height: .03,
            confidence: 0.3,
          ),
        ]),
      ]);
      expect(only(scan, ScanField.process).score, closeTo(0.3, 1e-9));
    });

    test(
      'repeats add a little, up to a cap, and merge into one suggestion',
      () {
        expect(
          score(['Washed', 'Washed'], ScanField.process, 'process:washed'),
          closeTo(0.45, 1e-9),
        );
        final many = parse(['Washed', 'washed', 'WASHED', 'Washed', 'Washed']);
        expect(many.of(ScanField.process), hasLength(1));
        expect(only(many, ScanField.process).score, closeTo(0.5, 1e-9));
      },
    );

    test('score constants are pinned', () {
      expect(ScanScores.exact, 0.6);
      expect(ScanScores.oneEdit, 0.45);
      expect(ScanScores.twoEdits, 0.35);
      expect(ScanScores.context, 0.3);
      expect(ScanScores.keep, 0.3);
      expect(ScanScores.select, 0.6);
      expect(ScanScores.newValue, 0.5);
      expect(ScanScores.keyValue, 0.7);
      expect(ScanScores.knownRoaster, 0.9);
    });
  });

  group('matching', () {
    test('longest match wins', () {
      final yellow = parse(['Yellow Bourbon']);
      expect(offered(yellow, ScanField.variety), {
        'variety:variety:yellowBourbon',
      });
      final dark = parse(['cioccolato fondente']);
      expect(offered(dark, ScanField.flavor), {'flavor:flavor:darkChocolate'});
    });

    test('"SL 28" and "SL-28" are SL28', () {
      for (final text in ['SL 28', 'SL-28', 'sl28', 'Variety: SL 28']) {
        expect(offered(parse([text]), ScanField.variety), {
          'variety:variety:sl28',
        }, reason: text);
      }
    });

    test('accents and apostrophes do not matter', () {
      expect(offered(parse(['dell’Etiopia']), ScanField.origin), {
        'origin:origin:ET',
      });
      expect(offered(parse(["Côte d'Ivoire"]), ScanField.origin), {
        'origin:origin:CI',
      });
      expect(offered(parse(['ÄTHIOPIEN']), ScanField.origin), {
        'origin:origin:ET',
      });
    });

    test('a heading line gives its field to the next line only', () {
      final scan = parse(['Origin', 'Ethiopia', 'Kenya']);
      expect(
        only(scan, ScanField.origin, 'origin:ET').score,
        closeTo(0.9, 1e-9),
      );
      expect(
        only(scan, ScanField.origin, 'origin:KE').score,
        closeTo(0.6, 1e-9),
      );
    });

    test('boilerplate is never a catalog match or a name', () {
      final scan = parse(['Single Origin', 'Whole Bean', 'Specialty Coffee']);
      expect(scan.suggestions, isEmpty);
    });

    test('a custom catalog value is matched by its label', () {
      final lex = testLexicon(
        custom: [customItem(CatalogKind.flavor, 'c-lychee', 'Lychee Soda')],
      );
      final scan = parse(['Notes: lychee soda, cherry'], lex: lex);
      expect(picked(scan), {'flavor:c-lychee', 'flavor:flavor:cherry'});
      expect(scan.of(ScanField.flavor).any((s) => s.isNew), isFalse);
    });

    test('a known roaster matches with a typo and keeps its spelling', () {
      final scan = parse(['Caffè Alpjno', 'Etiopia']);
      expect(picked(scan), contains('roaster:Caffè Alpino'));
    });
  });

  group('new values', () {
    test('unknown flavors become new-value chips, never preselected', () {
      final scan = parse(['Notes: cherry, jammy and tropical']);
      expect(offered(scan, ScanField.flavor), {
        'flavor:flavor:cherry',
        'flavor:jammy',
        'flavor:tropical',
      });
      final jammy = scan
          .of(ScanField.flavor)
          .singleWhere((s) => s.text == 'jammy');
      expect(jammy.isNew, isTrue);
      expect(jammy.score, ScanScores.newValue);
      expect(picked(scan), {'flavor:flavor:cherry'});
    });

    test('an unknown value on an origin line is a region', () {
      final scan = parse(['Origin: Kenya, Nyeri']);
      expect(picked(scan), {'origin:origin:KE'});
      expect(offered(scan, ScanField.region), {'region:Nyeri'});
      expect(scan.of(ScanField.origin), hasLength(1));
    });

    test('leftover words next to an origin become the region', () {
      final scan = parse(['ORIGIN: ETHIOPIA GUJI']);
      expect(offered(scan, ScanField.region), {'region:Guji'});
      expect(picked(scan), {'origin:origin:ET'});
    });

    test('filler words and boilerplate are not new values', () {
      final scan = parse(['Notes of cherry and jammy', 'Notes: whole bean']);
      expect(offered(scan, ScanField.flavor), {
        'flavor:flavor:cherry',
        'flavor:jammy',
      });
    });

    test('too short or noisy pieces are ignored', () {
      final scan = parse(['Notes: x, 250 g, ok']);
      expect(scan.of(ScanField.flavor), isEmpty);
    });

    test('an unknown roast level and process are offered as new', () {
      final scan = parse(['Roast: Espresso', 'Process: Monsooned']);
      expect(only(scan, ScanField.roastLevel).isNew, isTrue);
      expect(only(scan, ScanField.process).text, 'Monsooned');
      expect(scan.preselected, isEmpty);
    });
  });

  group('preselection', () {
    test('a blend of two origins picks none; one clear origin is picked', () {
      expect(picked(parse(['Origin: Ethiopia, Colombia'])), isEmpty);
      expect(picked(parse(['Origin: Ethiopia', 'Colombia'])), {
        'origin:origin:ET',
      });
    });

    test('multi kinds keep every confident value', () {
      final scan = parse(['Variety: Caturra, Bourbon, Typica']);
      expect(picked(scan), {
        'variety:variety:caturra',
        'variety:variety:bourbon',
        'variety:variety:typica',
      });
    });

    test('filled fields get no preselection but are still offered', () {
      final scan = parse(
        ['Origin: Kenya', 'Process: Washed'],
        filled: {ScanField.origin},
      );
      expect(picked(scan), {'process:process:washed'});
      expect(offered(scan, ScanField.origin), {'origin:origin:KE'});
    });

    test('the name never repeats the preselected roaster', () {
      final scan = parseWith(lexicon, [
        const OcrPage([
          OcrLine(
            text: 'Rossi Coffee Roasters',
            left: .1,
            top: .1,
            width: .8,
            height: .08,
          ),
        ]),
      ]);
      expect(picked(scan), {'roaster:Rossi Coffee Roasters'});
      // A roaster line is the roaster, never a name candidate.
      expect(offered(scan, ScanField.name), isEmpty);
    });

    test('a catalog-only line is not a name', () {
      final scan = parseWith(lexicon, [
        const OcrPage([
          OcrLine(text: 'ETHIOPIA', left: .1, top: .1, width: .8, height: .1),
          OcrLine(text: 'Wolisso', left: .1, top: .3, width: .5, height: .05),
        ]),
      ]);
      expect(offered(scan, ScanField.name), {'name:Wolisso'});
    });
  });

  group('review fixes', () {
    test('a country that is also a variety keeps its origin', () {
      final scan = parse(['Colombia Huila']);
      expect(offered(scan, ScanField.origin), {'origin:origin:CO'});
      expect(offered(scan, ScanField.variety), isEmpty);
      expect(picked(scan), contains('origin:origin:CO'));
      // With the variety keyword the variety still wins its own line.
      final ctx = parse(['Variety: Colombia']);
      expect(offered(ctx, ScanField.variety), isNotEmpty);
    });

    test('a bare process or flavor word is not preselected', () {
      final scan = parse(['Natural flavors']);
      expect(
        only(scan, ScanField.process, 'process:natural').score,
        lessThan(ScanScores.select),
      );
      expect(picked(scan), isNot(contains('process:process:natural')));
      expect(parse(['sweet']).preselected, isEmpty);
      expect(parse(['Washed']).preselected, isEmpty);
      // With a heading they are chosen as before.
      expect(picked(parse(['Process: Natural'])), {'process:process:natural'});
    });

    test('the roaster line is never joined into the name', () {
      final scan = parseWith(lexicon, [
        const OcrPage([
          OcrLine(
            text: 'Hazel Coffee Roasters',
            left: .3,
            top: .10,
            width: .3,
            height: .06,
          ),
          OcrLine(text: 'RED', left: .3, top: .17, width: .3, height: .06),
          OcrLine(text: 'FOX', left: .3, top: .24, width: .3, height: .06),
        ]),
      ]);
      expect(offered(scan, ScanField.name), {
        'name:Red Fox',
        'name:RED',
        'name:FOX',
      });
      expect(
        offered(scan, ScanField.roaster),
        contains('roaster:Hazel Coffee Roasters'),
      );
    });
  });

  group('roaster and name guesses', () {
    test('"Roasted by:" gives the rest of the line', () {
      final scan = parse(['Roasted by: Blue Door']);
      expect(only(scan, ScanField.roaster).text, 'Blue Door');
      expect(only(scan, ScanField.roaster).score, ScanScores.roasterBy);
    });

    test('a roaster word keeps the whole line', () {
      final scan = parse(['Torrefazione Bianchi']);
      final line = scan
          .of(ScanField.roaster)
          .firstWhere((s) => s.score == ScanScores.roasterLine);
      expect(line.text, 'Torrefazione Bianchi');
    });

    test('web domains, e-mails and handles name a roaster', () {
      expect(
        only(parse(['www.puntocaffe.it']), ScanField.roaster).text,
        'Puntocaffe',
      );
      expect(
        only(parse(['info@blue-door.coffee']), ScanField.roaster).text,
        'Blue Door',
      );
      expect(
        only(parse(['@torrefazione_rossi']), ScanField.roaster).text,
        'Torrefazione Rossi',
      );
      expect(parse(['me@gmail.com']).suggestions, isEmpty);
      expect(
        only(parse(['www.puntocaffe.it']), ScanField.roaster).score,
        ScanScores.roasterWeb,
      );
    });

    test('the largest front line is the roaster fallback', () {
      final scan = parseWith(lexicon, [
        const OcrPage([
          OcrLine(
            text: 'Small Thing',
            left: .1,
            top: .1,
            width: .3,
            height: .02,
          ),
          OcrLine(text: 'Big Thing', left: .1, top: .2, width: .5, height: .08),
        ]),
      ]);
      expect(only(scan, ScanField.roaster).text, 'Big Thing');
      expect(only(scan, ScanField.roaster).score, ScanScores.roasterLargest);
    });

    test(
      'name score grows with text size; adjacent equal lines are joined',
      () {
        final scan = parseWith(lexicon, [
          const OcrPage([
            OcrLine(text: 'RED', left: .3, top: .10, width: .3, height: .06),
            OcrLine(text: 'FOX', left: .3, top: .17, width: .3, height: .06),
            OcrLine(
              text: 'tiny words',
              left: .3,
              top: .60,
              width: .3,
              height: .02,
            ),
          ]),
        ]);
        final names = {
          for (final s in scan.of(ScanField.name)) s.text: s.score,
        };
        expect(
          names.keys,
          containsAll(['Red Fox', 'RED', 'FOX', 'tiny words']),
        );
        expect(
          names['Red Fox'],
          closeTo(ScanScores.nameBase + ScanScores.nameSize, 1e-9),
        );
        expect(names['tiny words']!, lessThan(names['Red Fox']!));
        expect(picked(scan), contains('name:Red Fox'));
      },
    );

    test('lines far apart or of different sizes are not joined', () {
      final scan = parseWith(lexicon, [
        const OcrPage([
          OcrLine(text: 'Alpha', left: .1, top: .1, width: .3, height: .06),
          OcrLine(text: 'Beta', left: .1, top: .5, width: .3, height: .06),
          OcrLine(text: 'Gamma', left: .1, top: .57, width: .3, height: .02),
        ]),
      ]);
      expect(offered(scan, ScanField.name), {
        'name:Alpha',
        'name:Beta',
        'name:Gamma',
      });
    });

    test('names are 3 to 40 characters and at most 6 words', () {
      final scan = parse([
        'Ab',
        'one two three four five six seven',
        'A fine name',
      ]);
      expect(offered(scan, ScanField.name), {'name:A fine name'});
    });
  });

  group('caps and order', () {
    test('suggestions are grouped in field order, best first', () {
      final scan = parseWith(lexicon, loadOcr('en_specialty'));
      final order = [for (final s in scan.suggestions) s.field.index];
      expect(order, [...order]..sort());
      for (final f in ScanField.values) {
        final scores = [for (final s in scan.of(f)) s.score];
        expect(scores, [...scores]..sort((a, b) => b.compareTo(a)));
      }
    });

    test('flavors are capped at 12, other catalog fields at 8, text at 4', () {
      final en = allL10ns().first;
      final many = parse([
        for (final k in CatalogKind.flavor.builtInKeys.take(30))
          'Notes: ${catalogBuiltInLabel(en, CatalogKind.flavor, k)}',
      ]);
      expect(many.of(ScanField.flavor).length, lessThanOrEqualTo(12));
      final origins = parse([
        for (final c in [
          'Kenya',
          'Brazil',
          'Peru',
          'Cuba',
          'India',
          'Nepal',
          'Haiti',
          'Laos',
          'Yemen',
          'Zambia',
        ])
          c,
      ]);
      expect(origins.of(ScanField.origin).length, 8);
      final names = parse([for (var i = 0; i < 10; i++) 'Name number $i']);
      expect(names.of(ScanField.name).length, 4);
    });

    test('parsing is deterministic', () {
      final a = parseWith(lexicon, loadOcr('messy'));
      final b = parseWith(lexicon, loadOcr('messy'));
      expect(
        [for (final s in a.suggestions) s.key],
        [for (final s in b.suggestions) s.key],
      );
      expect(a.preselected, b.preselected);
    });
  });

  group('performance and isolate', () {
    test('300 lines parse in under 300 ms', () {
      const samples = [
        'Origin: Ethiopia, Guji Hambela',
        'Process: Fully washed',
        'Notes: blackcurrant, jasmine and brown sugar',
        'Roasted by Hazel & Pine Coffee Roasters',
        'Tostatura media',
        'SPECIALTY COFFEE 250 g',
        'Variety: Heirloom, Bourbon, SL28',
        'Altitude 1850 masl',
        'Best before 03/2027',
        'Cuvée Printemps',
      ];
      final pages = [
        pageOf([for (var i = 0; i < 150; i++) samples[i % samples.length]]),
        pageOf([
          for (var i = 0; i < 150; i++) samples[(i + 3) % samples.length],
        ]),
      ];
      final watch = Stopwatch()..start();
      final scan = parseWith(lexicon, pages);
      watch.stop();
      expect(scan.lines, hasLength(300));
      expect(watch.elapsedMilliseconds, lessThan(300));
    });

    test('the lexicon and the scan survive an isolate', () async {
      final pages = loadOcr('en_specialty');
      final direct = parseWith(lexicon, pages);
      final remote = await parseLabelInIsolate(lexicon, pages);
      expect(remote.preselected, direct.preselected);
      expect(
        [for (final s in remote.suggestions) '${s.key}|${s.score}'],
        [for (final s in direct.suggestions) '${s.key}|${s.score}'],
      );
      expect(remote.lines, direct.lines);
    });
  });
}
