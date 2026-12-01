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

    test('noise_only: nothing is chosen, only a web guess is offered', () {
      final scan = parseWith(lexicon, loadOcr('noise_only'));
      expect(scan.preselected, isEmpty);
      expect(offered(scan, ScanField.roaster), {'roaster:Example'});
      expect(scan.suggestions, hasLength(1));
      expect(scan.suggestions.single.score, ScanScores.roasterWeb);
      expect(scan.lines, hasLength(6));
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
  });

  group('matching', () {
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

  group('preselection', () {});

  group('roaster and name guesses', () {});

  group('caps and order', () {});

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
