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

    test('a heading covers the lines below that list its field', () {
      final scan = parse(['Origin', 'Ethiopia', 'Kenya', 'Cherry']);
      for (final id in ['origin:ET', 'origin:KE']) {
        expect(only(scan, ScanField.origin, id).score, closeTo(0.9, 1e-9));
      }
      // "Cherry" is no origin: the list ends, the bare flavor has no context.
      expect(only(scan, ScanField.flavor).score, closeTo(0.4, 1e-9));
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
  });

  group('preselection', () {
    test('a blend of two origins picks none; one clear origin is picked', () {
      expect(picked(parse(['Origin: Ethiopia, Colombia'])), isEmpty);
      expect(picked(parse(['Origin: Ethiopia', 'Colombia'])), {
        'origin:origin:ET',
      });
    });
  });

  group('roaster and name guesses', () {
    test('"Roasted by:" gives the rest of the line', () {
      final scan = parse(['Roasted by: Blue Door']);
      expect(only(scan, ScanField.roaster).text, 'Blue Door');
      expect(only(scan, ScanField.roaster).score, ScanScores.roasterBy);
    });
  });

  group('caps and order', () {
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
  });

  group('performance and isolate', () {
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
