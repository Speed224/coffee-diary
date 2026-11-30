import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/features/stats/data/stats_models.dart';
import 'package:coffee_diary/features/stats/data/stats_period.dart';
import 'package:coffee_diary/features/stats/data/stats_repository.dart';
import 'package:coffee_diary/features/stats/ui/stats_format.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../../helpers/fixtures.dart';
import '../../../helpers/stats_fixture.dart';
import '../../../helpers/test_db.dart';

GroupStat _stat(String? key, {String? label, String? detail}) => GroupStat(
  key: key,
  label: label,
  detail: detail,
  brews: 1,
  coffees: 1,
  grams: 10,
  rated: 0,
  averageOverall: null,
  pricedBrews: 0,
  cost: 0,
);

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final it = lookupAppLocalizations(const Locale('it'));

  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('it');
  });

  group('bucket labels', () {
    final nov3 = DateTime(2026, 11, 3);

    test('axis labels', () {
      expect(bucketAxisLabel('en', StatsBucket.week, nov3), 'Nov 3');
      expect(bucketAxisLabel('it', StatsBucket.week, nov3), '3 nov');
      expect(bucketAxisLabel('en', StatsBucket.month, nov3), 'Nov');
      expect(
        bucketAxisLabel('it', StatsBucket.month, DateTime(2026, 3)),
        'mar',
      );
      expect(bucketAxisLabel('en', StatsBucket.year, nov3), '2026');
      expect(bucketAxisLabel('it', StatsBucket.year, nov3), '2026');
    });

    test('full labels', () {
      expect(bucketLabel(en, 'en', StatsBucket.week, nov3), 'Week of Nov 3');
      expect(
        bucketLabel(it, 'it', StatsBucket.week, nov3),
        'Settimana del 3 nov',
      );
      expect(bucketLabel(en, 'en', StatsBucket.month, nov3), 'November 2026');
      expect(bucketLabel(it, 'it', StatsBucket.month, nov3), 'novembre 2026');
      expect(
        bucketLabel(it, 'it', StatsBucket.month, DateTime(2026, 3)),
        'marzo 2026',
      );
      expect(bucketLabel(en, 'en', StatsBucket.year, nov3), '2026');
    });

    test('a bucket at the DST or year edge keeps its own date', () {
      expect(
        bucketLabel(en, 'en', StatsBucket.week, DateTime(2026, 3, 29)),
        'Week of Mar 29',
      );
      expect(
        bucketAxisLabel('it', StatsBucket.week, DateTime(2026, 12, 28)),
        '28 dic',
      );
      expect(bucketAxisLabel('en', StatsBucket.year, DateTime(2027)), '2027');
    });
  });

  group('groupLabel', () {
    late AppDatabase db;
    late List<BrewMethod> methods;
    late List<CatalogItem> origins;
    late StatsData data;
    late String hidden;

    setUp(() async {
      db = createTestDb();
      final fx = Fixtures(db);
      data = await statsFixture(fx);
      hidden = await fx.method(name: 'Cold drip', archived: true);
      methods = await db.select(db.brewMethods).get();
      origins = await db.select(db.catalogItems).get();
    });

    String label(AppLocalizations l, StatsGroup g, GroupStat s) =>
        groupLabel(l, g, s, methods: methods, origins: origins);

    test('coffee: name, and No bag for a null key', () {
      expect(
        label(en, StatsGroup.coffee, _stat('x', label: 'Kenya AA')),
        'Kenya AA',
      );
      expect(label(en, StatsGroup.coffee, _stat(null)), 'No bag');
      expect(label(it, StatsGroup.coffee, _stat(null)), 'Nessun sacchetto');
    });

    test('roaster: text as typed, Not set for a null key', () {
      expect(
        label(en, StatsGroup.roaster, _stat('rossi', label: 'Rossi')),
        'Rossi',
      );
      expect(label(en, StatsGroup.roaster, _stat(null)), 'Not set');
      expect(label(it, StatsGroup.roaster, _stat(null)), 'Non impostato');
    });

    test('method: localized built-in, custom name, hidden included', () {
      expect(
        label(en, StatsGroup.method, _stat('method:espresso')),
        'Espresso',
      );
      expect(label(en, StatsGroup.method, _stat(hidden)), 'Cold drip');
      expect(label(en, StatsGroup.method, _stat(null)), 'Not set');
    });

    test('method: a deleted method reads Unknown method', () {
      expect(label(en, StatsGroup.method, _stat('gone')), 'Unknown method');
      expect(label(it, StatsGroup.method, _stat('gone')), 'Metodo sconosciuto');
    });

    test('origin: built-in in both languages, custom as typed', () {
      expect(label(en, StatsGroup.origin, _stat(originId('ET'))), 'Ethiopia');
      expect(label(it, StatsGroup.origin, _stat(originId('ET'))), 'Etiopia');
      expect(label(it, StatsGroup.origin, _stat(originId('KE'))), 'Kenya');
      expect(
        label(en, StatsGroup.origin, _stat(data.customOrigin.id)),
        'Backyard',
      );
      expect(
        label(it, StatsGroup.origin, _stat(data.customOrigin.id)),
        'Backyard',
      );
    });

    test('origin: null or unknown key is Not set', () {
      expect(label(en, StatsGroup.origin, _stat(null)), 'Not set');
      expect(
        label(it, StatsGroup.origin, _stat('origin:unknown')),
        'Non impostato',
      );
    });
  });
}
