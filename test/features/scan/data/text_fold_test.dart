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
  });

  group('boundedDistance', () {
    test('counts edits up to the limit', () {
      expect(boundedDistance('ethiopia', 'ethiopia', 2), 0);
      expect(boundedDistance('ethiopla', 'ethiopia', 2), 1);
      expect(boundedDistance('ethopla', 'ethiopia', 2), 2);
      expect(boundedDistance('natura1', 'natural', 1), 1);
    });
  });

  group('displayCase', () {
    test('capitalizes shouting text', () {
      expect(displayCase('ETHIOPIA GUJI'), 'Ethiopia Guji');
      expect(displayCase('TIMOR-LESTE'), 'Timor-Leste');
    });
  });
}
