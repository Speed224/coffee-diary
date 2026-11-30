import 'package:coffee_diary/features/stats/ui/charts/bar_chart.dart';
import 'package:coffee_diary/features/stats/ui/charts/chart_style.dart';
import 'package:coffee_diary/features/stats/ui/charts/range_bar.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump_kit.dart';

List<double> fakeValues(int n) => [
  for (var i = 0; i < n; i++) (i * 37 % 11) * 12.5 + (i == n - 1 ? 1250 : 0),
];

Widget chart({
  int n = 12,
  int? selected = 11,
  ValueChanged<int>? onSelect,
  List<String>? axis,
}) => BarChart(
  values: fakeValues(n),
  axisLabels: axis ?? [for (var i = 0; i < n; i++) 'Mon $i'],
  semanticLabels: [for (var i = 0; i < n; i++) 'Bar $i: ${i * 10} g'],
  selected: selected,
  onSelect: onSelect ?? (_) {},
  formatValue: (v) => '${v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1)} g',
);

/// The semantics nodes the chart paints, one per bar, in order.
List<SemanticsNode> barNodes(WidgetTester tester) {
  final out = <SemanticsNode>[];
  void walk(SemanticsNode n) {
    if (n.label.startsWith('Bar ')) out.add(n);
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  walk(tester.getSemantics(find.byType(BarChart)));
  return out;
}

void main() {
  group('pure helpers', () {
    test('niceCeil integer mode gives whole gridlines', () {
      for (var n = 0; n <= 200; n++) {
        final max = niceCeil(n.toDouble(), integer: true);
        expect(max >= n && max >= 2, isTrue, reason: '$n');
        for (final v in [0, max / 2, max]) {
          expect(v, v.roundToDouble(), reason: '$n -> $max');
        }
      }
      expect(niceCeil(1, integer: true), 2);
      expect(niceCeil(3, integer: true), 4);
      expect(niceCeil(21, integer: true), 50);
    });

    test('niceCeil', () {
      expect(niceCeil(0), 1);
      expect(niceCeil(-3), 1);
      expect(niceCeil(1), 1);
      expect(niceCeil(1.1), 2);
      expect(niceCeil(2.2), 2.5);
      expect(niceCeil(2.6), 5);
      expect(niceCeil(5.1), 10);
      expect(niceCeil(120), 200);
      expect(niceCeil(250), 250);
      expect(niceCeil(1230), 2000);
      expect(niceCeil(0.04), 0.05);
    });

    test('labelStride is the smallest stride that leaves a gap', () {
      expect(labelStride(40, 30), 1);
      expect(labelStride(20, 30), 2);
      expect(labelStride(10, 30), 4);
      expect(labelStride(0, 30), 1);
    });

    test('barRects: 60 percent bars, bottom aligned, zero allowed', () {
      final r = barRects(const Size(100, 50), [0, 5, 10], 10);
      expect(r, hasLength(3));
      expect(r[0].height, 0);
      expect(r[1].height, 25);
      expect(r[2], const Rect.fromLTWH(2 * 100 / 3 + 100 / 3 * 0.2, 0, 20, 50));
      expect(r[1].width, closeTo(100 / 3 * 0.6, 1e-9));
      expect(r[1].bottom, 50);
      expect(barRects(const Size(100, 50), const [], 1), isEmpty);
      expect(barRects(const Size(100, 50), [3], 0).single.height, 0);
    });

    test('rangeFractions: own scale, single value, clamping', () {
      final f = rangeFractions(min: 10, p25: 20, median: 30, p75: 40, max: 110);
      expect(f.boxStart, closeTo(0.1, 1e-9));
      expect(f.median, closeTo(0.2, 1e-9));
      expect(f.boxEnd, closeTo(0.3, 1e-9));
      final one = rangeFractions(min: 5, p25: 5, median: 5, p75: 5, max: 5);
      expect((one.boxStart, one.boxEnd, one.median), (0.0, 1.0, 0.5));
    });
  });

  group('BarChart', () {
    for (final locale in const [Locale('en'), Locale('it')]) {
      for (final dark in [false, true]) {
        for (final scale in [1.0, 1.3]) {
          testWidgets('fits 360x640 ($locale, dark=$dark, scale=$scale)', (
            tester,
          ) async {
            await pumpKit(
              tester,
              Column(children: [chart(n: 24)]),
              locale: locale,
              brightness: dark ? Brightness.dark : Brightness.light,
              textScale: scale,
            );
            expect(tester.takeException(), isNull);
            expect(tester.getSize(find.byType(BarChart)).width, 328);
            expect(tester.getSize(find.byType(BarChart)).height, 160);
          });
        }
      }
    }

    testWidgets('one semantics node per bar, selected flag, tap selects', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final taps = <int>[];
      await pumpKit(tester, chart(selected: 11, onSelect: taps.add));
      final nodes = barNodes(tester);
      expect(nodes, hasLength(12));
      for (var i = 0; i < 12; i++) {
        expect(nodes[i].label, 'Bar $i: ${i * 10} g');
        expect(
          nodes[i],
          i == 11
              ? isSemantics(isSelected: true, isButton: true)
              : isNot(isSemantics(isSelected: true)),
        );
      }
      // Slots are side by side, in order, and never overlap.
      for (var i = 1; i < 12; i++) {
        expect(
          nodes[i].rect.left,
          greaterThanOrEqualTo(nodes[i - 1].rect.right - 0.01),
        );
      }
      nodes[3].owner!.performAction(nodes[3].id, SemanticsAction.tap);
      expect(taps, [3]);
      handle.dispose();
    });

    testWidgets('tapping the chart selects the nearest bar', (tester) async {
      final taps = <int>[];
      await pumpKit(tester, chart(onSelect: taps.add));
      final rect = tester.getRect(find.byType(BarChart));
      await tester.tapAt(rect.centerRight - const Offset(2, 0));
      await tester.tapAt(rect.centerLeft + const Offset(2, 0));
      expect(taps, [11, 0]);
    });

    testWidgets('empty and single-value charts do not throw', (tester) async {
      await pumpKit(tester, chart(n: 0, selected: null));
      expect(tester.takeException(), isNull);
      await pumpKit(tester, chart(n: 1, selected: 0));
      expect(tester.takeException(), isNull);
    });
  });

  group('RangeBar and ChartStyle', () {
    testWidgets('is decorative and as wide as its parent', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpKit(
        tester,
        const RangeBar(
          min: 20000,
          p25: 25000,
          median: 28000,
          p75: 31000,
          max: 40000,
        ),
      );
      expect(tester.getSize(find.byType(RangeBar)), const Size(328, 12));
      expect(
        find.descendant(
          of: find.byType(RangeBar),
          matching: find.byType(ExcludeSemantics),
        ),
        findsWidgets,
      );
      handle.dispose();
    });

    for (final dark in [false, true]) {
      testWidgets('ChartStyle uses theme roles (dark=$dark)', (tester) async {
        late ChartStyle style;
        late ColorScheme scheme;
        await pumpKit(
          tester,
          Builder(
            builder: (context) {
              style = ChartStyle.of(context);
              scheme = Theme.of(context).colorScheme;
              return const SizedBox();
            },
          ),
          brightness: dark ? Brightness.dark : Brightness.light,
        );
        expect(style.bar, scheme.secondary);
        expect(style.barSelected, scheme.tertiary);
        expect(style.track, scheme.surfaceContainerHighest);
        expect(style.grid, scheme.outlineVariant);
        expect(style.tick, scheme.onSurface);
        expect(style.label.color, scheme.onSurfaceVariant);
      });
    }

    testWidgets('chart text follows the text scale', (tester) async {
      late ChartStyle style;
      await pumpKit(
        tester,
        Builder(
          builder: (context) {
            style = ChartStyle.of(context);
            return const SizedBox();
          },
        ),
        textScale: 1.3,
      );
      expect(
        style.measure('88').height,
        greaterThan(
          ChartStyle(
            bar: style.bar,
            barSelected: style.barSelected,
            track: style.track,
            grid: style.grid,
            tick: style.tick,
            label: style.label,
            textScaler: TextScaler.noScaling,
          ).measure('88').height,
        ),
      );
    });
  });
}
