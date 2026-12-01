import 'package:coffee_diary/features/scan/data/label_lexicon.dart';
import 'package:coffee_diary/features/scan/data/scan_models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/scan_kit.dart';

/// Real bags, as ML Kit (Android, bundled Latin model) read the owner's
/// photos: `test/fixtures/ocr/label_*.json`. [picked] is the exact
/// preselection; [offered] must be among the suggestions too.
const _labels = <({String file, Set<String> picked, Set<String> offered})>[
  (
    // Script logo unreadable; name sits below the (larger) origin.
    file: 'label_honduras_anaerobic',
    picked: {
      'roaster:Torrefattor! Firenze 2013',
      'origin:origin:HN',
      'process:process:anaerobic',
      'variety:variety:catuai',
      'flavor:flavor:pineapple',
      'flavor:flavor:honey',
      'flavor:flavor:raisin',
      'region:Marcala',
      'farm:El Puente',
    },
    offered: {'name:Inca El Puente Anaerobic'},
  ),
  (
    // A blend: three origins in a column, none preselected; logo unreadable.
    file: 'label_christmas_blend',
    picked: {'name:\$affè', 'flavor:flavor:almond'},
    offered: {
      'origin:origin:CO',
      'origin:origin:PE',
      'origin:origin:MX',
      'flavor:RUM',
      'flavor:Gianduia',
      'flavor:Panettone',
    },
  ),
  (
    // Headings right-aligned beside their values; flavors without a heading.
    file: 'label_honduras_cultivar',
    picked: {
      'roaster:Verve Coffee Roasters',
      'name:Edgardo Tinoco',
      'origin:origin:HN',
      'process:process:washed',
      'variety:variety:parainema',
      'flavor:flavor:apple',
      'flavor:flavor:pineapple',
      'flavor:flavor:lime',
      'region:Santa Barbara',
      'farm:Edgardo Tinoco',
    },
    offered: {},
  ),
  (
    // Logo over "… Coffee Roasters"; "·"-less dot list; headings in a row.
    file: 'label_colombia_dots',
    picked: {
      'roaster:Nowhere Future Coffee Roasters',
      'name:EI Silencio',
      'origin:origin:CO',
      'process:process:honey',
      'variety:variety:caturra',
      'flavor:flavor:rose',
      'flavor:flavor:apricot',
    },
    offered: {'flavor:watermelon', 'region:Quindio - Buenavista'},
  ),
  (
    file: 'label_costa_rica_masl',
    picked: {
      'roaster:Nowhere Future Coffee Roasters',
      'name:Alto el vapor',
      'origin:origin:CR',
      'process:process:natural',
      'flavor:flavor:plum',
      'flavor:flavor:brownSugar',
    },
    offered: {
      'variety:moka',
      'flavor:gianduia',
      'region:Santa María de Dota - Tarrazú',
    },
  ),
];

/// Bag facts per real label (the others print none).
final _bags = {'label_honduras_anaerobic': (DateTime.utc(2026, 2, 23), null)};

String _id(ScanSuggestion s) => '${s.field.name}:${s.itemId ?? s.text}';

void main() {
  late LabelLexicon lexicon;

  setUpAll(() => lexicon = testLexicon());

  test('real labels: preselection and offers', () {
    for (final label in _labels) {
      final scan = parseWith(lexicon, loadOcr(label.file));
      final picked = {
        for (final s in scan.suggestions)
          if (scan.preselected.contains(s.key)) _id(s),
      };
      expect(picked, label.picked, reason: label.file);
      expect(
        scan.suggestions.map(_id),
        containsAll(label.offered),
        reason: label.file,
      );
      final (roast, grams) = _bags[label.file] ?? (null, null);
      expect(scan.bag.roastDate, roast, reason: label.file);
      expect(scan.bag.weightGrams, grams, reason: label.file);
    }
  });
}
