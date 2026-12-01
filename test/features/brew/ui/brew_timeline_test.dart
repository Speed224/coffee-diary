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
    test('widths, gaps, minimum width, 30 pours, empty', () {
      final rects = timelineRects(_closed, 328);
      expect(rects, hasLength(4));
      final total = rects.fold<double>(0, (a, r) => a + r.width);
      expect(total + 3 * timelineGap, closeTo(328, 0.001));
      expect(rects[3].width / rects[0].width, closeTo(40 / 35, 0.001));
      expect(rects[1].left, closeTo(rects[0].width + timelineGap, 0.001));

      // minimum width, empty

      final short = timelineRects([
        _seg(SegmentEnd.bloom, 0, 1),
        _seg(SegmentEnd.pour, 1, 600, pour: 1),
      ], 200);
      expect(short[0].width, timelineMinSegment);
      expect(
        short[0].width + short[1].width + timelineGap,
        closeTo(200, 0.001),
      );
      expect(timelineRects(const [], 100), isEmpty);

      // thirty pours never run past the width

      final many = [
        for (var i = 0; i < 30; i++)
          _seg(SegmentEnd.pour, i * 5, i * 5 + 5, pour: i + 1),
        _seg(SegmentEnd.now, 150, 4000),
      ];
      final big = timelineRects(many, 328);
      expect(big, hasLength(31));
      expect(big.last.left + big.last.width, closeTo(328, 0.001));
      for (final r in big) {
        expect(r.width, greaterThanOrEqualTo(timelineMinSegment - 0.0001));
      }
    });
  });

  for (final brightness in Brightness.values) {
    group('BrewTimeline (${brightness.name})', () {
      testWidgets('caption and colors: bloom green, pours, tail muted', (
        tester,
      ) async {
        await _pump(tester, _closed, brightness: brightness);
        expect(
          find.text('Pour 1 +0:30 · Pour 2 +0:35 · Total 2:20 (+0:40)'),
          findsOneWidget,
        );
        expect(_painter(tester).segments, hasLength(4));
        final scheme = Theme.of(tester.element(find.byType(BrewTimeline)))
            .colorScheme;
        expect(_painter(tester).colors, [
          scheme.tertiary,
          scheme.secondary,
          scheme.outline,
          scheme.outlineVariant,
        ]);

        await _pump(
          tester,
          [_seg(SegmentEnd.now, 0, 12)],
          bloomOpen: true,
          brightness: brightness,
        );
        expect(_painter(tester).colors, [scheme.tertiary]);
        expect(find.text('+0:12'), findsOneWidget);
      });
    });
  }
}
