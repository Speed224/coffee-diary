import 'package:coffee_diary/core/ui/split_bar.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  Future<void> pumpBar(
    WidgetTester tester,
    List<({String label, double value})> parts, {
    Locale? locale,
  }) => pumpApp(
    tester,
    Scaffold(body: SplitBar(parts: parts)),
    locale: locale,
  );

  int segments(WidgetTester tester) => tester
      .widgetList<Expanded>(
        find.descendant(
          of: find.byType(SplitBar),
          matching: find.byType(Expanded),
        ),
      )
      .length;

  testWidgets('one segment per part with a value, legend with whole %', (
    tester,
  ) async {
    await pumpBar(tester, [
      (label: 'Etiopia', value: 10),
      (label: 'Brasile', value: 5),
      (label: 'Kenya', value: 0),
    ]);
    // The part without grams keeps its legend (0 %) but has no segment.
    expect(segments(tester), 2);
    expect(find.text('Etiopia 67 %'), findsOneWidget);
    expect(find.text('Brasile 33 %'), findsOneWidget);
    expect(find.text('Kenya 0 %'), findsOneWidget);
  });

  testWidgets('segments are drawn: bar height, widths in the value ratio', (
    tester,
  ) async {
    await pumpBar(tester, [
      (label: 'Etiopia', value: 10),
      (label: 'Brasile', value: 5),
    ]);
    // A segment has no child: it only gets a height from the Row's stretch.
    final segment = find.descendant(
      of: find.byType(Expanded),
      matching: find.byType(DecoratedBox),
    );
    expect(segment, findsNWidgets(2));
    final sizes = [for (var i = 0; i < 2; i++) tester.getSize(segment.at(i))];
    for (final size in sizes) {
      expect(size.height, SplitBar.barHeight);
      expect(size.width, greaterThan(0));
    }
    // The gap between the segments is not part of either width.
    expect(sizes[0].width / sizes[1].width, closeTo(2, 0.01));
  });

  testWidgets('three equal parts show 34 / 33 / 33', (tester) async {
    await pumpBar(tester, [
      for (final n in ['A', 'B', 'C']) (label: n, value: 5),
    ]);
    expect(segments(tester), 3);
    expect([
      for (final n in ['A 34 %', 'B 33 %', 'C 33 %']) find.text(n),
    ], everyElement(findsOneWidget));
  });

  testWidgets('nothing is drawn with fewer than two parts with a value', (
    tester,
  ) async {
    for (final parts in [
      <({String label, double value})>[],
      [(label: 'Etiopia', value: 10.0)],
      [(label: 'Etiopia', value: 10.0), (label: 'Brasile', value: 0.0)],
    ]) {
      await pumpBar(tester, parts);
      expect(find.byType(DecoratedBox), findsNothing);
      expect(find.textContaining('%'), findsNothing);
    }
  });

  testWidgets('one semantics node reads the whole blend (both languages)', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    for (final locale in [const Locale('en'), const Locale('it')]) {
      await pumpBar(tester, [
        (label: 'Etiopia', value: 10),
        (label: 'Brasile', value: 5),
      ], locale: locale);
      expect(
        tester.getSemantics(find.byType(SplitBar)).label,
        'Blend: Etiopia 67 %, Brasile 33 %',
      );
      // The legend is not announced a second time.
      expect(find.bySemanticsLabel('Etiopia 67 %'), findsNothing);
    }
    handle.dispose();
  });
}
