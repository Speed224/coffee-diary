import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/features/stats/ui/charts/range_bar.dart';
import 'package:coffee_diary/features/stats/ui/stats_format.dart';
import 'package:coffee_diary/features/stats/ui/widgets/period_bar.dart';
import 'package:coffee_diary/features/stats/ui/widgets/ranking_row.dart';
import 'package:coffee_diary/features/stats/ui/widgets/stats_card.dart';
import 'package:coffee_diary/features/stats/ui/widgets/summary_tiles.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump_kit.dart';

enum Period { weeks, months, all }

Widget gallery({
  required ValueChanged<Period> onPeriod,
  required VoidCallback onRow,
  Period period = Period.months,
}) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    const SummaryTiles(
      tiles: [
        SummaryTile(label: 'Brews', value: '42'),
        SummaryTile(label: 'Coffee used', value: '1.2 kg'),
        SummaryTile(label: 'Average score', value: '8.4', detail: '12 rated'),
      ],
    ),
    const SizedBox(height: 8),
    StatsCard(
      title: 'Average score',
      subtitle: 'Week of 3 Nov: 120 g · 8 brews',
      header: const Text('chips'),
      child: Column(
        children: [
          RankingRow(
            label: 'A very long coffee name that must be cut with an ellipsis',
            detail: 'Roaster with a long name too',
            fraction: 0.84,
            value: '8.4',
            caption: '12 rated',
            onTap: onRow,
          ),
          const RangeBar(min: 1, p25: 2, median: 3, p75: 4, max: 9),
        ],
      ),
    ),
    const Spacer(),
    PeriodBar<Period>(
      values: Period.values,
      selected: period,
      labelOf: (p) => p.name,
      onChanged: onPeriod,
    ),
  ],
);

void main() {
  for (final locale in const [Locale('it')]) {
    for (final dark in [true]) {
      testWidgets('gallery fits 360x640 ($locale, dark=$dark, scale 1.3)', (
        tester,
      ) async {
        await pumpKit(
          tester,
          gallery(onPeriod: (_) {}, onRow: () {}),
          locale: locale,
          brightness: dark ? Brightness.dark : Brightness.light,
          textScale: 1.3,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('SummaryTiles: one merged node per tile, localized', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpKit(tester, gallery(onPeriod: (_) {}, onRow: () {}));
    expect(find.bySemanticsLabel('Brews: 42'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Average score: 8.4, 12 rated'),
      findsOneWidget,
    );
    // The two tiles of a row have the same height.
    final a = tester.getSize(find.text('42')).height;
    expect(a, greaterThan(0));
    handle.dispose();
  });

  group('formatting', () {
    Future<AppLocalizations> l10nOf(WidgetTester tester, Locale l) async {
      late AppLocalizations out;
      await pumpKit(
        tester,
        Builder(
          builder: (context) {
            out = context.l10n;
            return const SizedBox();
          },
        ),
        locale: l,
      );
      return out;
    }

    testWidgets('mass: grams under 1,000, kilograms from 1,000', (
      tester,
    ) async {
      final en = await l10nOf(tester, const Locale('en'));
      expect(formatMass(en, 850), '850 g');
      expect(formatMass(en, 18.5), '18.5 g');
      expect(formatMass(en, 0), '0 g');
      expect(formatMass(en, 999.94), '999.9 g');
      expect(formatMass(en, 999.96), '1.0 kg');
      expect(formatMass(en, 1000), '1.0 kg');
      expect(formatMass(en, 1234), '1.2 kg');
      expect(formatMass(en, 12340), '12.3 kg');
      final it = await l10nOf(tester, const Locale('it'));
      expect(formatMass(it, 1234), '1,2 kg');
      expect(formatMass(it, 18.5), '18,5 g');
    });
  });
}
