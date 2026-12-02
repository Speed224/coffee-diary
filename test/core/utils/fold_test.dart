import 'package:coffee_diary/core/utils/fold.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('folds case, the accent table and apostrophes', () {
    const table = {
      'àáâäãå': 'aaaaaa',
      'ÀÁÂÄÃÅ': 'aaaaaa',
      'èéêë': 'eeee',
      'ìíîï': 'iiii',
      'òóôöõø': 'oooooo',
      'ùúûü': 'uuuu',
      'çÇ': 'cc',
      'ñÑ': 'nn',
      'ß': 'ss',
      'æÆ': 'aeae',
      'œŒ': 'oeoe',
      '’‘`´': "''''",
    };
    for (final MapEntry(:key, :value) in table.entries) {
      expect(foldForSearch(key), value, reason: key);
    }
  });

  test('keeps everything else and drops combining accents', () {
    expect(foldForSearch('Caffè, 100% Sant’Anna!'), "caffe, 100% sant'anna!");
    expect(foldForSearch('Café'), 'cafe');
    expect(foldForSearch('☕ 咖啡'), '☕ 咖啡');
  });

  test('foldedContains folds the candidate', () {
    expect(foldedContains('Tè verde', foldForSearch('TE')), isTrue);
    expect(foldedContains('Gamma', 'e'), isFalse);
  });

  test('compareFolded sorts accented names with their plain letter', () {
    final names = ['Zeta', 'Èlite', 'alfa', 'Éclair'];
    expect(names..sort(compareFolded), ['alfa', 'Éclair', 'Èlite', 'Zeta']);
    // Same fold: the original strings break the tie, deterministically.
    expect(compareFolded('e', 'é'), isNot(0));
    expect(compareFolded('é', 'e'), -compareFolded('e', 'é'));
    expect(compareFolded('abc', 'abc'), 0);
  });
}
