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
