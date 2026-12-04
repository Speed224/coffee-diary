import 'package:coffee_diary/core/brew/brews_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/equipment/brew_field.dart' show RatioBasis;
import 'package:coffee_diary/features/stock/data/bag_history.dart';
import 'package:flutter_test/flutter_test.dart';

final _m = BrewMethod(
  id: 'm',
  builtInKey: 'v60',
  icon: 'v60',
  fields: const {},
  ratioBasis: RatioBasis.water,
  sortOrder: 0,
  archived: false,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

BrewEntry _brew(String id, String? lotId, DateTime at, {DateTime? created}) =>
    BrewEntry(
      brew: Brew(
        id: id,
        lotId: lotId,
        methodId: 'm',
        doseGrams: 18,
        pours: const [],
        brewedAt: at,
        createdAt: created ?? at,
        updatedAt: at,
      ),
      method: _m,
    );

LotWithdrawal _removal(String id, String lotId, DateTime at) => LotWithdrawal(
  id: id,
  lotId: lotId,
  grams: 5,
  removedAt: at,
  createdAt: at,
  updatedAt: at,
);

void main() {
  test('bagHistory keeps this bag, newest first, createdAt breaks ties', () {
    final d = DateTime.utc(2026, 3);
    final history = bagHistory(
      'a',
      [
        _brew('b-old', 'a', d),
        _brew('b-other', 'b', d.add(const Duration(days: 9))),
        _brew('b-new', 'a', d.add(const Duration(days: 2))),
        _brew(
          'b-tie',
          'a',
          d.add(const Duration(days: 1)),
          created: d.add(const Duration(days: 5)),
        ),
      ],
      [
        _removal('r-mid', 'a', d.add(const Duration(days: 1))),
        _removal('r-first', 'a', d.add(const Duration(days: 3))),
      ],
    );
    expect(
      [for (final e in history) e.brewEntry?.brew.id ?? e.withdrawal!.id],
      ['r-first', 'b-new', 'b-tie', 'r-mid', 'b-old'],
    );
  });
}
