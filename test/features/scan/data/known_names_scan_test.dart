import 'package:coffee_diary/features/scan/data/coffee_match.dart';
import 'package:coffee_diary/features/scan/data/known_names.dart';
import 'package:coffee_diary/features/scan/data/scan_models.dart';
import 'package:coffee_diary/features/scan/data/text_fold.dart';
import 'package:coffee_diary/features/scan/data/water_match.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/scan_kit.dart';

/// The preselected text of [field] (or catalog id), or null.
String? _picked(LabelScan scan, ScanField field) {
  for (final s in scan.of(field)) {
    if (scan.preselected.contains(s.key)) return s.itemId ?? s.text;
  }
  return null;
}

void main() {
  test('OCR typos snap to the known roaster, name and catalog value', () {
    final lexicon = testLexicon(
      roasters: ['Dari Coffee'],
      names: ['Gatomba Hill'],
    );
    // (label lines, field, the preselected proposal)
    const cases = [
      (['DAR1 C0FFEE', 'Origin: Kenya'], ScanField.roaster, 'Dari Coffee'),
      (['D A R I  C O F F E E', 'Kenya'], ScanField.roaster, 'Dari Coffee'),
      (['Torrefazione', 'Gat0rnba Hi1l'], ScanField.name, 'Gatomba Hill'),
      (['Origin: Eth1op1a'], ScanField.origin, 'origin:ET'),
    ];
    for (final (lines, field, want) in cases) {
      final scan = parseWith(lexicon, [pageOf(lines)]);
      expect(_picked(scan, field), want, reason: lines.join(' / '));
    }
    // A coffee named like a country does not become every Kenya's name.
    final country = parseWith(testLexicon(names: ['Kenya']), [
      pageOf(['Gatomba Hill', 'Kenya']),
    ]);
    expect(
      [for (final s in country.of(ScanField.name)) s.text],
      ['Gatomba Hill'],
    );
    expect(_picked(country, ScanField.origin), 'origin:KE');
  });

  test('the "already have" card tolerates OCR errors', () {
    const coffee = KnownCoffee(
      id: 'c1',
      name: 'Gatomba Hill',
      roaster: 'Hazel Roasters',
    );
    final typo = matchCoffees(
      const LabelScan(lines: ['HAZEL R0ASTERS', 'Gat0rnba Hi1l', 'Kenya']),
      [coffee],
    );
    expect(typo.single.coffee.id, 'c1');
    final other = matchCoffees(
      const LabelScan(lines: ['HAZEL ROASTERS', 'Muungano', 'Kenya']),
      [coffee],
    );
    expect(other, isEmpty);
  });

  test('ordinary words are not short known names misread', () {
    // A plain word matches a 4–5 letter name through confusions only never.
    const words = {('Bali', 'Ball'), ('Mali', 'Mall'), ('Clara', 'Dara')};
    for (final (name, word) in words) {
      expect(
        nameSimilarity(foldText(name), foldText(word)),
        isNull,
        reason: '$name / $word',
      );
    }
    // A digit or a letter pair is still a misreading.
    expect(nameSimilarity('bali', '8ali'), KnownScores.confusion);
    expect(nameSimilarity('dara', 'clara'), KnownScores.confusion);

    final lexicon = testLexicon(names: ['Bali', 'Mali', 'Clara']);
    for (final line in ['Ball', 'Mall', 'Dara']) {
      final scan = parseWith(lexicon, [
        pageOf(['Gatomba Hill', line]),
      ]);
      expect(
        [for (final s in scan.of(ScanField.name)) s.text],
        isNot(anyOf(contains('Bali'), contains('Mali'), contains('Clara'))),
        reason: line,
      );
    }
    final waters = matchWaters(
      ['Dara', 'Acqua minerale naturale'],
      const [KnownWater(id: 'clara', name: 'Clara')],
    );
    expect(waters, isEmpty);
  });

  test('a generic known name does not beat the real one', () {
    // Inside a longer line: offered, never preselected.
    final house = testLexicon(names: ['House']);
    final coffee = parseWith(house, [
      pageOf(['House of coffee', 'Gatomba Hill', 'Kenya']),
    ]);
    expect(_picked(coffee, ScanField.name), contains('Gatomba Hill'));
    final blend = parseWith(house, [
      pageOf(['Gatomba Hill', 'House blend']),
    ]);
    expect(_picked(blend, ScanField.name), 'Gatomba Hill');
    expect([
      for (final s in blend.of(ScanField.name)) s.text,
    ], contains('House'));
    // After another field's heading.
    final cali = parseWith(testLexicon(names: ['Cali']), [
      pageOf(['Gatomba Hill', 'Region: Cali']),
    ]);
    expect(_picked(cali, ScanField.name), isNot('Cali'));
    // Alone on its line it is still the known name.
    final alone = parseWith(house, [
      pageOf(['House', 'Kenya']),
    ]);
    expect(_picked(alone, ScanField.name), 'House');
  });
}
