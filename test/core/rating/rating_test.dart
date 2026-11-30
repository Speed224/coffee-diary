import 'package:coffee_diary/core/rating/rating.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('checkRating', () {
    test('accepts the boundaries 1 and 10', () {
      expect(checkRating(const RatingDraft(overall: 1)).overall, 1);
      final d = checkRating(
        const RatingDraft(
          overall: 10,
          scores: {RatingAttribute.aroma: 1, RatingAttribute.body: 10},
        ),
      );
      expect(d.scores, {RatingAttribute.aroma: 1, RatingAttribute.body: 10});
    });

    test('rejects overall 0 and 11', () {
      for (final v in [0, 11, -3]) {
        expect(
          () => checkRating(RatingDraft(overall: v)),
          throwsRangeError,
          reason: '$v',
        );
      }
    });

    test('rejects an attribute score outside 1..10', () {
      for (final a in RatingAttribute.values) {
        for (final v in [0, 11]) {
          expect(
            () => checkRating(RatingDraft(overall: 5, scores: {a: v})),
            throwsRangeError,
          );
        }
      }
    });

    test('trims notes, blank becomes null, flavor ids are de-duplicated', () {
      final d = checkRating(
        const RatingDraft(
          overall: 5,
          notes: '  sweet  ',
          flavorIds: [
            'b', 'a', 'b', 'a', 'c', //
          ],
        ),
      );
      expect(d.notes, 'sweet');
      expect(d.flavorIds, ['b', 'a', 'c']);
      expect(
        checkRating(const RatingDraft(overall: 5, notes: ' \n')).notes,
        null,
      );
    });
  });
}
