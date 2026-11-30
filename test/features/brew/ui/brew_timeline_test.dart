import 'package:coffee_diary/core/brew/brew_timing.dart';
import 'package:coffee_diary/features/brew/ui/widgets/brew_timeline.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/pump_kit.dart';

TimingSegment _seg(SegmentEnd kind, int startS, int endS, {int pour = 0}) =>
    (kind: kind, pour: pour, startMs: startS * 1000, endMs: endS * 1000);

final _closed = [
  _seg(SegmentEnd.bloom, 0, 35),
  _seg(SegmentEnd.pour, 35, 65, pour: 1),
  _seg(SegmentEnd.pour, 65, 100, pour: 2),
  _seg(SegmentEnd.end, 100, 140),
];

TimelinePainter _painter(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((c) => c.painter)
    .whereType<TimelinePainter>()
    .single;

Future<void> _pump(
  WidgetTester tester,
  List<TimingSegment> segments, {
  bool bloomOpen = false,
  bool caption = true,
  double stripHeight = 6,
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double textScale = 1,
}) => pumpKit(
  tester,
  BrewTimeline(
    segments: segments,
    bloomOpen: bloomOpen,
    captionVisible: caption,
    stripHeight: stripHeight,
  ),
  locale: locale,
  brightness: brightness,
  textScale: textScale,
);

void main() {
  group('timelineRects', () {
    test('widths follow durations with 2 dp gaps', () {
      final rects = timelineRects(_closed, 328);
      expect(rects, hasLength(4));
      final total = rects.fold<double>(0, (a, r) => a + r.width);
      expect(total + 3 * timelineGap, closeTo(328, 0.001));
      expect(rects[3].width / rects[0].width, closeTo(40 / 35, 0.001));
      expect(rects[1].left, closeTo(rects[0].width + timelineGap, 0.001));
    });

    test('a very short segment keeps its minimum width', () {
      final rects = timelineRects([
        _seg(SegmentEnd.bloom, 0, 1),
        _seg(SegmentEnd.pour, 1, 600, pour: 1),
      ], 200);
      expect(rects[0].width, timelineMinSegment);
      expect(
        rects[0].width + rects[1].width + timelineGap,
        closeTo(200, 0.001),
      );
    });

    test('thirty pours never run past the width', () {
      final many = [
        for (var i = 0; i < 30; i++)
          _seg(SegmentEnd.pour, i * 5, i * 5 + 5, pour: i + 1),
        _seg(SegmentEnd.now, 150, 4000),
      ];
      final rects = timelineRects(many, 328);
      expect(rects, hasLength(31));
      expect(rects.last.left + rects.last.width, closeTo(328, 0.001));
      for (final r in rects) {
        expect(r.width, greaterThanOrEqualTo(timelineMinSegment - 0.0001));
      }
    });

    test('no duration shares equally; empty gives nothing', () {
      final rects = timelineRects([
        _seg(SegmentEnd.bloom, 5, 5),
        _seg(SegmentEnd.end, 5, 5),
      ], 100);
      expect(rects[0].width, closeTo(rects[1].width, 0.001));
      expect(timelineRects(const [], 100), isEmpty);
    });
  });

  for (final brightness in Brightness.values) {
    group('BrewTimeline (${brightness.name})', () {
      testWidgets('caption shows the last two closed segments and the tail', (
        tester,
      ) async {
        await _pump(tester, _closed, brightness: brightness);
        expect(
          find.text('Pour 1 +0:30 · Pour 2 +0:35 · End +0:40'),
          findsOneWidget,
        );
        expect(_painter(tester).segments, hasLength(4));
      });

      testWidgets('colors: bloom green, pours brown and outline, tail muted', (
        tester,
      ) async {
        await _pump(tester, _closed, brightness: brightness);
        final scheme = Theme.of(tester.element(find.byType(BrewTimeline)))
            .colorScheme;
        expect(_painter(tester).colors, [
          scheme.tertiary,
          scheme.secondary,
          scheme.outline,
          scheme.outlineVariant,
        ]);
      });

      testWidgets('an open bloom paints the running tail green', (
        tester,
      ) async {
        await _pump(
          tester,
          [_seg(SegmentEnd.now, 0, 12)],
          bloomOpen: true,
          brightness: brightness,
        );
        final scheme = Theme.of(tester.element(find.byType(BrewTimeline)))
            .colorScheme;
        expect(_painter(tester).colors, [scheme.tertiary]);
        expect(find.text('+0:12'), findsOneWidget);
      });
    });
  }

  testWidgets('caption never has more than three parts, 30 pours, 1 h+', (
    tester,
  ) async {
    final many = [
      _seg(SegmentEnd.bloom, 0, 30),
      for (var i = 0; i < 30; i++)
        _seg(SegmentEnd.pour, 30 + i * 100, 130 + i * 100, pour: i + 1),
      _seg(SegmentEnd.now, 3030, 3700),
    ];
    await _pump(tester, many, textScale: 1.3);
    final parts = tester
        .widget<Text>(find.textContaining(' · '))
        .data!
        .split(' · ');
    expect(parts, ['Pour 29 +1:40', 'Pour 30 +1:40', '+11:10']);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(BrewTimeline)).width, 328);
  });

  testWidgets('Italian caption', (tester) async {
    await _pump(tester, _closed, locale: const Locale('it'));
    expect(
      find.text('Versata 1 +0:30 · Versata 2 +0:35 · Fine +0:40'),
      findsOneWidget,
    );
  });

  testWidgets('hours use h:mm:ss', (tester) async {
    await _pump(tester, [_seg(SegmentEnd.end, 0, 3725)]);
    expect(find.text('End +1:02:05'), findsOneWidget);
  });

  testWidgets('compact: strip only, 3 dp, no caption', (tester) async {
    await _pump(tester, _closed, caption: false, stripHeight: 3);
    expect(find.byType(Text), findsNothing);
    expect(tester.getSize(find.byType(BrewTimeline)).height, 3);
  });

  testWidgets('no segments renders nothing tall and no caption', (
    tester,
  ) async {
    await _pump(tester, const []);
    expect(find.byType(Text), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('semantics: one label with every mark and split', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, _closed);
    final node = tester.getSemantics(find.byType(BrewTimeline));
    expect(node.label, 'Bloom +0:35, Pour 1 +0:30, Pour 2 +0:35, End +0:40');
    var children = 0;
    node.visitChildren((_) {
      children++;
      return true;
    });
    expect(children, 0);
    expect(node.getSemanticsData().flagsCollection.isHeader, isFalse);
    handle.dispose();
  });
}
