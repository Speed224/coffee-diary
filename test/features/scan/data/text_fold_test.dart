import 'package:coffee_diary/features/scan/data/text_fold.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('foldText', () {
    test('lowercases and removes diacritics', () {
      expect(
        foldText('Etiopía Èthiopie Niño Äthiopien'),
        'etiopia ethiopie nino athiopien',
      );
      expect(
        foldText('Straße Œuvre Łódź Øl Æble'),
        'strasse oeuvre lodz ol aeble',
      );
    });

    test('apostrophes and punctuation become single spaces', () {
      expect(foldText('dell’Etiopia'), 'dell etiopia');
      expect(foldText("Côte d'Ivoire"), 'cote d ivoire');
      expect(foldText('  Origin:  Kenya -- AA!  '), 'origin kenya aa');
    });

    test('keeps digits and drops unsupported scripts', () {
      expect(foldText('SL-28 / SL34'), 'sl 28 sl34');
      expect(foldText('кофе'), '');
    });

    test('ignores combining accents', () {
      expect(foldText('Café'), 'cafe');
    });
  });

  test('foldedTokens keep raw offsets', () {
    const raw = 'Origine: Etiopia, Guji';
    final toks = foldedTokens(raw);
    expect([for (final t in toks) t.text], ['origine', 'etiopia', 'guji']);
    expect(raw.substring(toks[2].start, toks[2].end), 'Guji');
    expect(raw.substring(toks[1].start, toks[1].end), 'Etiopia');
  });

  test('tokens splits a folded string', () {
    expect(tokens('a bc  d'), ['a', 'bc', 'd']);
    expect(tokens(''), isEmpty);
  });

  group('boundedDistance', () {
    test('counts edits up to the limit', () {
      expect(boundedDistance('ethiopia', 'ethiopia', 2), 0);
      expect(boundedDistance('ethiopla', 'ethiopia', 2), 1);
      expect(boundedDistance('ethopla', 'ethiopia', 2), 2);
      expect(boundedDistance('natura1', 'natural', 1), 1);
    });

    test('null when above the limit', () {
      expect(boundedDistance('ethopla', 'ethiopia', 1), isNull);
      expect(boundedDistance('abc', 'abcdef', 2), isNull);
      expect(boundedDistance('kitten', 'sitting', 2), isNull);
      expect(boundedDistance('kitten', 'sitting', 3), 3);
    });
  });

  group('displayCase', () {
    test('capitalizes shouting text', () {
      expect(displayCase('ETHIOPIA GUJI'), 'Ethiopia Guji');
      expect(displayCase('TIMOR-LESTE'), 'Timor-Leste');
    });

    test('keeps tokens with digits', () {
      expect(displayCase('BOURBON SL28'), 'Bourbon SL28');
    });

    test('leaves mixed case and short shouting alone', () {
      expect(displayCase('Hazel & Pine'), 'Hazel & Pine');
      expect(displayCase('SL'), 'SL');
    });

    test('trims and collapses spaces', () {
      expect(displayCase('  Rossi   Caffè '), 'Rossi Caffè');
    });
  });
}
